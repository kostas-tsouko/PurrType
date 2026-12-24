import SwiftUI
import AppKit

@MainActor
final class Preferences: ObservableObject {
    @Published var status = "Loading Voxtral…"
    @Published var modelReady = false
    @Published var loading = false
    @Published var microphone = false
    @Published var accessibility = false
    @Published var postEvents = false
    @Published var accessReport = ""
    var checkAccess: (() -> Void)?
    var reveal: (() -> Void)?
    var openPrivacy: ((String) -> Void)?
    var pasteTest: (() -> Void)?
    @Published var shortcutOK = true
    @Published var last = ""
    @Published var timing = ""
    @Published var heard = ""
    @Published var wordHint = ""
    @Published var learning = false
    @Published var wordProcessing = false
    var recordWord:(() -> Void)?
    @Published var words = VoiceWord.load() {
        didSet {
            if let data = try? JSONEncoder().encode(words) {
                UserDefaults.standard.set(data,forKey:"voiceWords")
            }
            vocabulary = Vocabulary(words)
        }
    }
    private(set) var vocabulary = Vocabulary(VoiceWord.load())
    @Published var feedback = ""
    @Published var alternate = UserDefaults.standard.bool(forKey:"alternate") {
        didSet { UserDefaults.standard.set(alternate,forKey:"alternate"); changed?() }
    }
    var changed: (() -> Void)?
    var shortcut: String { alternate ? "⌃ ⇧ D" : "⌃ ⌥ Space" }
    var voice: (() -> Void)?
    var access: (() -> Void)?
    var postAccess: (() -> Void)?
    var retry: (() -> Void)?
    var test: (() -> Void)?
    var login: (() -> Void)?
    @Published var launch = false
    @Published var engineMode = EngineMode.stored().rawValue {
        didSet { UserDefaults.standard.set(engineMode,forKey:EngineMode.defaultsKey); changed?() }
    }
    @Published var memoryPressure = "normal"
    @Published var cloudReady = false
    @Published var cloudActive = false
    @Published var cloudConsent = CloudConsent.stored().rawValue
    @Published var keySaved = false
    var saveKey: ((String) -> Void)?
    var clearKey: (() -> Void)?
    var exportDiagnostics: (() -> Void)?
    var copyDiagnostics: (() -> Void)?
    var reportIssue: (() -> Void)?
}

// Consistent card container used across the setup window.
private struct SetupCard<Content: View>: View {
    let tint: Color
    let opacity: Double
    let content: Content
    init(tint: Color = .purple, opacity: Double = 0.08, @ViewBuilder content: () -> Content) {
        self.tint = tint
        self.opacity = opacity
        self.content = content()
    }
    var body: some View {
        content
            .padding(14)
            .background(tint.opacity(opacity), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct StatusPill: View {
    let text: String
    let systemImage: String
    let color: Color
    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }
}

// Whole-header-clickable collapsible section. DisclosureGroup's hit area
// on macOS is only the chevron, which is fiddly to hit; this makes the
// entire title row toggle the section. Internal so WordEditor can reuse it.
struct CollapsibleSection<Content: View>: View {
    let title: String
    let icon: String?
    @Binding var isExpanded: Bool
    let content: Content

    init(_ title: String, isExpanded: Binding<Bool>, icon: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self._isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    if let icon {
                        Image(systemName: icon).foregroundStyle(.secondary)
                    }
                    Text(title).font(.callout.weight(.semibold))
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, 6)
            if isExpanded {
                content
            }
        }
    }
}

// First-run onboarding: three steps only — engine, permissions, done.
// Everything else lives in Settings (More options / Advanced), and
// permission warnings appear only while something is actually missing.
struct OnboardingView: View {
    @ObservedObject var prefs: Preferences
    @AppStorage("hasOnboarded") var hasOnboarded = false
    @State private var step = 1
    @State private var engine = "local"
    @State private var keyInput = ""

    private var autoPasteReady: Bool { prefs.accessibility && prefs.postEvents }
    private var permissionsDone: Bool { prefs.microphone && autoPasteReady }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: IslandView.logoImage(pixel: 3))
                    .renderingMode(.template)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 40, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to PurrType").font(.title2.bold())
                    Text("Step \(step) of 3").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Group {
                if step == 1 { engineStep }
                else if step == 2 { permissionsStep }
                else { doneStep }
            }
            Spacer()
            navigation
        }
        .padding(24)
        .frame(width: 512)
        .tint(.purple)
        .onAppear { engine = prefs.engineMode == "cloud" ? "cloud" : "local" }
    }

    // MARK: Step 1 — engine

    private var engineStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How should PurrType transcribe?").font(.title3.bold())
            engineOption(title: "On this Mac",
                         subtitle: "Private, offline, free. Voxtral runs locally on your Mac.",
                         tag: "local", icon: "lock.shield.fill")
            engineOption(title: "Cloud 3.1",
                         subtitle: "Mistral Voxtral in the cloud — needs an API key and internet. Audio and vocabulary hints go to Mistral.",
                         tag: "cloud", icon: "cloud.fill")
            if engine == "cloud" {
                HStack(spacing: 8) {
                    SecureField("Mistral API key", text: $keyInput)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { saveKey() }
                    Button(prefs.keySaved ? "Replace" : "Save") { saveKey() }
                        .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Text(prefs.keySaved
                     ? "Key saved in your Keychain — cloud mode is ready."
                     : "Create a free key at console.mistral.ai, or add it later in Settings.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text("You can change this anytime in Settings.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func engineOption(title: String, subtitle: String, tag: String, icon: String) -> some View {
        Button {
            engine = tag
            prefs.engineMode = tag
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(engine == tag ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.callout.weight(.semibold))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if engine == tag {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                }
            }
            .padding(14)
            .background(engine == tag ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(engine == tag ? Color.accentColor : Color.clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }

    private func saveKey() {
        guard !keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        prefs.saveKey?(keyInput)
        keyInput = ""
    }

    // MARK: Step 2 — permissions

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Two quick permissions").font(.title3.bold())
            permissionRow(done: prefs.microphone, title: "Microphone",
                          note: "PurrType hears you only while you dictate. macOS will ask once — choose Allow.") {
                Button("Allow microphone") { prefs.voice?() }
                    .buttonStyle(.borderedProminent)
            }
            permissionRow(done: autoPasteReady, title: "Auto-paste",
                          note: "Types your dictation into any text field. Needs Accessibility, then keyboard events — choose Allow for both.") {
                if !prefs.accessibility {
                    Button("Enable auto-paste") { prefs.access?() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Allow keyboard events") { prefs.postAccess?() }
                        .buttonStyle(.borderedProminent)
                }
            }
            HStack(spacing: 16) {
                Button("Recheck") { prefs.checkAccess?() }.controlSize(.small)
                Button("Open Accessibility settings") { prefs.openPrivacy?("Accessibility") }.controlSize(.small)
            }
            if !prefs.feedback.isEmpty {
                Text(prefs.feedback).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func permissionRow<Action: View>(done: Bool, title: String, note: String,
                                             @ViewBuilder action: () -> Action) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(done ? Color.green : Color.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.callout.weight(.semibold))
                Text(note).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !done { action() }
            }
            Spacer()
        }
        .padding(14)
        .background(Color.secondary.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Step 3 — done

    private var doneStep: some View {
        VStack(spacing: 14) {
            Image(nsImage: IslandView.logoImage(pixel: 3))
                .renderingMode(.template)
                .foregroundStyle(Color.accentColor)
                .frame(width: 72, height: 64)
            Text("You're ready").font(.title2.bold())
            Text("Click any text field, then press \(prefs.shortcut) and speak. Press again to stop · Esc cancels.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("No auto-paste yet? Dictation still lands on your clipboard — press ⌘V to paste.")
                .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Navigation

    private var navigation: some View {
        VStack(spacing: 10) {
            HStack {
                if step > 1 {
                    Button("Back") { step -= 1 }.controlSize(.large)
                }
                Spacer()
                if step < 3 {
                    Button("Continue") { step += 1 }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(step == 2 && !permissionsDone)
                } else {
                    Button("Start dictating") { finish() }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                }
            }
            if step == 2 && !permissionsDone {
                Button("Skip for now — finish setup later in Settings") { finish() }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func finish() {
        hasOnboarded = true
        NSApp.keyWindow?.orderOut(nil)
    }
}

struct Setup: View {
    @ObservedObject var prefs: Preferences
    @AppStorage("toggle") var toggle = false
    @AppStorage("legacyBatches") var legacyBatches = false
    @AppStorage("balanced") var balanced = false
    @AppStorage("chatRoute") var chatRoute = "menu"
    @AppStorage("chatContainer") var chatContainer = false
    @AppStorage("nativeFirst") var nativeFirst = false
    @AppStorage("pasteEverywhere") var pasteEverywhere = false
    @AppStorage("restoreClipboardAfterPaste") var restoreClipboard = false
    @AppStorage("formatMode") var formatMode = "cleanup"
    @AppStorage("soundFeedback") var soundFeedback = true
    @AppStorage("hasOnboarded") var hasOnboarded = false
    @AppStorage("cloudPolish") var cloudPolish = false
    @AppStorage("review") var review = false
    @AppStorage("reduced") var reduced = false
    @State private var showKeywords = false
    @State private var showMore = false
    @State private var showAdvanced = false
    @State private var keyInput = ""

    private var autoPasteReady: Bool { prefs.accessibility && prefs.postEvents }

    var body: some View {
        Group {
            if !hasOnboarded {
                OnboardingView(prefs: prefs)
            } else {
                settingsScroll
            }
        }
        .tint(.purple)
    }

    private var settingsScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if prefs.loading || !prefs.modelReady {
                    Text(prefs.status).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Permission UI appears only while something is actually missing.
                if !prefs.microphone { microphoneCard }
                else if !autoPasteReady { autoPasteCard }
                else { readyLine }
                if !prefs.feedback.isEmpty {
                    Text(prefs.feedback).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                SetupCard(opacity: 0.06) { engineCard }
                CollapsibleSection("More options", isExpanded: $showMore) {
                    VStack(alignment: .leading, spacing: 14) {
                        shortcutCard
                        SetupCard(opacity: 0.06) { textModeRow }
                        SetupCard(opacity: 0.06) { soundRow }
                        if prefs.engineMode == "cloud" { SetupCard(opacity: 0.06) { polishRow } }
                        pasteEverywhereRow
                    }
                    .padding(.top, 8)
                }
                Divider()
                CollapsibleSection("Voice keywords", isExpanded: $showKeywords) {
                    WordEditor(prefs: prefs).padding(.top, 8)
                }
                CollapsibleSection("Advanced", isExpanded: $showAdvanced) { advancedContent }
                Divider()
                bottomBar
            }
            .padding(20)
            .frame(width: 520)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: IslandView.logoImage(pixel: 3))
                .renderingMode(.template)
                .foregroundStyle(Color.accentColor)
                .frame(width: 52, height: 46)
                .padding(6)
                .background(Color.accentColor.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("PurrType").font(.title2.bold())
                Text(prefs.cloudActive ? "Voxtral 3.1 cloud · audio leaves this Mac" : "Voxtral dictation · private · on this Mac")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if prefs.loading {
                ProgressView().controlSize(.small)
            } else if prefs.cloudActive {
                StatusPill(text: "Cloud", systemImage: "cloud.fill", color: .blue)
            } else if !prefs.modelReady {
                Button("Retry") { prefs.retry?() }.controlSize(.small)
            } else if prefs.microphone && autoPasteReady {
                StatusPill(text: "Ready", systemImage: "checkmark.circle.fill", color: .green)
            } else {
                StatusPill(text: "Setup", systemImage: "exclamationmark.circle.fill", color: .orange)
            }
        }
    }

    // MARK: State-driven setup cards

    private var microphoneCard: some View {
        SetupCard(tint: .orange, opacity: 0.10) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Microphone access needed", systemImage: "mic.fill").font(.headline)
                Text("PurrType hears you only while you dictate. macOS will ask once.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Allow microphone") { prefs.voice?() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Button("Open Microphone settings") { prefs.openPrivacy?("Microphone") }.controlSize(.small)
            }
        }
    }

    private var autoPasteCard: some View {
        SetupCard() {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Auto-paste", systemImage: "keyboard").font(.headline)
                    Spacer()
                    StatusPill(text: "Not set up", systemImage: "exclamationmark.circle.fill", color: .orange)
                }
                Text("Dictation works already: your text is copied and you press ⌘V. Turn on auto-paste to type it for you.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !prefs.accessibility {
                    Button("Enable auto-paste") { prefs.access?() }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                    Text("macOS will ask for Accessibility access. If no prompt appears, open Accessibility settings and toggle PurrType on.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    Button("Allow keyboard events") { prefs.postAccess?() }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                    Text("macOS asks separately for posting keys, which the ⌘V fallback needs. Choose Allow.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 16) {
                    Button("Recheck") { prefs.checkAccess?() }.controlSize(.small)
                    Button("Open Accessibility settings") { prefs.openPrivacy?("Accessibility") }.controlSize(.small)
                    Button("Show app in Finder") { prefs.reveal?() }.controlSize(.small)
                }
            }
        }
    }

    private var readyLine: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text("Auto-paste ready — click any text field and speak")
                .font(.callout).foregroundStyle(.secondary)
            Spacer()
            Button("Test") { prefs.pasteTest?() }.controlSize(.small).disabled(review)
        }
    }

    // MARK: Always-visible core controls

    private var soundRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Sound feedback", isOn: $soundFeedback).font(.callout)
            Text("Short chimes when recording starts and stops, so you know without looking.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var polishRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("AI polish (cloud)", isOn: $cloudPolish).font(.callout)
            Text("A Mistral text model rewrites your transcript shorter. Kept only if local checks confirm it removed nothing but filler occurrences — hesitations anywhere, discourse markers only when set off by punctuation — with every other word in its original order and sentence punctuation unchanged. Anything else falls back to the normal Clean output. The checks are conservative but can't guarantee meaning preservation in every case. Sends text to Mistral.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var shortcutCard: some View {
        SetupCard(tint: .purple, opacity: 0.10) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(prefs.shortcut).font(.system(.title3, design: .monospaced).bold())
                    Spacer()
                    Picker("", selection: $prefs.alternate) {
                        Text("⌃ ⌥ Space").tag(false)
                        Text("⌃ ⇧ D").tag(true)
                    }.labelsHidden().frame(width: 142)
                }
                Text(toggle ? "Press once to start, again to stop" : "Hold to speak, release to stop")
                    .font(.callout)
                Text(prefs.shortcutOK ? "Click into a text field first · Esc cancels"
                                     : "Shortcut unavailable — pick the other one or use the menu bar")
                    .font(.caption)
                    .foregroundStyle(prefs.shortcutOK ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Tap to start, tap again to stop", isOn: $toggle).font(.callout)
            }
        }
    }

    private var textModeRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Text mode").font(.callout.weight(.semibold))
                Spacer()
                Picker("", selection: $formatMode) {
                    Text("Clean").tag("cleanup")
                    Text("Verbatim").tag("verbatim")
                }.labelsHidden().pickerStyle(.menu).frame(width: 180)
            }
            Text(formatMode == "verbatim"
                 ? "Keep every dictated word exactly as transcribed."
                 : "Remove hesitation sounds and clear fillers. Tidy punctuation and paragraphs while keeping your wording.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Transcription engine (local / auto / cloud)

    private var engineCaption: String {
        switch prefs.engineMode {
        case "cloud": return "Streams audio and vocabulary hints to Mistral Voxtral 3.1 — needs a Mistral API key (saved in your Keychain) and internet. Audio leaves this Mac."
        case "auto": return "When memory runs low, Auto uses your saved choice. Cloud sends audio and vocabulary hints to Mistral."
        default: return "Voxtral runs offline after the first model download."
        }
    }

    private var consentLabel: String {
        switch prefs.cloudConsent {
        case "accepted": return "use cloud"
        case "declined": return "keep on-device"
        case "neverAsk": return "don't ask again"
        default: return "not asked yet"
        }
    }

    private var engineCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Transcription").font(.callout.weight(.semibold))
                Spacer()
                Picker("", selection: $prefs.engineMode) {
                    Text("On this Mac").tag("local")
                    Text("Auto").tag("auto")
                    Text("Cloud 3.1").tag("cloud")
                }.labelsHidden().pickerStyle(.segmented).frame(width: 250)
            }
            Text(engineCaption)
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                Label("Memory \(prefs.memoryPressure)", systemImage: "memorystick")
                Label(prefs.cloudReady ? "API key found" : "No API key", systemImage: "key")
                    .foregroundStyle(prefs.cloudReady ? Color.secondary : Color.orange)
            }
            .font(.caption).foregroundStyle(.secondary)
            if prefs.engineMode == "auto" {
                Text("Cloud answer: \(consentLabel)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if prefs.engineMode != "local" {
                HStack(spacing: 8) {
                    SecureField("Mistral API key", text: $keyInput)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            if !keyInput.isEmpty { prefs.saveKey?(keyInput); keyInput = "" }
                        }
                    Button(prefs.keySaved ? "Replace" : "Save") {
                        prefs.saveKey?(keyInput)
                        keyInput = ""
                    }
                    .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if prefs.keySaved {
                        Button("Clear") { prefs.clearKey?() }
                    }
                }
                Text(prefs.keySaved
                     ? "Key saved in your Keychain — cloud mode is ready"
                     : "Cloud needs a Mistral API key — create one free at console.mistral.ai")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var pasteEverywhereRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Allow paste into unverified fields", isOn: $pasteEverywhere)
            Text("PurrType blocks known terminals and detected secure fields. An unverified field may still be sensitive.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Advanced

    private var advancedContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recognition").font(.callout)
                Spacer()
                Picker("", selection: $balanced) {
                    Text("Fast").tag(false)
                    Text("Balanced").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 180)
            }
            Toggle("Batch queued audio after Stop",
                   isOn: Binding(get: { !legacyBatches }, set: { legacyBatches = !$0 }))
            Toggle("Restore my old clipboard after paste", isOn: $restoreClipboard)
            Text("Off: the transcript stays on the clipboard (instant paste). On: your previous clipboard content is restored, with a short wait.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle("Try native typing before Paste", isOn: $nativeFirst)
            Toggle("Always show copy bubble (disable typing and paste)", isOn: $review)
            Toggle("Reduce motion", isOn: $reduced)
            Toggle("Open at login", isOn: Binding(get: { prefs.launch }, set: { _ in prefs.login?() }))
            SetupCard() {
                VStack(alignment: .leading, spacing: 8) {
                    Label("ChatGPT desktop", systemImage: "text.bubble").font(.headline)
                    Picker("Paste method", selection: $chatRoute) {
                        Text("Edit menu").tag("menu")
                        Text("⌘V").tag("keys")
                        Text("Native").tag("native")
                    }.pickerStyle(.segmented)
                    Toggle("Allow ChatGPT to paste when the field is hidden", isOn: $chatContainer)
                    Text("For “No focused control”, AXGroup or AXWebArea. Only the same active ChatGPT window can receive Paste. Check your cursor first. This can replace a selection or paste into another control. Avoid terminals and private fields.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !prefs.timing.isEmpty {
                Text(prefs.timing).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            if !prefs.accessReport.isEmpty {
                Text(prefs.accessReport).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if !prefs.feedback.isEmpty {
                Text(prefs.feedback).font(.caption).foregroundStyle(.secondary)
            }
            SetupCard() {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Diagnostics", systemImage: "stethoscope").font(.headline)
                    Text("Exports app version, Mac model, permissions and timing stats to your Desktop. Review the report before sharing.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 12) {
                        Button("Export report") { prefs.exportDiagnostics?() }.controlSize(.small)
                        Button("Copy report") { prefs.copyDiagnostics?() }.controlSize(.small)
                        Button("Report issue") { prefs.reportIssue?() }.controlSize(.small)
                    }
                    Text("To send it: Export report, then Report issue, and attach the file from your Desktop to the GitHub issue.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 8)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack {
            Text(prefs.last.isEmpty ? "Up to 4 min per take · Esc discards" : prefs.last)
                .lineLimit(2).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Spacer()
            Button("Mic test") { prefs.test?() }
                .disabled((!prefs.modelReady && !prefs.cloudActive) || !prefs.microphone).controlSize(.small)
            Button("Done") { NSApp.keyWindow?.orderOut(nil) }.buttonStyle(.borderedProminent)
        }
    }
}
