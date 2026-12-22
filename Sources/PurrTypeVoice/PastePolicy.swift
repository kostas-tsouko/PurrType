import Foundation

enum Delivery: Equatable {
    case typed, pasted, sent
    case bubble(String)
}

// Keep decisions independent of AppKit so they can be exercised without sending keys.
enum PastePolicy {
    static func isChat(_ bundle:String) -> Bool {
        bundle == "com.openai.chat" || bundle == "com.openai.codex" || bundle.contains("chatgpt")
    }

    static func desktopChat(_ bundle:String) -> Bool {
        ["com.openai.chat","com.openai.codex","com.openai.chatgpt"].contains(bundle.lowercased())
    }

    static func chatContainer(bundle:String, enabled:Bool, role:String) -> Bool {
        enabled && desktopChat(bundle) && ["AXGroup","AXWebArea"].contains(role)
    }

    static func hiddenChat(bundle:String, enabled:Bool, reason:String, windowActive:Bool) -> Bool {
        enabled && desktopChat(bundle) && windowActive && reason == "No focused control"
    }

    static func preferPaste(_ bundle:String) -> Bool {
        isChat(bundle) || ["chrome","firefox","safari","edge","brave","slack","discord","vscode",
            "cursor","notion","obsidian","teams","arc.browser","electron","chromium","windsurf","codium"]
            .contains { bundle.contains($0) }
    }

    static func input(role:String, editable:Bool?, writable:Bool, composer:Bool) -> Bool {
        if ["AXTextArea","AXTextField","AXComboBox","AXSearchField"].contains(role) { return true }
        return ["AXGroup","AXWebArea"].contains(role) && (editable == true || writable || composer)
    }

    static func advanced(from old:Int?, to new:Int?) -> Bool {
        guard let old, let new else { return false }
        return new > old
    }

    // After dispatch a timeout says nothing about whether text was inserted.
    // These are the only outcomes permitted once the app may have received it.
    static func dispatched(native:Bool, observed:Bool) -> Delivery {
        guard observed else { return .sent }
        return native ? .typed : .pasted
    }
}
