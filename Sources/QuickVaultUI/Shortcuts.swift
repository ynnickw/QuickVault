import AppKit
import Carbon.HIToolbox
import SwiftUI

public enum GlobalAction: UInt32, CaseIterable {
    case toggle = 1, lock
    var title: String { self == .toggle ? "Show or hide QuickVault" : "Lock QuickVault" }
    var standard: KeyCombination? {
        self == .toggle ? KeyCombination(key: UInt32(kVK_Space), modifiers: UInt32(controlKey | shiftKey), label: "Space") : nil
    }
}

struct KeyCombination: Codable, Equatable {
    let key: UInt32
    let modifiers: UInt32
    let label: String

    var display: String {
        var text = ""
        for (flag, symbol) in [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")] {
            if modifiers & UInt32(flag) != 0 { text += symbol }
        }
        return text + label
    }

    var valid: Bool {
        let allowed = UInt32(controlKey | optionKey | shiftKey | cmdKey)
        return key < 128 && modifiers & ~allowed == 0 && modifiers.nonzeroBitCount >= 2
            && (label == "Space" || (label.count == 1 && (label.first!.isLetter || label.first!.isNumber)))
            && !["⇧⌘Q", "⌃⌘Q", "⇧⌘V", "⇧⌘Z"].contains(display)
    }

    static func read(_ event: NSEvent) -> Self? {
        var flags: UInt32 = 0
        for (modifier, carbon) in [(NSEvent.ModifierFlags.command, cmdKey), (.option, optionKey),
                                   (.control, controlKey), (.shift, shiftKey)] where event.modifierFlags.contains(modifier) {
            flags |= UInt32(carbon)
        }
        let label = event.keyCode == kVK_Space ? "Space" : (event.characters(byApplyingModifiers: []) ?? "").uppercased()
        let combination = Self(key: UInt32(event.keyCode), modifiers: flags, label: label)
        return combination.valid ? combination : nil
    }
}

/// Registers only the two chosen combinations. No event tap, global keyboard
/// monitor or Accessibility access is needed.
@MainActor public final class VaultShortcuts: ObservableObject {
    private static let signature: OSType = 0x51564C54
    private var handler: EventHandlerRef?
    private var registrations: [GlobalAction: EventHotKeyRef] = [:]
    private let defaults: UserDefaults?
    @Published private(set) var bindings: [GlobalAction: KeyCombination] = [:]
    @Published private(set) var errors: [GlobalAction: String] = [:]
    @Published var recording: GlobalAction?
    public var onAction: ((GlobalAction) -> Void)?
    public var onBindingsChanged: (() -> Void)?

    public init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        for action in GlobalAction.allCases {
            if let data = defaults?.data(forKey: key(action)) {
                if let binding = try? JSONDecoder().decode(KeyCombination.self, from: data), binding.valid {
                    bindings[action] = binding
                }
            } else { bindings[action] = action.standard }
        }
    }

    private func key(_ action: GlobalAction) -> String { "globalShortcut.\(action.rawValue)" }

    public func start() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var hotKey = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            guard result == noErr, hotKey.signature == VaultShortcuts.signature,
                  let action = GlobalAction(rawValue: hotKey.id) else { return OSStatus(eventNotHandledErr) }
            let center = Unmanaged<VaultShortcuts>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated {
                if let recording = center.recording {
                    center.errors[recording] = "That shortcut is already assigned."
                } else if center.registrations[action] != nil { center.onAction?(action) }
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else {
            errors[.toggle] = "Couldn’t start global shortcuts. Reopen QuickVault."
            return
        }
        for action in GlobalAction.allCases {
            if let binding = bindings[action] { assign(binding, to: action, persist: false) }
        }
    }

    @discardableResult
    func assign(_ candidate: KeyCombination?, to action: GlobalAction, persist: Bool = true) -> Bool {
        if let candidate {
            guard candidate.valid else {
                errors[action] = "Use two modifiers with a letter, number or Space."
                return false
            }
            guard !bindings.contains(where: { other, current in
                other != action && candidate.key == current.key && candidate.modifiers == current.modifiers
            }) else {
                errors[action] = "Already assigned to another QuickVault action."
                return false
            }
            if handler != nil && (bindings[action] != candidate || registrations[action] == nil) {
                var ref: EventHotKeyRef?
                let id = EventHotKeyID(signature: Self.signature, id: action.rawValue)
                // The nonexclusive default can silently deliver the same shortcut to other apps.
                let status = RegisterEventHotKey(candidate.key, candidate.modifiers, id,
                    GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &ref)
                guard status == noErr, let ref else {
                    errors[action] = "\(candidate.display) is unavailable. Try another shortcut."
                    return false
                }
                if let old = registrations[action] { UnregisterEventHotKey(old) }
                registrations[action] = ref
            }
        } else if let old = registrations.removeValue(forKey: action) {
            UnregisterEventHotKey(old)
        }
        errors[action] = nil
        bindings[action] = candidate
        if persist {
            let value = candidate.flatMap { try? JSONEncoder().encode($0) } ?? Data()
            defaults?.set(value, forKey: key(action))
            onBindingsChanged?()
        }
        return true
    }

    public var toggleLabel: String? { registrations[.toggle] == nil ? nil : bindings[.toggle]?.display }
    public func stop() {
        for ref in registrations.values { UnregisterEventHotKey(ref) }
        registrations.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    deinit {
        for ref in registrations.values { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }

    func handle(_ event: NSEvent, action: GlobalAction) {
        if event.keyCode == kVK_Escape { cancelRecording(); return }
        if event.keyCode == kVK_Delete { assign(nil, to: action); recording = nil; return }
        guard let combo = KeyCombination.read(event) else {
            errors[action] = "Use two modifiers with a letter, number or Space."
            return
        }
        if assign(combo, to: action) { recording = nil }
    }

    func cancelRecording() {
        if let action = recording, bindings[action] == nil || registrations[action] != nil {
            errors[action] = nil
        }
        recording = nil
    }
}

/// Capture only while this control is the settings window's first responder.
private struct ShortcutCapture: NSViewRepresentable {
    let receive: (NSEvent) -> Void
    let cancel: () -> Void
    final class Capture: NSView {
        var receive: ((NSEvent) -> Void)?
        var cancel: (() -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }
        override func keyDown(with event: NSEvent) {
            if !event.isARepeat { receive?(event) }
        }
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard window?.firstResponder === self else { return false }
            keyDown(with: event)
            return true
        }
        override func resignFirstResponder() -> Bool {
            let callback = cancel
            DispatchQueue.main.async { callback?() }
            return true
        }
    }
    func makeNSView(context: Context) -> Capture {
        let view = Capture()
        view.receive = receive
        view.cancel = cancel
        return view
    }
    func updateNSView(_ view: Capture, context: Context) {}
}

struct ShortcutRecorder: View {
    @ObservedObject var shortcuts: VaultShortcuts
    let action: GlobalAction
    private var recording: Bool { shortcuts.recording == action }
    var body: some View {
        HStack(spacing: 6) {
            Button {
                let wasRecording = recording
                shortcuts.cancelRecording()
                if !wasRecording { shortcuts.recording = action }
            } label: {
                Text(recording ? "Press keys…" : shortcuts.bindings[action]?.display ?? "Record shortcut")
                    .font(.system(size: 12, weight: .medium))
                    .frame(minWidth: 104, minHeight: 21)
            }
            .accessibilityLabel("Record shortcut for \(action.title)")
            .background {
                if recording {
                    ShortcutCapture(receive: { shortcuts.handle($0, action: action) },
                                    cancel: { if recording { shortcuts.cancelRecording() } })
                }
            }
            Button {
                shortcuts.cancelRecording()
                shortcuts.assign(nil, to: action)
            } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                .buttonStyle(.plain).help("Remove shortcut")
                .accessibilityLabel("Remove shortcut for \(action.title)")
                .disabled(shortcuts.bindings[action] == nil)
        }
    }
}
