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
    @State private var showAdvanced = false
    @State private var keyInput = ""

    private var autoPasteReady: Bool { prefs.accessibility && prefs.postEvents }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if !hasOnboarded { welcomeCard }
                if prefs.loading || !prefs.modelReady {
                    Text(prefs.status).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Permission UI appears only while something is actually missing.
                if !prefs.microphone { microphoneCard }
                else if !autoPasteReady { autoPasteCard }
                else { readyLine }
                shortcutCard
                SetupCard(opacity: 0.06) { textModeRow }
                SetupCard(opacity: 0.06) { soundRow }
                SetupCard(opacity: 0.06) { engineCard }
                if prefs.engineMode == "cloud" { SetupCard(opacity: 0.06) { polishRow } }
                pasteEverywhereRow
                Divider()
                DisclosureGroup("Voice keywords", isExpanded: $showKeywords) {
                    WordEditor(prefs: prefs).padding(.top, 8)
                }
                DisclosureGroup("Advanced", isExpanded: $showAdvanced) { advancedContent }
                Divider()
                bottomBar
            }
            .padding(20)
            .frame(width: 520)
        }
        .tint(.purple)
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
                    Text("macOS will ask for Accessibility access. If PurrType is already listed there, remove the old entry first.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    Button("Allow keyboard events") { prefs.postAccess?() }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                    Text("macOS asks separately for posting keys, which the ⌘V fallback needs. Choose Allow.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 16) {
                    Button("Recheck") { prefs.checkAccess?() }.controlSize(.small)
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

    // MARK: First-run onboarding

    private var welcomeCard: some View {
        SetupCard(tint: .purple, opacity: 0.10) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Welcome to PurrType", systemImage: "cat.fill").font(.headline)
                Text("Three quick steps and you're dictating.")
                    .font(.callout).foregroundStyle(.secondary)
                onboardingStep(1, "Allow microphone access", done: prefs.microphone)
                onboardingStep(2, "Enable auto-paste", done: autoPasteReady)
                onboardingStep(3, "Click any text field and speak", done: false)
                Button("Get started") { hasOnboarded = true }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!prefs.microphone || !autoPasteReady)
                if !prefs.microphone || !autoPasteReady {
                    Text("Finish steps 1–2 below, then press Get started.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func onboardingStep(_ number: Int, _ text: String, done: Bool) -> some View {
        HStack(spacing: 8) {
            if done {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Text("\(number)").font(.caption.bold()).foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().stroke(Color.secondary, lineWidth: 1))
            }
            Text(text).font(.callout)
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
        case "cloud": return "Streams audio to Mistral Voxtral 3.1 — needs a Mistral API key (saved in your Keychain) and internet. Audio leaves this Mac."
        case "auto": return "On this Mac unless memory runs low — then asks once whether cloud is OK."
        default: return "Voxtral runs on this Mac — private, offline, free."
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
            Toggle("Auto-paste everywhere", isOn: $pasteEverywhere)
            Text("For apps PurrType can't verify, like web chats. Terminals and password fields are always refused.")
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
                    Text("Exports app version, Mac model, permissions and timing stats to your Desktop. Never includes dictated text or audio — you choose what to send.")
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
                .disabled(!prefs.modelReady || !prefs.microphone).controlSize(.small)
            Button("Done") { NSApp.keyWindow?.orderOut(nil) }.buttonStyle(.borderedProminent)
        }
    }
}
