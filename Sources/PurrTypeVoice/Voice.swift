import AppKit
import SwiftUI
import AVFoundation
import ServiceManagement
import ApplicationServices
import MetricKit

@main
@MainActor
final class Voice: NSObject, NSApplicationDelegate, NSMenuDelegate, MXMetricManagerSubscriber {
    static func main() {
        NSSetUncaughtExceptionHandler { exception in
            let report = "exception: \(exception.name.rawValue)\nreason: \(exception.reason ?? "")\n"
                + exception.callStackSymbols.joined(separator: "\n")
            try? report.write(
                to: DiagnosticsReport.supportDirectory().appendingPathComponent("last-crash.txt"),
                atomically: true, encoding: .utf8)
        }
        let app = NSApplication.shared
        let controller = Voice()
        app.setActivationPolicy(.accessory)
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
    }

    private let prefs = Preferences()
    private let keys = Keys()
    private let speech = Speech()
    private let cloud = CloudSpeech()
    private let pressure = MemoryPressureMonitor()
    private let defaults = UserDefaults.standard
    private let bar = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    private lazy var idleBarIcon = IslandView.menuBarIcon(recording:false)
    private lazy var recordingBarIcon = IslandView.menuBarIcon(recording:true)
    private let setup = NSWindow(contentRect:NSMakeRect(0,0,560,720),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    private let island = IslandView(frame:NSMakeRect(0,0,250,50))
    private let panel = NSPanel(contentRect:NSMakeRect(0,0,250,50),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    private let review = NSPanel(contentRect:NSMakeRect(0,0,410,236),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    private var mic: Microphone?
    private var job: Task<Void,Never>?
    private var hide: Task<Void,Never>?
    private var timer: Timer?
    private var animationTimer: Timer?
    private var permissionTimer: Timer?
    private var pasteTestJob: Task<Void,Never>?
    private var flow = SessionFlow()
    private var current: UUID? { flow.id }
    private var sessionEngine: EngineChoice = .local
    private var sessionNote = ""
    private var pendingCloudOffer = false
    private var cloudOfferShown = false
    private var sentinel: URL?
    private var previousCrash = false
    private var destination: Destination?
    private var screen: NSScreen?
    private var stopped: Double?
    private var lastFrames = 0
    private var lastInput = 0.0
    private var down = false
    private var hold = false
    private var pending = ""
    // Separate, ephemeral snapshots. No transcript is persisted.
    private var rawRecovery = ""
    private var interrupted = false
    private var recovery = ""
    private var recoveryTimer: Task<Void,Never>?
    private var originPID: pid_t?
    private var focusLost = false
    private var limited = false
    private var hint = ""
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_ note: Notification) {
        defaults.set(DictationFormat.activeMode(defaults.string(forKey:"formatMode")), forKey:"formatMode")
        defaults.removeObject(forKey:"promptBooster")
        let dir = DiagnosticsReport.supportDirectory()
        sentinel = dir.appendingPathComponent("session.active")
        if let sentinel {
            previousCrash = FileManager.default.fileExists(atPath: sentinel.path)
            FileManager.default.createFile(atPath: sentinel.path, contents: nil)
        }
        MXMetricManager.shared.add(self)
        for p in [panel,review] {
            p.isOpaque = false
            p.backgroundColor = .clear
            p.level = .floating
            p.hidesOnDeactivate = false
            p.hasShadow = true
            p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
            p.isReleasedWhenClosed = false
        }
        panel.ignoresMouseEvents = true
        panel.contentView = island
        setup.title = "PurrType"
        setup.isReleasedWhenClosed = false
        setup.contentViewController = NSHostingController(rootView:Setup(prefs:prefs))
        setup.setContentSize(NSSize(width:560,height:720))
        setup.center()
        if !defaults.bool(forKey: "hasOnboarded") {
            // First run: open the setup window so onboarding is unmissable.
            DispatchQueue.main.async { [weak self] in self?.settings() }
        }
        prefs.changed = { [weak self] in self?.configure() }
        prefs.retry = { [weak self] in self?.load() }
        prefs.voice = { [weak self] in self?.permission() }
        prefs.access = { [weak self] in self?.requestPasteAccess() }
        prefs.postAccess = { [weak self] in self?.requestPostAccess() }
        prefs.reveal = { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
        prefs.checkAccess = { [weak self] in self?.refresh() }
        prefs.pasteTest = { [weak self] in self?.testPaste() }
        prefs.saveKey = { [weak self] key in
            guard let self else { return }
            self.prefs.feedback = CloudConfig.saveKey(key)
                ? "API key saved in Keychain" : "Could not save the key to Keychain"
            self.refresh()
        }
        prefs.clearKey = { [weak self] in
            CloudConfig.clearKey()
            self?.refresh()
        }
        prefs.exportDiagnostics = { [weak self] in self?.exportDiagnostics() }
        prefs.copyDiagnostics = { [weak self] in self?.copyDiagnostics() }
        prefs.reportIssue = {
            if let url = URL(string: DiagnosticsReport.issuesURLString) {
                NSWorkspace.shared.open(url)
            }
        }
        prefs.test = { [weak self] in self?.begin(held:false,manual:true) }
        prefs.recordWord = { [weak self] in
            guard let self else { return }
            if self.prefs.learning { self.finish() }
            else { self.begin(held:false,manual:true,learn:true) }
        }
        prefs.login = { [weak self] in self?.login() }
        bar.button?.imagePosition = .imageOnly
        updateMenuBarIcon()
        let menu = NSMenu()
        menu.delegate = self
        bar.menu = menu
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification,NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self,selector:#selector(sleeping(_:)),name:name,object:nil)
        }
        workspace.addObserver(self,selector:#selector(switched(_:)),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        workspace.addObserver(self,selector:#selector(spaceChanged(_:)),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        keys.action = { [weak self] code, pressed in self?.key(code,pressed) }
        configure()
        refresh()
        if !prefs.accessibility || !prefs.postEvents || !defaults.bool(forKey:"seen") || !prefs.microphone || !keys.available { settings() }
        defaults.set(true,forKey:"seen")
        let watcher = Timer(timeInterval:1,target:self,selector:#selector(refreshVisiblePermissions),userInfo:nil,repeats:true)
        permissionTimer = watcher
        RunLoop.main.add(watcher,forMode:.common)
        pressure.onChange = { [weak self] level in self?.pressureChanged(level) }
        pressure.start()
        load()
        maybeOfferCloud()
    }

    private func refresh() {
        let ax = AXIsProcessTrusted()
        let post = CGPreflightPostEventAccess()
        if prefs.accessibility != ax { prefs.accessibility = ax }
        if prefs.postEvents != post { prefs.postEvents = post }
        let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "?"
        let report = "v" + version + "  ·  AX: " + (ax ? "allowed" : "denied") + "  ·  Post: " + (post ? "allowed" : "denied")
        if prefs.accessReport != report { prefs.accessReport = report }
        prefs.microphone = AVCaptureDevice.authorizationStatus(for:.audio) == .authorized
        prefs.launch = SMAppService.mainApp.status == .enabled
        prefs.memoryPressure = pressure.level.label
        prefs.cloudReady = CloudConfig.isConfigured
        prefs.cloudConsent = CloudConsent.stored().rawValue
        prefs.keySaved = CloudConfig.hasStoredKey
    }
    @objc private func refreshVisiblePermissions() {
        guard setup.isVisible else { return }
        refresh()
    }
    private func requestPasteAccess() {
        if !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        } else if !CGPreflightPostEventAccess() {
            _ = CGRequestPostEventAccess()
        }
        privacy("Accessibility")
        refresh()
    }
    private func requestPostAccess() {
        if !CGPreflightPostEventAccess() { _ = CGRequestPostEventAccess() }
        refresh()
        // If the prompt was dismissed or denied, show the pane where the
        // grant lives so the user is never stuck on a red status with no path.
        if !CGPreflightPostEventAccess() { privacy("Accessibility") }
    }
    func applicationDidBecomeActive(_ notification: Notification) { refresh() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings()
        return true
    }
    private func updateMenuBarIcon() {
        let recording = flow.phase == .recording
        bar.button?.image = recording ? recordingBarIcon : idleBarIcon
        bar.button?.setAccessibilityLabel(recording ? "PurrType recording" : "PurrType")
    }
    private func configure() {
        if current != nil { discard() }
        down = false
        keys.configure(prefs.alternate)
        prefs.shortcutOK = keys.available
        bar.button?.toolTip = "PurrType  " + prefs.shortcut
        applyEngineMode()
    }
    // MARK: Transcription engine routing (local / auto / cloud)

    private func applyEngineMode() {
        let mode = EngineMode.stored()
        if mode == .cloud && CloudConfig.isConfigured {
            // Explicit cloud mode keeps the on-device model unloaded (~3 GB
            // free). A failed cloud take reloads it on demand before falling back.
            Task { await speech.unload() }
            prefs.modelReady = false
            prefs.cloudActive = true
            prefs.status = "Cloud transcription (Voxtral 3.1) · on-device model unloaded"
        } else {
            prefs.cloudActive = false
            if mode == .cloud {
                prefs.feedback = "Cloud mode needs MISTRAL_API_KEY in the app environment · using on-device Voxtral"
            }
            load()
        }
    }

    private func pressureChanged(_ level: MemoryLevel) {
        prefs.memoryPressure = level.label
        if level == .normal { cloudOfferShown = false; return }
        maybeOfferCloud()
    }

    // Auto mode consent: at most one offer per low-memory episode, only while
    // idle, only when cloud is actually configured. "Keep On-Device" is the
    // default button — the privacy-preserving choice.
    private func maybeOfferCloud() {
        guard EngineMode.stored() == .auto,
              CloudConsent.stored() == .undecided,
              CloudConfig.isConfigured,
              pressure.level >= .warning,
              current == nil, pending.isEmpty, pasteTestJob == nil,
              !cloudOfferShown, !setup.isVisible else { return }
        cloudOfferShown = true
        let alert = NSAlert()
        alert.messageText = "Memory is low — try cloud transcription?"
        alert.informativeText = "PurrType normally transcribes on this Mac. Cloud mode streams your audio to Mistral Voxtral 3.1 and frees about 3 GB of memory. Audio leaves this Mac while cloud mode is used. You can change this anytime in Settings."
        alert.addButton(withTitle: "Keep On-Device")
        alert.addButton(withTitle: "Use Cloud")
        alert.addButton(withTitle: "Don't Ask Again")
        switch alert.runModal() {
        case .alertFirstButtonReturn: CloudConsent.declined.store()
        case .alertSecondButtonReturn: CloudConsent.accepted.store()
        default: CloudConsent.neverAsk.store()
        }
        refresh()
    }

    // MARK: Diagnostics report (opt-in export, never transcript content)

    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let crashes = payload.crashDiagnostics?.count ?? 0
            let hangs = payload.hangDiagnostics?.count ?? 0
            let cpuExceptions = payload.cpuExceptionDiagnostics?.count ?? 0
            let diskWriteExceptions = payload.diskWriteExceptionDiagnostics?.count ?? 0
            let stamp = ISO8601DateFormatter().string(from: Date())
            let line = "\(stamp) crashes=\(crashes) hangs=\(hangs) cpuExceptions=\(cpuExceptions) diskWriteExceptions=\(diskWriteExceptions)"
            Diagnostics.event("metricKit", line)
            guard let data = (line + "\n").data(using: .utf8) else { continue }
            let url = DiagnosticsReport.supportDirectory().appendingPathComponent("metricKit.txt")
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: url)
            }
        }
    }

    private func reportExtra() -> [String] {
        var extra = [
            "engine mode: \(EngineMode.stored().rawValue)",
            "cloud configured: \(CloudConfig.isConfigured)",
            "model ready: \(prefs.modelReady)",
            "memory pressure: \(pressure.level.label)",
            "previous session ended unexpectedly: \(previousCrash)"
        ]
        let dir = DiagnosticsReport.supportDirectory()
        if let crash = try? String(contentsOf: dir.appendingPathComponent("last-crash.txt"), encoding: .utf8) {
            extra.append("")
            extra.append("last exception:")
            extra.append(crash)
        }
        if let summaries = try? String(contentsOf: dir.appendingPathComponent("metricKit.txt"), encoding: .utf8),
           !summaries.isEmpty {
            extra.append("")
            extra.append("MetricKit summaries:")
            extra.append(summaries)
        }
        extra.append("")
        extra.append("last result: \(prefs.last)")
        extra.append("timing: \(prefs.timing)")
        return extra
    }

    private func exportDiagnostics() {
        if let url = DiagnosticsReport.export(extra: reportExtra()) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
            prefs.feedback = "Report saved to Desktop — attach it via Report issue"
        } else {
            prefs.feedback = "Could not write the report to Desktop"
        }
    }

    private func copyDiagnostics() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(DiagnosticsReport.build(extra: reportExtra()), forType: .string)
        prefs.feedback = "Report copied to clipboard"
    }

    private func login() {
        do {
            if prefs.launch { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
            prefs.feedback = SMAppService.mainApp.status == .requiresApproval ? "Approve PurrType in Login Items." : ""
        } catch { prefs.feedback = error.localizedDescription }
        refresh()
    }
    private func privacy(_ kind:String) {
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_" + kind) {
            NSWorkspace.shared.open(url)
        }
    }
    private func permission() {
        if AVCaptureDevice.authorizationStatus(for:.audio) == .notDetermined {
            Task {
                _ = await AVCaptureDevice.requestAccess(for:.audio)
                refresh()
            }
        } else { privacy("Microphone") }
    }
    private func load() {
        guard !prefs.loading, !prefs.modelReady else { return }
        // Explicit cloud mode keeps the on-device model unloaded.
        if EngineMode.stored() == .cloud && CloudConfig.isConfigured {
            prefs.cloudActive = true
            prefs.status = "Cloud transcription (Voxtral 3.1) · on-device model unloaded"
            return
        }
        prefs.loading = true
        prefs.status = "Loading Voxtral from cache. First download is about 3.15 GB."
        Task {
            do {
                try await speech.load()
                prefs.status = "Warming up Voxtral with the microphone off…"
                await speech.prime()
                // Pay the formatter's one-time regex compilation before the first take.
                _ = FinalText.prepare(raw:"First, warm up. Then, done.",mode:"smart",vocabulary:prefs.vocabulary)
                prefs.modelReady = true
                prefs.status = "Ready for dictation"
                if !setup.isVisible && pasteTestJob == nil && pending.isEmpty { flash("Ready",success:true) }
            } catch {
                prefs.status = "Load failed. " + error.localizedDescription
                settings()
            }
            prefs.loading = false
        }
    }

    @objc private func settings() {
        refresh()
        NSApp.activate(ignoringOtherApps:true)
        setup.makeKeyAndOrderFront(nil)
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        refresh()
        menu.removeAllItems()
        menu.autoenablesItems = false
        func item(_ title:String,_ action:Selector?,_ enabled:Bool = true) {
            let i = menu.addItem(withTitle:title,action:action,keyEquivalent:"")
            i.target = self
            i.isEnabled = enabled
        }
        item("PurrType    " + prefs.shortcut,nil,false)
        if prefs.cloudActive { item("Cloud · Voxtral 3.1",nil,false) }
        if pasteTestJob != nil {
            item("Cancel paste test",#selector(discard))
        } else if current != nil {
            if mic != nil { item("Finish dictation",#selector(finish)) }
            item("Discard",#selector(discard))
        } else if !pending.isEmpty {
            item("Copy text",#selector(copyText))
            item("Discard",#selector(discard))
        } else {
            item(prefs.modelReady ? "Start dictation" : prefs.loading ? "Preparing Voxtral…" : "Retry loading",#selector(startMenu),!prefs.loading)
        }
        if current == nil && !rawRecovery.isEmpty {
            item("Copy original transcript",#selector(copyOriginal))
        }
        if current == nil && pending.isEmpty && !recovery.isEmpty {
            item("Show last dictation",#selector(showRecovery))
        }
        if !prefs.last.isEmpty { item(prefs.last,nil,false) }
        if current == nil { 
            item("Test auto-paste (3s)",#selector(testPaste),pending.isEmpty && pasteTestJob == nil)
            if !prefs.accessibility || !prefs.postEvents {
                item("Set up automatic paste",#selector(settings))
            }
        }
        menu.addItem(.separator())
        item("Settings…",#selector(settings),current == nil)
        item("Quit PurrType",#selector(quit))
    }
    @objc private func startMenu() {
        if !prefs.modelReady { load(); return }
        Task { await Task.yield(); begin(held:false,manual:false) }
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func switched(_ note:Notification) {
        guard current != nil else { return }
        if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           app.processIdentifier == originPID { return }
        focusLost = true
        destination = nil
        hint = "Focus changed"
    }
    @objc private func spaceChanged(_ note:Notification) { if current != nil { focusLost = true; destination = nil; hint = "Focus changed" } }
    @objc private func sleeping(_ note:Notification) { down = false; discard() }
    private func key(_ code:UInt32,_ pressed:Bool) {
        if code == 2 { if pressed { discard() }; return }
        if !pressed {
            down = false
            if hold && mic != nil { finish() }
            return
        }
        guard !down else { return }
        down = true
        if mic != nil { finish(); return }
        guard current == nil else { return }
        begin(held:!defaults.bool(forKey:"toggle"), manual:false)
    }
    private func position(_ p:NSPanel) {
        if let box = (screen ?? NSScreen.main)?.visibleFrame {
            p.setFrameOrigin(NSPoint(x:box.midX-p.frame.width/2,y:box.maxY-p.frame.height-8))
        }
        p.orderFrontRegardless()
    }
    private func startEntrance() {
        animationTimer?.invalidate()
        animationTimer = nil
        island.reduced = defaults.bool(forKey:"reduced") || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        island.entrance = now
        island.needsDisplay = true
        guard !island.reduced else { return }
        let animation = Timer(timeInterval:1.0/60,target:self,selector:#selector(animateIsland),userInfo:nil,repeats:true)
        animationTimer = animation
        RunLoop.main.add(animation,forMode:.common)
    }
    @objc private func animateIsland() {
        island.needsDisplay = true
        if now-island.entrance >= IslandMotion.duration {
            animationTimer?.invalidate()
            animationTimer = nil
        }
    }

    private func resetUI() {
        animationTimer?.invalidate()
        animationTimer = nil
        hide?.cancel()
        hide = nil
        pending = ""
        review.orderOut(nil)
        review.contentView = nil
        panel.orderOut(nil)
        keys.escape(false)
    }
    private func flash(_ message:String,success:Bool = false) {
        let wasVisible = panel.isVisible
        resetUI()
        island.message = message
        island.happy = success
        island.thinking = false
        if wasVisible {
            island.entrance = -Double.infinity
            island.needsDisplay = true
        } else { startEntrance() }
        position(panel)
        expire(success ? 1100 : 2100)
    }
    private func expire(_ ms:UInt64) {
        hide = Task { [weak self] in
            do { try await Task.sleep(nanoseconds:ms*1_000_000) } catch { return }
            self?.resetUI()
        }
    }

    private func begin(held:Bool,manual:Bool,learn:Bool = false) {
        guard current == nil else { return }
        pasteTestJob?.cancel()
        pasteTestJob = nil
        guard pending.isEmpty else { position(review); return }
        screen = NSScreen.main
        let decision = EngineRouter.decide(mode: EngineMode.stored(), consent: CloudConsent.stored(),
                                           pressure: pressure.level, cloudReady: CloudConfig.isConfigured)
        sessionEngine = decision.engine
        sessionNote = decision.note ?? ""
        pendingCloudOffer = decision.askAboutCloud
        Diagnostics.event("engine","mode=\(EngineMode.stored().rawValue) pressure=\(pressure.level.label) choice=\(sessionEngine)")
        guard prefs.modelReady || sessionEngine == .cloud else { flash("Model loading…"); settings(); return }
        refresh()
        guard prefs.microphone else { settings(); permission(); return }
        resetUI()
        clearRecovery()
        let input: Microphone
        do { input = try Microphone() }
        catch {
            Diagnostics.event("error","micUnavailable")
            flash("Mic unavailable — opening Settings to fix")
            settings()
            return
        }
        let id = UUID()
        guard flow.begin(id) else { input.stop(); return }
        interrupted = false
        Diagnostics.event("recording","rate=\(input.rate) tapFrames=1024 bufferLimit=\(Microphone.bufferLimit)")
        prefs.learning = learn
        if learn {
            prefs.heard = ""
            prefs.wordHint = "Listening for up to 5 seconds. Press Stop when ready."
        }
        mic = input
        hold = held
        limited = false
        stopped = nil
        lastFrames = 0
        lastInput = now
        island.start = now
        island.message = ""
        island.happy = false
        island.thinking = false
        island.reduced = defaults.bool(forKey:"reduced") || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        island.levels = Array(repeating:0,count:23)
        island.needsDisplay = true
        let originalPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let startClicks = Destination.clicks
        Destination.route = ""
        originPID = originalPID
        focusLost = false
        startEntrance()
        position(panel)
        SoundFeedback.play(.start)
        keys.escape(true)
        updateMenuBarIcon()
        timer = Timer.scheduledTimer(timeInterval:1.0/25,target:self,selector:#selector(tick),userInfo:nil,repeats:true)
        if let timer { RunLoop.main.add(timer,forMode:.common) }
        let delay = defaults.bool(forKey:"balanced") ? 480 : 240
        let contextBias = prefs.words.map { $0.written }.filter { !$0.isEmpty }
        let stream = input.stream
        let captureEnd = input.captureEnd
        let batchTail = !defaults.bool(forKey:"legacyBatches")
        let rate = input.rate
        let engine = sessionEngine
        job = Task(priority:.userInitiated) {
            do {
                let output: Transcription
                if engine == .cloud {
                    do {
                        output = try await cloud.dictate(stream,rate:rate,delay:delay,captureEnd:captureEnd,batchTail:batchTail,contextBias:contextBias)
                    } catch let failure as CloudFailure {
                        // Automatic fallback. When the cloud engine consumed
                        // audio, replay its buffered 16 kHz samples through the
                        // on-device engine; otherwise the stream is untouched.
                        Diagnostics.event("engine","cloudFailed=\(failure.reason) replaySamples=\(failure.replaySamples?.count ?? 0)")
                        sessionNote = "Cloud unavailable · used on-device Voxtral"
                        if !(await speech.isLoaded) {
                            try await speech.load()
                            await speech.prime()
                            prefs.modelReady = true
                            prefs.status = "Ready for dictation"
                        }
                        if let samples = failure.replaySamples, !samples.isEmpty {
                            output = try await speech.dictateBuffered(samples,delay:delay)
                        } else {
                            output = try await speech.dictate(stream,rate:rate,delay:delay,captureEnd:captureEnd,batchTail:batchTail)
                        }
                    }
                } else {
                    output = try await speech.dictate(stream,rate:rate,delay:delay,captureEnd:captureEnd,batchTail:batchTail)
                }
                guard current == id else { return }
                await complete(output)
            } catch {
                guard current == id else { return }
                let failure = error as? RecognitionFailure
                let wasLearning = prefs.learning
                let partial = wasLearning ? "" : (failure?.partial ?? "")
                discard()
                Diagnostics.event("failed","partialCharacters=\(partial.count)")
                prefs.feedback = failure?.reason ?? error.localizedDescription
                prefs.last = "Couldn't transcribe that — please try again"
                if partial.isEmpty {
                    if wasLearning { prefs.wordHint = "Could not recognize keyword. Try again." }
                    flash("Check dictation")
                } else {
                    rawRecovery = partial
                    retainResult(partial)
                    showBubble(partial,reason:"Incomplete · retry")
                }
            }
        }
        hint = manual ? "Mic test" : defaults.bool(forKey:"review") ? "Copy mode" :
            !prefs.accessibility ? "Accessibility denied" : "No verified cursor"
        if !manual && !defaults.bool(forKey:"review") { Destination.prepareChatIfNeeded() }
        destination = manual || defaults.bool(forKey:"review") ? nil : Destination.focused()
        if destination != nil { hint = "Focus changed" }
        else if !manual && prefs.accessibility && !defaults.bool(forKey:"review") {
            hint = Destination.reason
            // Some browsers expose their text tree only after the first accessibility request.
            if let originalPID, Destination.canRetryFocus {
                Destination.prepareEditor()
                Task {
                    for ms:UInt64 in [120,240,400] {
                        try? await Task.sleep(nanoseconds:ms*1_000_000)
                        guard current == id, mic != nil, !focusLost, startClicks == Destination.clicks,
                              NSWorkspace.shared.frontmostApplication?.processIdentifier == originalPID else { return }
                        destination = Destination.focused()
                        hint = destination == nil ? Destination.reason : "Focus changed"
                        if destination != nil || !Destination.canRetryFocus { return }
                    }
                }
            }
        }
        if manual {
            if !learn { setup.orderOut(nil) }
            Task {
                try? await Task.sleep(nanoseconds:5_000_000_000)
                if current == id && mic != nil { finish() }
            }
        }
    }
    @objc private func tick() {
        if let input = mic {
            let reading = input.reading
            if reading.count != lastFrames { lastFrames = reading.count; lastInput = now }
            if !input.running || now-lastInput > 2 {
                interrupted = true
                finish()
                return
            }
            island.levels.removeFirst()
            island.levels.append(reading.level)
            if now-island.start >= Double(DictationStream.maxSeconds) { limited = true; finish() }
        }
        island.needsDisplay = true
    }
    @objc private func finish() {
        guard let input = mic, let id = current, flow.advance(id,to:.draining) else { return }
        stopped = now
        if prefs.learning {
            prefs.wordProcessing = true
            prefs.wordHint = "Listening finished. Checking the spelling…"
        }
        hold = false
        mic = nil
        input.stop()
        SoundFeedback.play(.stop)
        Diagnostics.event("draining","duration=\(now-island.start) frames=\(input.reading.count) interrupted=\(interrupted)")
        updateMenuBarIcon()
        island.thinking = true
    }
    private func endSession() {
        timer?.invalidate()
        timer = nil
        if prefs.learning {
            prefs.learning = false
            prefs.wordProcessing = false
            prefs.wordHint = ""
        }
        Diagnostics.event("idle","previous=\(flow.phase.rawValue)")
        flow.reset()
        destination = nil
        originPID = nil
        job = nil
        hold = false
        updateMenuBarIcon()
    }
    @objc private func discard() {
        pasteTestJob?.cancel()
        pasteTestJob = nil
        job?.cancel()
        mic?.stop()
        mic = nil
        endSession()
        resetUI()
        clearRecovery()
    }
    private func complete(_ output:Transcription) async {
        guard let id = current, let end = stopped, !Task.isCancelled,
              flow.advance(id,to:.transcribed) else { return }
        Diagnostics.event("transcribed","secondsAfterStop=\(now-end) totalSeconds=\(now-island.start) samples=\(output.frames) bytes=\(output.frames*4) tokens=\(output.tokens) status=\(output.status) rawCharacters=\(output.text.count)")
        if prefs.learning {
            let heard = (interrupted || output.requiresReview) ? "" : VoiceWord.phrase(output.text)
            endSession()
            resetUI()
            prefs.heard = heard
            prefs.wordHint = heard.isEmpty ? "No complete transcription. Try again." : "Check what Voxtral heard before saving."
            return
        }
        let recognized = now
        rawRecovery = output.text
        let mode = DictationFormat.activeMode(defaults.string(forKey:"formatMode"))
        guard !output.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
            endSession()
            prefs.last = interrupted ? "Microphone interrupted — try again" : "Didn't hear anything — try again"
            flash(interrupted ? "Check microphone" : "No speech")
            return
        }
        let result = FinalText.prepare(raw:output.text,mode:mode,vocabulary:prefs.vocabulary)
        var text = result.text
        if sessionEngine == .cloud, mode != "verbatim",
           defaults.bool(forKey:"cloudPolish"), CloudConfig.isConfigured {
            // Local slop score (plain text scanning, no model, instant):
            // decides whether a cloud polish call is worth its cost.
            // Local engine mode never runs this and never changes output.
            let band = SlopScore.band(output.text)
            if band == .normal {
                Diagnostics.event("polish","skipped band=normal score=\(SlopScore.score(output.text))")
            } else {
                let gate = band == .heavy ? CloudPolisher.heavyMinimumRetention
                                          : CloudPolisher.minimumRetention
                do {
                    let polished = try await CloudPolisher.polish(text, minimumRetention: gate)
                    // Validate the rewrite against the text the model actually
                    // received (the validated Clean output). Acceptance requires
                    // a deletion-only edit: ordered subsequence, band-gated
                    // ordered retention, literals and protected facts — any
                    // failure keeps the Clean output.
                    let verdict = ContentCheck.judgePolish(text, polished, minimumRetention: gate)
                    if verdict.accepted {
                        Diagnostics.event("polish","accepted band=\(band.rawValue) retention=\(verdict.retention)")
                        text = polished
                    } else {
                        Diagnostics.event("polish","rejected band=\(band.rawValue) ordered=\(verdict.ordered) retention=\(verdict.retention) literals=\(verdict.literals) facts=\(verdict.facts)")
                    }
                } catch {
                    Diagnostics.event("polish","failed band=\(band.rawValue)")
                }
            }
        }
        guard flow.advance(id,to:.formatted), !Task.isCancelled else { return }
        Diagnostics.event("formatted","characters=\(text.count) outcome=\(result.outcome.rawValue) fallback=\(result.usedRaw)")
        recovery = text
        let formatted = now
        Destination.dispatchedAt = nil
        let outcome: Delivery
        if interrupted { outcome = .bubble("Mic interrupted") }
        else if limited { outcome = .bubble("4 min limit") }
        else if output.status == .incomplete { outcome = .bubble("Incomplete · retry") }
        else if output.status == .replayed { outcome = .bubble("Recovered · review") }
        else if result.usedRaw { outcome = .bubble("Original · review") }
        else if !focusLost, let target = destination, !defaults.bool(forKey:"review") {
            guard flow.advance(id,to:.delivering) else { return }
            Diagnostics.event("delivering","characters=\(text.count)")
            outcome = await target.deliver(text)
        }
        // Opt-in paste-everywhere: no verifiable field, but the user asked for
        // automatic paste anywhere. Same app as when recording started, no
        // focus loss, and every safety gate inside blindPaste.
        else if !focusLost, destination == nil, !defaults.bool(forKey:"review"),
                defaults.bool(forKey:"pasteEverywhere"), let origin = originPID {
            guard flow.advance(id,to:.delivering) else { return }
            Diagnostics.event("delivering","characters=\(text.count) blind=true")
            outcome = await Destination.blindPaste(text, originPID: origin)
        }
        else { outcome = .bubble(hint) }
        guard current == id, !Task.isCancelled else { return }
        retainResult(text)
        let route = pasteDetails(destination)
        endSession()
        if !sessionNote.isEmpty { prefs.feedback = sessionNote; sessionNote = "" }
        if pendingCloudOffer { pendingCloudOffer = false; maybeOfferCloud() }
        let elapsed = now-end
        let request = Destination.dispatchedAt
        let timing = String(format:"Speech %.2f s (final pass %.2f s) · Format %.0f ms",
                            recognized-end, output.tailSeconds, (formatted-recognized)*1000)
        switch outcome {
        case .bubble: prefs.timing = timing
        default:
            if let request {
                prefs.timing = timing + String(format:"\nPaste setup %.0f ms · Stop to request %.2f s · Verification %.0f ms",
                    (request-formatted)*1000, request-end, (now-request)*1000)
            } else { prefs.timing = timing }
        }
        switch outcome {
        case .typed, .pasted:
            let verb: String
            if case .typed = outcome { verb = "Typed" } else { verb = "Pasted" }
            prefs.last = verb + String(format:" in %.2f s",elapsed) + route
            flash(verb + String(format:"  ✓  %.2f s",elapsed),success:true)
            return
        case .sent:
            prefs.last = String(format:"Unverified • %.2f s",elapsed) + route
            flash("Sent to field")
        case .bubble(let reason):
            prefs.last = reason + String(format:" • %.2f s",elapsed) + route
            showBubble(text,reason:reason)
        }
    }
    private func pasteDetails(_ target:Destination?) -> String {
        guard let target else {
            if let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, id.hasPrefix("com.openai.") {
                return " · " + id
            }
            return ""
        }
        let route = Destination.route.isEmpty ? "No write" : Destination.route
        return " · " + target.role + " · " + route
    }
    // A real paste through the same pipeline, using only a fixed test sentence.
    // The delay gives the user a chance to focus a disposable text field.
    @objc private func testPaste() {
        guard current == nil, pasteTestJob == nil, pending.isEmpty else { return }
        refresh()
        guard prefs.accessibility, !defaults.bool(forKey:"review") else {
            prefs.last = prefs.accessibility ? "Turn off copy-only mode" : "Accessibility denied"
            settings()
            return
        }
        setup.orderOut(nil)
        screen = NSScreen.main
        flash("Click a text field")
        hide?.cancel()
        keys.escape(true)
        pasteTestJob = Task { [weak self] in
            do { try await Task.sleep(nanoseconds:3_000_000_000) } catch { return }
            guard let self, !Task.isCancelled, self.current == nil else { return }
            Destination.route = ""
            let app = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let clicks = Destination.clicks
            Destination.prepareChatIfNeeded()
            var target = Destination.focused()
            if target == nil && Destination.canRetryFocus {
                Destination.prepareEditor()
                for ms:UInt64 in [120,240,400] {
                    do { try await Task.sleep(nanoseconds:ms*1_000_000) } catch { return }
                    guard !Task.isCancelled, self.current == nil else { return }
                    guard app == NSWorkspace.shared.frontmostApplication?.processIdentifier,
                          clicks == Destination.clicks else {
                        self.pasteTestJob = nil
                        self.flash("Test cancelled")
                        return
                    }
                    target = Destination.focused()
                    if target != nil || !Destination.canRetryFocus { break }
                }
            }
            guard !Task.isCancelled else { return }
            let result: Delivery
            if let target { result = await target.deliver("PurrType paste test.") }
            else { result = .bubble(Destination.reason) }
            guard !Task.isCancelled, self.current == nil else { return }
            self.pasteTestJob = nil
            let details = self.pasteDetails(target) + (self.prefs.postEvents ? " · Post on" : " · Post off")
            switch result {
            case .typed, .pasted:
                self.prefs.last = "Test confirmed" + details
                self.flash("Test passed",success:true)
            case .sent:
                self.prefs.last = "Test unverified" + details
                self.flash("Test sent",success:true)
            case .bubble(let reason):
                self.prefs.last = "Test · " + reason + details
                self.showBubble("PurrType paste test.",reason:reason)
            }
        }
    }

    private func retainResult(_ text:String) {
        recovery = text
        recoveryTimer?.cancel()
        recoveryTimer = Task { [weak self] in
            do { try await Task.sleep(nanoseconds:60_000_000_000) } catch { return }
            guard !Task.isCancelled else { return }
            self?.clearRecovery()
        }
    }
    @objc private func copyOriginal() {
        guard current == nil, !rawRecovery.isEmpty else { return }
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(rawRecovery,forType:.string) { flash("Original copied") }
    }
    private func clearRecovery() {
        rawRecovery = ""
        recoveryTimer?.cancel()
        recoveryTimer = nil
        recovery = ""
    }
    @objc private func showRecovery() {
        guard current == nil, !recovery.isEmpty else { return }
        showBubble(recovery,reason:"Last dictation")
    }
    private func showBubble(_ text:String,reason:String) {
        resetUI()
        pending = text
        let bubble = Bubble(text:text,hint:reason,copy:{ [weak self] in self?.copyText() },
                            close:{ [weak self] in self?.discard() })
        review.setContentSize(bubble.frame.size)
        review.contentView = bubble
        keys.escape(true)
        position(review)
        expire(60000)
    }
    @objc private func copyText() {
        guard !pending.isEmpty else { return }
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(pending,forType:.string) { flash("Copied  ✓",success:true) }
    }
    func applicationWillTerminate(_ note: Notification) {
        discard()
        pressure.stop()
        if let sentinel { try? FileManager.default.removeItem(at: sentinel) }
        MXMetricManager.shared.remove(self)
        permissionTimer?.invalidate()
        permissionTimer = nil
        keys.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
}
