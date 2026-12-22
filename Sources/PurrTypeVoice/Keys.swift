import AppKit
import Carbon.HIToolbox

// Only register specific shortcuts. No keyboard monitor or event tap.
@MainActor
final class Keys {
    private var handler: EventHandlerRef?
    private var talk: EventHotKeyRef?
    private var cancel: EventHotKeyRef?
    private let signature: OSType = 0x50555252
    var action: ((UInt32, Bool) -> Void)?
    var available: Bool { talk != nil }

    init() {
        var specs = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        let callback: EventHandlerUPP = { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID(signature: 0, id: 0)
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, numericCast(MemoryLayout<EventHotKeyID>.size), nil, &key)
            guard status == noErr, key.signature == 0x50555252 else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<Keys>.fromOpaque(context).takeUnretainedValue()
            let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let id = key.id
            MainActor.assumeIsolated { owner.action?(id, down) }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, 2, &specs,
                            Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
    func configure(_ alternate: Bool) {
        if let talk { UnregisterEventHotKey(talk) }
        talk = nil
        guard handler != nil else { return }
        let code = alternate ? kVK_ANSI_D : kVK_Space
        let mods = alternate ? controlKey | shiftKey : controlKey | optionKey
        if RegisterEventHotKey(UInt32(code), UInt32(mods), EventHotKeyID(signature: signature, id: 1),
                               GetApplicationEventTarget(), 0, &talk) != noErr { talk = nil }
    }
    func escape(_ enabled: Bool) {
        if let cancel { UnregisterEventHotKey(cancel) }
        cancel = nil
        if enabled {
            RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: signature, id: 2),
                                GetApplicationEventTarget(), 0, &cancel)
        }
    }
    func stop() {
        escape(false)
        if let talk { UnregisterEventHotKey(talk) }
        if let handler { RemoveEventHandler(handler) }
    }
}
