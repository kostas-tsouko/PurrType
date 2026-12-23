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
    @AppStorage("formatMode") var formatMode = "smart"
    @AppStorage("review") var review = false
    @AppStorage("reduced") var reduced = false
    @State private var showKeywords = false
    @State private var showAdvanced = false
    var body: some View {
        ScrollView {
        VStack(alignment:.leading, spacing:10) {
            HStack {
                Image(systemName:"cat.fill").font(.system(size:36)).foregroundStyle(.purple)
                VStack(alignment:.leading, spacing:3) {
                    Text("PurrType").font(.title.bold())
                    Text("Mistral Voxtral  •  English  •  On this Mac").foregroundStyle(.secondary)
                }
                Spacer()
                if prefs.loading { ProgressView().controlSize(.small) }
                else if !prefs.modelReady { Button("Retry") { prefs.retry?() } }
            }
            Text(prefs.status).font(.callout).lineLimit(3).fixedSize(horizontal:false, vertical:true)
            VStack(alignment:.leading, spacing:9) {
                HStack {
                    Text(toggle ? "Press to start and stop" : "Hold to speak").font(.headline)
                    Spacer()
                    Picker("",selection:$prefs.alternate) {
                        Text("⌃ ⌥ Space").tag(false)
                        Text("⌃ ⇧ D").tag(true)
                    }.labelsHidden().frame(width:142)
                }
                Text(prefs.shortcutOK ? "Place your cursor in Notes. Speak when the kitten appears. Escape cancels." : "Shortcut unavailable. Pick the other shortcut or use the menu bar.")
                    .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Toggle("Tap to start, tap again to stop",isOn:$toggle)
            }.padding(14).background(Color.purple.opacity(0.10),in:RoundedRectangle(cornerRadius:14))
            HStack {
                Text("Text mode")
                Spacer()
                Picker("",selection:$formatMode) {
                    Text("Smart").tag("smart")
                    Text("Clean").tag("clean")
                    Text("Verbatim").tag("verbatim")
                }.labelsHidden().pickerStyle(.segmented).frame(width:260)
            }
            Text("Smart structures prompts and fixes small grammar slips. Clean tidies text and grammar. Verbatim keeps every word exactly as spoken.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Label("Microphone",systemImage:"mic.fill")
                Spacer()
                Button(prefs.microphone ? "Allowed" : "Enable") { prefs.voice?() }.disabled(prefs.microphone)
            }
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Label("Automatic paste",systemImage:"keyboard").font(.headline)
                    Spacer()
                    if prefs.accessibility && prefs.postEvents {
                        Label("Ready",systemImage:"checkmark.circle.fill").foregroundStyle(.green).font(.caption)
                    } else {
                        Label("Needs access",systemImage:"exclamationmark.circle.fill").foregroundStyle(.orange).font(.caption)
                    }
                }
                HStack(spacing:16) {
                    Label("Accessibility",systemImage:prefs.accessibility ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundStyle(prefs.accessibility ? Color.green : Color.secondary)
                    Label("Keyboard events",systemImage:prefs.postEvents ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundStyle(prefs.postEvents ? Color.green : Color.secondary)
                }.font(.caption)
                if !prefs.accessibility {
                    Text("Open Accessibility. If PurrType is already enabled, remove the old entry, add the current app and reopen it.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Button("Open access settings") { prefs.access?() }
                        Button("Show app") { prefs.reveal?() }
                        Spacer()
                        Button("Recheck") { prefs.checkAccess?() }
                    }.controlSize(.small)
                } else if !prefs.postEvents {
                    Text("Accessibility is on. macOS asks separately for posting keys, which the ⌘V fallback needs. Choose Allow when macOS prompts.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Button("Allow keyboard events") { prefs.postAccess?() }.buttonStyle(.borderedProminent)
                        Spacer()
                        Button("Recheck") { prefs.checkAccess?() }
                    }.controlSize(.small)
                }
                HStack {
                    Button("Test auto-paste") { prefs.pasteTest?() }.disabled(!prefs.accessibility || review)
                    Text("Switch to a blank note within 3 seconds.").font(.caption).foregroundStyle(.secondary)
                }.controlSize(.small)
            }.padding(12).background(Color.purple.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
            Toggle("Auto-paste everywhere (⌘V fallback)",isOn:$pasteEverywhere)
            Text("When no field can be verified, pastes into the app you started in (⌘V, or Edit → Paste when keyboard events are off). Can replace a selection; terminals and password apps are always refused.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false, vertical:true)
            Text("Audio stays on this Mac. The transcript stays on your clipboard so you can paste it again.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Toggle("Restore my old clipboard after paste",isOn:$restoreClipboard)
            Text("Off (default): the transcript stays on the clipboard and paste is instant — you can paste it again anywhere. On: your previous clipboard content is restored after each paste, with a short wait.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            DisclosureGroup("Voice keywords",isExpanded:$showKeywords) {
                WordEditor(prefs:prefs).padding(.top,6)
            }
            DisclosureGroup("Advanced",isExpanded:$showAdvanced) {
                VStack(alignment:.leading,spacing:10) {
                    HStack {
                        Text("Recognition")
                        Spacer()
                        Picker("",selection:$balanced) {
                            Text("Fast").tag(false)
                            Text("Balanced").tag(true)
                        }.labelsHidden().pickerStyle(.segmented).frame(width:190)
                    }
                    Toggle("Batch queued audio after Stop",isOn:Binding(get:{ !legacyBatches },set:{ legacyBatches = !$0 }))
                    if !prefs.timing.isEmpty {
                        Text(prefs.timing).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                    }
                    VStack(alignment:.leading,spacing:8) {
                        Label("ChatGPT desktop",systemImage:"text.bubble").font(.headline)
                        Picker("Paste method",selection:$chatRoute) {
                            Text("Edit menu").tag("menu")
                            Text("⌘V").tag("keys")
                            Text("Native").tag("native")
                        }.pickerStyle(.segmented)
                        Toggle("Allow ChatGPT to paste when the field is hidden",isOn:$chatContainer)
                        Text("For “No focused control”, AXGroup or AXWebArea. Only the same active ChatGPT window can receive Paste. Check your cursor first. This can replace a selection or paste into another control. Avoid terminals and private fields.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }.padding(12).background(Color.purple.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
                    Toggle("Try native typing before Paste",isOn:$nativeFirst)
                    Toggle("Always show copy bubble (disable typing and paste)",isOn:$review)
                    Toggle("Reduce motion",isOn:$reduced)
                    Toggle("Open at login",isOn:Binding(get:{ prefs.launch },set:{ _ in prefs.login?() }))
                    DisclosureGroup("Smart formatting examples") {
                        VStack(alignment:.leading,spacing:6) {
                            Text("Task colon Fix login. Constraints colon Keep OAuth. Output format colon A diff.")
                            Text("Current behavior colon Nothing happens. Expected behavior colon Paste once.")
                            Text("Checklist colon First build then run tests.")
                            Text("Bullet point Swift. Bullet point React.")
                        }.font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                    if !prefs.accessReport.isEmpty {
                        Text(prefs.accessReport).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    if !prefs.feedback.isEmpty { Text(prefs.feedback).font(.caption).foregroundStyle(.secondary) }
                }.padding(.top,6)
            }
            Divider()
            HStack {
                Text(prefs.last.isEmpty ? "4 min per take   •   Press Esc to discard" : prefs.last)
                    .lineLimit(2).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button("Mic test • 5 sec") { prefs.test?() }.disabled(!prefs.modelReady || !prefs.microphone)
                Button("Done") { NSApp.keyWindow?.orderOut(nil) }.buttonStyle(.borderedProminent)
            }
        }.padding(22).frame(width:460)
        }.tint(.purple)
    }
}

