import AppKit
import ApplicationServices
import Carbon

// Look at the focused control, never request its document contents.
@MainActor
struct Destination {
    let pid: pid_t
    let field: AXUIElement
    let window: AXUIElement
    let caret: CFIndex?
    let count: Int?
    let writable: Bool
    let preferPaste: Bool
    let role: String
    let desktopChat: Bool
    let containerOnly: Bool
    var windowOnly: Bool { containerOnly && role == "AXWindow" }
    static var dispatchedAt: Double?
    private static func markSent() { dispatchedAt = ProcessInfo.processInfo.systemUptime }
    static var route = ""
    let clickCount: UInt64

    static var clicks: UInt64 {
        UInt64(CGEventSource.counterForEventType(.hidSystemState,eventType:.leftMouseDown)) +
        UInt64(CGEventSource.counterForEventType(.hidSystemState,eventType:.rightMouseDown))
    }

    private static func read(_ item: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(item, name as CFString, &value) == .success else { return nil }
        return value
    }
    private static func element(_ item: AXUIElement, _ name: String) -> AXUIElement? {
        guard let ref = read(item, name), CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        return (ref as! AXUIElement)
    }
    static var reason = ""
    // Electron editors can initially present the whole window as a single group.
    static func prepareEditor() {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              let bundle = app.bundleIdentifier?.lowercased() else { return }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.12)
        if PastePolicy.isChat(bundle) || ["vscode","cursor","sublime_merge","slack","discord","notion","obsidian","windsurf","codium","electron","teams","chatgpt"].contains(where:{bundle.contains($0)}) {
            _ = AXUIElementSetAttributeValue(root,"AXManualAccessibility" as CFString,true as CFTypeRef)
        }
        if PastePolicy.desktopChat(bundle) || ["chrome","brave","edge","arc.browser","chromium"].contains(where:{bundle.contains($0)}) {
            _ = AXUIElementSetAttributeValue(root,"AXEnhancedUserInterface" as CFString,true as CFTypeRef)
        }
    }
    static var canRetryFocus: Bool {
        reason.hasPrefix("No input") || reason == "No focused control" ||
        reason == "Window unavailable" || reason == "Caret unavailable"
    }
    static func prepareChatIfNeeded() {
        guard let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
              PastePolicy.desktopChat(id) else { return }
        prepareEditor()
    }

    static func focused() -> Destination? {
        reason = "Accessibility denied"
        guard AXIsProcessTrusted() else { return nil }
        reason = "Secure input"
        guard !IsSecureEventInputEnabled() else { return nil }
        reason = "Excluded app"
        guard let app = NSWorkspace.shared.frontmostApplication,
              let bundle = app.bundleIdentifier?.lowercased(), bundle != Bundle.main.bundleIdentifier?.lowercased(),
              !PastePolicy.excluded(bundle)
        else { return nil }
        let pid = app.processIdentifier
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.15)
        reason = "No focused control"
        // Some applications expose a more specific focus via the system-wide element.
        // Query only focused references, not a document's accessibility tree.
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system,0.12)
        let chat = PastePolicy.desktopChat(bundle)
        let activeWindow = element(root,"AXFocusedWindow")
        var candidates = [element(system,"AXFocusedUIElement"), element(root,"AXFocusedUIElement")].compactMap { $0 }
        if chat, let activeWindow, let focusedChild = element(activeWindow,"AXFocusedUIElement") {
            candidates.append(focusedChild)
        }
        var opaque: AXUIElement?
        let allowContainer = UserDefaults.standard.bool(forKey:"chatContainer")
        var containerOnly = false
        // Chromium may report the text node inside contenteditable as focused.
        // Follow only the focus chain and its nearest enclosing editor.
        var fieldCandidate: AXUIElement?
        var supported = false
        var composer = false
        var visited = [AXUIElement]()
        scan: for candidate in candidates {
            var owner: pid_t = 0
            guard AXUIElementGetPid(candidate,&owner) == .success, owner == pid else { continue }
            AXUIElementSetMessagingTimeout(candidate,0.15)
            let nested = element(candidate,"AXFocusedUIElement")
            for anchor in [nested, candidate].compactMap({ $0 }) {
                var node: AXUIElement? = anchor
                for _ in 0..<6 {
                    guard let current = node, !visited.contains(where:{ CFEqual($0,current) }),
                          AXUIElementGetPid(current,&owner) == .success, owner == pid else { break }
                    visited.append(current)
                    AXUIElementSetMessagingTimeout(current,0.15)
                    let kind = read(current,"AXRole") as? String ?? "unknown"
                    if ["AXWindow","AXApplication","AXSheet","AXDialog"].contains(kind) { break }
                    if reason == "No focused control" { reason = "No input (" + String(kind.prefix(16)) + ")" }
                    let sub = (read(current,"AXSubrole") as? String ?? "").lowercased()
                    if (read(current,"AXProtectedContent") as? Bool) == true ||
                        ["secure","password","protected","terminal"].contains(where:{ sub.contains($0) }) {
                        reason = "Protected or read-only"
                        return nil
                    }
                    var settable = DarwinBoolean(false)
                    let write = AXUIElementIsAttributeSettable(current,"AXSelectedText" as CFString,&settable) == .success && settable.boolValue
                    let dom = read(current,"AXDOMIdentifier") as? String
                    let identifier = chat ? read(current,"AXIdentifier") as? String : nil
                    let isComposer = dom == "prompt-textarea" || identifier == "prompt-textarea"
                    if chat, CFEqual(current,anchor), opaque == nil,
                       PastePolicy.chatContainer(bundle:bundle,enabled:allowContainer,role:kind),
                       (read(current,"AXFocused") as? Bool) != false {
                        opaque = current
                    }
                    if PastePolicy.input(role:kind, editable:read(current,"AXEditable") as? Bool,
                                         writable:write, composer:isComposer) {
                        fieldCandidate = current
                        supported = write
                        composer = isComposer
                        break scan
                    }
                    guard ["AXStaticText","AXGroup","AXParagraph","AXText","AXUnknown"].contains(kind) else { break }
                    node = element(current,"AXParent")
                }
            }
        }
        if fieldCandidate == nil, let opaque {
            fieldCandidate = opaque
            containerOnly = true
        }
        // The desktop app can return no AXFocusedUIElement at all. Never
        // fabricate a caret. This opt-in route can ONLY press its enabled Paste
        // command, with the original foreground window, PID and click count.
        if fieldCandidate == nil, chat, reason == "No focused control", allowContainer {
            guard let win = activeWindow ?? element(root,"AXMainWindow") else {
                reason = "Chat window missing"
                return nil
            }
            var owner: pid_t = 0
            let active = activeWindow != nil || (read(win,"AXMain") as? Bool) == true
            guard PastePolicy.hiddenChat(bundle:bundle,enabled:allowContainer,reason:reason,windowActive:active),
                  AXUIElementGetPid(win,&owner) == .success, owner == pid,
                  read(win,"AXRole") as? String == "AXWindow",
                  (read(win,"AXMinimized") as? Bool) != true,
                  (read(win,"AXProtectedContent") as? Bool) != true,
                  (read(win,"AXModal") as? Bool) != true,
                  (read(win,"AXSheets") as? NSArray)?.count ?? 0 == 0,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                reason = "Chat window blocked"
                return nil
            }
            reason = "Ready"
            return Destination(pid:pid, field:win, window:win, caret:nil, count:nil, writable:false,
                               preferPaste:true, role:"AXWindow", desktopChat:true, containerOnly:true, clickCount:clicks)
        }
        guard let field = fieldCandidate else { return nil }
        AXUIElementSetMessagingTimeout(field, 0.15)
        var owner: pid_t = 0
        reason = "Window unavailable"
        guard AXUIElementGetPid(field, &owner) == .success, owner == pid,
              let win = activeWindow ?? element(field,"AXWindow") else { return nil }
        let role = (read(field,"AXRole") as? String) ?? "unknown"
        let editable = read(field,"AXEditable") as? Bool
        reason = "Protected or read-only"
        guard (read(field,"AXEnabled") as? Bool) != false, editable != false,
              (read(field,"AXProtectedContent") as? Bool) != true else { return nil }
        if let parent = element(field,"AXWindow"), !CFEqual(win,parent) { return nil }
        if let title = read(field,"AXTitle") as? String,
           title.localizedCaseInsensitiveContains("terminal") { return nil }
        var sub: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(field,"AXSubrole" as CFString,&sub)
        guard status == .attributeUnsupported || status == .noValue || status == .success else { return nil }
        let subrole = (sub as? String ?? "").lowercased()
        guard !["secure","password","protected","terminal"].contains(where:{subrole.contains($0)}) else { return nil }
        reason = "Selection active"
        let ranges = read(field,"AXSelectedTextRanges") as? NSArray
        if let ranges, ranges.count > 1 { return nil }
        var range = CFRange(location: -1, length: -1)
        let length = read(field,"AXNumberOfCharacters") as? Int
        let single = read(field,"AXSelectedTextRange")
        let plural: CFTypeRef? = ranges?.firstObject as AnyObject?
        if let raw = single ?? plural, CFGetTypeID(raw) == AXValueGetTypeID(),
           AXValueGetValue(raw as! AXValue, .cfRange, &range) {
            guard range.length == 0, range.location >= 0 else { return nil }
        } else if length == 0 {
            // An empty field has exactly one possible insertion point.
            range = CFRange(location:0,length:0)
        } else {
            // Some editors omit the numeric caret. Reject any visible selection.
            let selected = read(field,"AXSelectedText") as? String
            if let selected, !selected.isEmpty { return nil }
            var valueWritable = DarwinBoolean(false)
            let canEdit = AXUIElementIsAttributeSettable(field,"AXValue" as CFString,&valueWritable) == .success && valueWritable.boolValue
            guard selected == "" || editable == true || canEdit || supported || composer || containerOnly else {
                reason = "Caret unavailable"
                return nil
            }
            range = CFRange(location:-1,length:0)
        }
        reason = "Ready"
        return Destination(pid:pid, field:field, window:win, caret:range.location < 0 ? nil : range.location,
                           count:length, writable:supported, preferPaste:PastePolicy.preferPaste(bundle),
                           role:role, desktopChat:chat, containerOnly:containerOnly, clickCount:clicks)
    }

    // Opt-in paste-everywhere fallback: when no field can be verified, stage
    // the clipboard and post Cmd-V to the frontmost app. Every gate is
    // app-level (no field exists to re-verify), and the outcome is always
    // reported as unverified .sent — never as a confirmed paste.
    static func blindPaste(_ text:String, originPID:pid_t) async -> Delivery {
        route = ""
        dispatchedAt = nil
        let changed = Delivery.bubble("Cursor changed")
        guard !text.isEmpty, !Task.isCancelled else { return changed }
        reason = "Post denied"
        let canPost = CGPreflightPostEventAccess()
        // Secure input always refuses. Without post-event permission the
        // fallback below presses the app's own Edit > Paste item instead.
        guard !IsSecureEventInputEnabled() else { return .bubble(reason) }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier == originPID,
              let bundle = app.bundleIdentifier?.lowercased() else { return .bubble("Focus changed") }
        reason = "Excluded app"
        guard PastePolicy.blindPasteAllowed(enabled:true, secureInput:IsSecureEventInputEnabled(),
                                            bundle:bundle,
                                            isSelf:bundle == Bundle.main.bundleIdentifier?.lowercased(),
                                            sameAppAsOrigin:true) else { return .bubble(reason) }
        let startClicks = clicks
        // Never generate Paste while the user's shortcut modifiers are held.
        let modifiers: CGEventFlags = [.maskCommand,.maskAlternate,.maskControl,.maskShift]
        for _ in 0..<12 {
            guard !Task.isCancelled else { return changed }
            if CGEventSource.flagsState(.hidSystemState).intersection(modifiers).isEmpty { break }
            try? await Task.sleep(nanoseconds:50_000_000)
        }
        guard CGEventSource.flagsState(.hidSystemState).intersection(modifiers).isEmpty else {
            return .bubble("Release shortcut")
        }
        guard let backup = ClipboardBackup() else { return .bubble("Clipboard unavailable") }
        guard backup.stage(text) else { return .bubble("Clipboard busy") }
        // Default mode keeps the transcript on the clipboard (instant paste,
        // no restore wait); the opt-in setting restores the previous content.
        let restoreClipboard = UserDefaults.standard.bool(forKey:"restoreClipboardAfterPaste")
        defer { if restoreClipboard { backup.restore() } }
        do { try await Task.sleep(nanoseconds:65_000_000) } catch { return changed }
        guard !Task.isCancelled,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == originPID,
              clicks == startClicks,
              backup.ready(text), !IsSecureEventInputEnabled(),
              CGEventSource.flagsState(.hidSystemState).intersection(modifiers).isEmpty
        else { return changed }
        if canPost {
            guard let down = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_ANSI_V),keyDown:true),
                  let up = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_ANSI_V),keyDown:false) else {
                return .bubble("Paste unavailable")
            }
            route = "⌘V unverified"
            markSent()
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.post(tap:.cghidEventTap)
            up.post(tap:.cghidEventTap)
            // With clipboard restore enabled, hold the staged text until the
            // receiving app has consumed the paste, or the deferred restore()
            // would hand it the previous clipboard content. In keep-transcript
            // mode nothing is restored, so no wait is needed.
            if restoreClipboard { try? await Task.sleep(nanoseconds:300_000_000) }
            return .sent
        }
        // No keyboard-events permission: press the app's own Edit > Paste
        // menu item through Accessibility, which synthesizes no key events.
        guard let command = Self.pasteItem(for: originPID) else { return .bubble("Post denied") }
        route = "Edit → Paste unverified"
        AXUIElementSetMessagingTimeout(command,0.35)
        markSent()
        let result = AXUIElementPerformAction(command,"AXPress" as CFString)
        if result != .success { route += " (AX \(result.rawValue))" }
        if restoreClipboard { try? await Task.sleep(nanoseconds:450_000_000) }
        return .sent
    }

    private func sameField(_ other: Destination) -> Bool {
        other.pid == pid && other.containerOnly == containerOnly && CFEqual(field,other.field) && CFEqual(window,other.window)
            && NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
    }
    private func unchanged() -> Bool {
        guard let target = Self.focused() else { return false }
        // If the editor becomes visible after accessibility starts up, it
        // still has to pass all normal selection and secure-field checks.
        if windowOnly && !target.containerOnly {
            return target.desktopChat && pid == target.pid && target.clickCount == clickCount &&
                CFEqual(window,target.window) && NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        }
        return sameField(target) && target.clickCount == clickCount &&
            (caret == nil || target.caret == caret) &&
            (count == nil || target.count == count)
    }
    // Use the application's own Edit > Paste action when exposed, including Greek menus.
    private func pasteItem() -> AXUIElement? { Self.pasteItem(for: pid) }
    static func pasteItem(for pid:pid_t) -> AXUIElement? {
        func children(_ e:AXUIElement) -> [AXUIElement] {
            Self.read(e,"AXChildren") as? [AXUIElement] ?? []
        }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root,0.15)
        guard let bar = Self.element(root,"AXMenuBar") else { return nil }
        for item in children(bar).prefix(14) {
            guard let title = Self.read(item,"AXTitle") as? String,
                  ["Edit","Επεξεργασία"].contains(title), let menu = children(item).first else { continue }
            for command in children(menu).prefix(48) {
                let name = Self.read(command,"AXTitle") as? String ?? ""
                let key = Self.read(command,"AXMenuItemCmdChar") as? String
                let modifiers = Self.read(command,"AXMenuItemCmdModifiers") as? Int
                let plainPaste = key?.lowercased() == "v" && modifiers == 0
                guard (["Paste","Επικόλληση"].contains(name) || plainPaste),
                      (Self.read(command,"AXEnabled") as? Bool) == true, children(command).isEmpty else { continue }
                return command
            }
        }
        return nil
    }

    // Confirm without inspecting the document or resending an ambiguous request.
    private func observe(native:Bool) async -> Delivery {
        if containerOnly {
            // No measurable field. Keep the staged clipboard alive while
            // the receiving app processes its menu action.
            try? await Task.sleep(nanoseconds:450_000_000)
            return .sent
        }
        let intervals: [UInt64] = preferPaste ? [45,90,180,285,300] : [35,80,150,255]
        for ms in intervals {
            do { try await Task.sleep(nanoseconds:ms*1_000_000) } catch { break }
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  Self.clicks == clickCount else { break }
            // The original field can report movement directly. Re-scanning the
            // entire focus chain on every poll is costly on Electron.
            guard caret != nil || count != nil else { continue }
            let length = Self.read(field,"AXNumberOfCharacters") as? Int
            var range = CFRange(location:-1,length:0)
            if let raw = Self.read(field,"AXSelectedTextRange"), CFGetTypeID(raw) == AXValueGetTypeID() {
                _ = AXValueGetValue(raw as! AXValue,.cfRange,&range)
            }
            if PastePolicy.advanced(from:caret,to:range.location) || PastePolicy.advanced(from:count,to:length) {
                return PastePolicy.dispatched(native:native,observed:true)
            }
        }
        return PastePolicy.dispatched(native:native,observed:false)
    }

    // nil means the app explicitly rejected the operation before inserting.
    private func insert(_ text:String) async -> Delivery? {
        guard writable else { return nil }
        guard !Task.isCancelled, unchanged() else { return .bubble("Cursor changed") }
        Self.route = "Native"
        Self.markSent()
        let result = AXUIElementSetAttributeValue(field,"AXSelectedText" as CFString,text as CFString)
        switch result {
        case .attributeUnsupported, .notImplemented, .illegalArgument, .invalidUIElement:
            return nil
        default:
            if result != .success { Self.route += " (AX \(result.rawValue))" }
            return await observe(native:true)
        }
    }

    func deliver(_ text:String) async -> Delivery {
        Self.route = ""
        Self.dispatchedAt = nil
        let changed = Delivery.bubble("Cursor changed")
        guard AXIsProcessTrusted() else { return .bubble("Accessibility denied") }
        guard !text.isEmpty, !Task.isCancelled else { return changed }
        if !unchanged() {
            try? await Task.sleep(nanoseconds:65_000_000)
            guard !Task.isCancelled, unchanged() else { return changed }
        }
        let canPost = CGPreflightPostEventAccess()
        let chatRoute = UserDefaults.standard.string(forKey:"chatRoute") ?? "menu"
        let nativeFirst = !containerOnly && writable && ((!preferPaste && (UserDefaults.standard.bool(forKey:"nativeFirst") || !canPost))
            || (desktopChat && chatRoute == "native"))
        if nativeFirst, let result = await insert(text) { return result }
        // A release of Space can precede release of Control/Option. Never
        // generate Paste while the user's modifiers are still held.
        let modifiers: CGEventFlags = [.maskCommand,.maskAlternate,.maskControl,.maskShift]
        for _ in 0..<12 {
            guard !Task.isCancelled else { return changed }
            if CGEventSource.flagsState(.hidSystemState).intersection(modifiers).isEmpty { break }
            try? await Task.sleep(nanoseconds:50_000_000)
        }
        guard CGEventSource.flagsState(.hidSystemState).intersection(modifiers).isEmpty else {
            return .bubble("Release shortcut")
        }

        guard let backup = ClipboardBackup() else {
            if !containerOnly, !nativeFirst, let result = await insert(text) { return result }
            return .bubble("Clipboard unavailable")
        }
        guard !Task.isCancelled, unchanged() else { return changed }
        guard backup.stage(text) else { return .bubble("Clipboard busy") }
        let restoreClipboard = UserDefaults.standard.bool(forKey:"restoreClipboardAfterPaste")
        defer { if restoreClipboard { backup.restore() } }
        // Some Edit menus are disabled until plain text is on the clipboard.
        // Allow browser renderers to see the new clipboard before posting Cmd-V.
        do { try await Task.sleep(nanoseconds:preferPaste ? 65_000_000 : 25_000_000) }
        catch { return changed }
        let preferMenu = desktopChat && chatRoute != "keys"
        let command = (!canPost || preferMenu || containerOnly) ? pasteItem() : nil
        if containerOnly && command == nil { return .bubble("No enabled Paste") }
        guard !Task.isCancelled, unchanged(), backup.ready(text), !IsSecureEventInputEnabled(),
              CGEventSource.flagsState(.hidSystemState).intersection(modifiers).isEmpty else { return changed }

        if let command {
            Self.route = containerOnly ? "Chat menu" : "Edit → Paste"
            AXUIElementSetMessagingTimeout(command,0.35)
            Self.markSent()
            let result = AXUIElementPerformAction(command,"AXPress" as CFString)
            switch result {
            case .actionUnsupported, .notImplemented, .illegalArgument, .invalidUIElement:
                // Fall through only on a definitive rejection. Never double-send.
                guard !Task.isCancelled, unchanged(), backup.ready(text), !IsSecureEventInputEnabled(),
                      CGEventSource.flagsState(.hidSystemState).intersection(modifiers).isEmpty else { return changed }
            default:
                if result != .success { Self.route += " (AX \(result.rawValue))" }
                return await observe(native:false)
            }
        }
        if !containerOnly, canPost, let down = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_ANSI_V),keyDown:true),
           let up = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_ANSI_V),keyDown:false) {
            Self.route = "⌘V"
            down.flags = .maskCommand
            up.flags = .maskCommand
            Self.markSent()
            down.post(tap:.cghidEventTap)
            up.post(tap:.cghidEventTap)
            return await observe(native:false)
        }
        if restoreClipboard { backup.restore() }
        if !containerOnly, !nativeFirst, let result = await insert(text) { return result }
        return .bubble(canPost ? "Paste unavailable" : "No Paste · Post denied")
    }
}

// One short-lived in-memory snapshot. Avoid replacing confidential, promised or large items.
@MainActor
private final class ClipboardBackup {
    private let board = NSPasteboard.general
    private var items = [NSPasteboardItem]()
    private var original = 0
    private var staged: Int?
    var ownsClipboard: Bool { staged == board.changeCount }
    init?() {
        original = board.changeCount
        let contents = board.pasteboardItems ?? []
        guard contents.count <= 16, !contents.isEmpty || (board.types ?? []).isEmpty else { return nil }
        var bytes = 0
        for item in contents {
            let copy = NSPasteboardItem()
            guard !item.types.isEmpty else { return nil }
            for type in item.types {
                let key = type.rawValue.lowercased()
                guard !["concealed","transient","password","promised","autogenerated"].contains(where:{key.contains($0)}),
                      let data = item.data(forType:type) else { return nil }
                bytes += data.count
                guard bytes <= 16*1024*1024, copy.setData(data,forType:type) else { return nil }
            }
            items.append(copy)
        }
    }
    func ready(_ text:String) -> Bool {
        guard ownsClipboard else { return false }
        let currentText = board.string(forType:.string)
        return ClipboardGuard.ready(text,readBack:currentText,staged:staged,current:board.changeCount)
    }
    func stage(_ text:String) -> Bool {
        guard board.changeCount == original else { return false }
        staged = board.clearContents()
        guard board.setString(text,forType:.string) else { restore(); return false }
        // A successful set may change the pasteboard generation. Claim only
        // a generation that still contains the exact finalized transcript.
        let written = board.changeCount
        guard ClipboardGuard.ready(text,readBack:board.string(forType:.string),staged:written,current:board.changeCount) else {
            return false
        }
        staged = written
        return true
    }
    func restore() {
        guard ownsClipboard else { return }
        staged = nil
        board.clearContents()
        if !items.isEmpty { board.writeObjects(items) }
    }
}
