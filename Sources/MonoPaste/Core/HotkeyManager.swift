import Carbon.HIToolbox
import Foundation

/// Registers and handles system-wide Carbon shortcuts (`Option + V`, `Option + Shift + V`,
/// and temporary `Control + V` while Paste Stack mode is active) without Input Monitoring permission.
public final class HotkeyManager {
    public static let shared = HotkeyManager()

    public var onHotKeyPressed: (() -> Void)?
    public var onStackTogglePressed: (() -> Void)?
    public var onStackPastePressed: (() -> Void)?

    private var mainHotKeyRef: EventHotKeyRef?
    private var stackToggleHotKeyRef: EventHotKeyRef?
    private var stackPasteHotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    private let hotKeySignature: OSType = 0x4D4E5054 // 'MNPT'
    private let mainHotKeyID: UInt32 = 1
    private let stackToggleHotKeyID: UInt32 = 2
    private let stackPasteHotKeyID: UInt32 = 3

    public init() {}

    deinit {
        unregister()
    }

    @discardableResult
    public func registerOptionV() -> Bool {
        unregister()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.carbonEventCallback,
            1,
            &eventType,
            selfPointer,
            &eventHandlerRef
        )

        guard installStatus == noErr else {
            NSLog("MonoPaste failed to install Carbon event handler: %d", installStatus)
            return false
        }

        let mainStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_V),
            UInt32(optionKey),
            EventHotKeyID(signature: hotKeySignature, id: mainHotKeyID),
            GetApplicationEventTarget(),
            0,
            &mainHotKeyRef
        )

        if mainStatus != noErr {
            NSLog("MonoPaste failed to register Option+V hotkey: %d", mainStatus)
            unregister()
            return false
        }

        // Option + Shift + V -> Toggle Paste Stack Mode
        let stackToggleStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_V),
            UInt32(optionKey | shiftKey),
            EventHotKeyID(signature: hotKeySignature, id: stackToggleHotKeyID),
            GetApplicationEventTarget(),
            0,
            &stackToggleHotKeyRef
        )
        if stackToggleStatus != noErr {
            NSLog("MonoPaste failed to register Option+Shift+V hotkey: %d", stackToggleStatus)
        }

        return true
    }

    /// Registers `Control + V` dynamically only while Paste Stack mode is active.
    public func setStackPasteControlVEnabled(_ enabled: Bool) {
        if enabled {
            guard stackPasteHotKeyRef == nil, eventHandlerRef != nil else { return }
            let status = RegisterEventHotKey(
                UInt32(kVK_ANSI_V),
                UInt32(controlKey),
                EventHotKeyID(signature: hotKeySignature, id: stackPasteHotKeyID),
                GetApplicationEventTarget(),
                0,
                &stackPasteHotKeyRef
            )
            if status != noErr {
                NSLog("MonoPaste failed to register Control+V stack hotkey: %d", status)
            }
        } else if let ref = stackPasteHotKeyRef {
            UnregisterEventHotKey(ref)
            stackPasteHotKeyRef = nil
        }
    }

    public func unregister() {
        if let mainHotKeyRef {
            UnregisterEventHotKey(mainHotKeyRef)
            self.mainHotKeyRef = nil
        }
        if let stackToggleHotKeyRef {
            UnregisterEventHotKey(stackToggleHotKeyRef)
            self.stackToggleHotKeyRef = nil
        }
        if let stackPasteHotKeyRef {
            UnregisterEventHotKey(stackPasteHotKeyRef)
            self.stackPasteHotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    private func handleCarbonEvent(_ event: EventRef?) -> OSStatus {
        guard let event else { return OSStatus(eventNotHandledErr) }
        var receivedID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &receivedID
        )

        guard status == noErr, receivedID.signature == hotKeySignature else {
            return OSStatus(eventNotHandledErr)
        }

        switch receivedID.id {
        case mainHotKeyID:
            DispatchQueue.main.async { [weak self] in
                self?.onHotKeyPressed?()
            }
            return noErr
        case stackToggleHotKeyID:
            DispatchQueue.main.async { [weak self] in
                self?.onStackTogglePressed?()
            }
            return noErr
        case stackPasteHotKeyID:
            DispatchQueue.main.async { [weak self] in
                self?.onStackPastePressed?()
            }
            return noErr
        default:
            return OSStatus(eventNotHandledErr)
        }
    }

    private static let carbonEventCallback: EventHandlerUPP = { _, event, userData in
        guard let userData else { return OSStatus(eventNotHandledErr) }
        let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
        return manager.handleCarbonEvent(event)
    }
}
