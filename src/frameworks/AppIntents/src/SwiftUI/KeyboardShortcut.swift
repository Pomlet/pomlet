// SwiftUI compatibility runtime: keyboard shortcuts and classic alerts.
import AppKit

@frozen public struct EventModifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let capsLock = EventModifiers(rawValue: 1 << 0)
    public static let shift = EventModifiers(rawValue: 1 << 1)
    public static let control = EventModifiers(rawValue: 1 << 2)
    public static let option = EventModifiers(rawValue: 1 << 3)
    public static let command = EventModifiers(rawValue: 1 << 4)
    public static let numericPad = EventModifiers(rawValue: 1 << 5)
    public static let function = EventModifiers(rawValue: 1 << 6)
    public static let all = EventModifiers(rawValue: (1 << 7) - 1)
}

// Special keys use the AppKit function-key characters, as key equivalents do.
public struct KeyEquivalent: Hashable, Sendable, ExpressibleByExtendedGraphemeClusterLiteral {
    public var character: Character

    public init(_ character: Character) { self.character = character }
    public init(extendedGraphemeClusterLiteral character: Character) { self.character = character }

    public static let upArrow = KeyEquivalent("\u{F700}")
    public static let downArrow = KeyEquivalent("\u{F701}")
    public static let leftArrow = KeyEquivalent("\u{F702}")
    public static let rightArrow = KeyEquivalent("\u{F703}")
    public static let escape = KeyEquivalent("\u{1B}")
    public static let delete = KeyEquivalent("\u{7F}")
    public static let deleteForward = KeyEquivalent("\u{F728}")
    public static let home = KeyEquivalent("\u{F729}")
    public static let end = KeyEquivalent("\u{F72B}")
    public static let pageUp = KeyEquivalent("\u{F72C}")
    public static let pageDown = KeyEquivalent("\u{F72D}")
    public static let clear = KeyEquivalent("\u{F739}")
    public static let tab = KeyEquivalent("\t")
    public static let space = KeyEquivalent(" ")
    public static let `return` = KeyEquivalent("\r")
}

public struct KeyboardShortcut: Sendable {
    public struct Localization: Sendable {
        private let value: UInt8
        public static let automatic = Localization(value: 0)
        public static let withoutMirroring = Localization(value: 1)
        public static let custom = Localization(value: 2)
    }

    public static let defaultAction = KeyboardShortcut(.return, modifiers: [])
    public static let cancelAction = KeyboardShortcut(.escape, modifiers: [])

    public var key: KeyEquivalent
    public var modifiers: EventModifiers
    public var localization: Localization

    public init(_ key: KeyEquivalent, modifiers: EventModifiers = .command) {
        self.init(key, modifiers: modifiers, localization: .automatic)
    }

    public init(_ key: KeyEquivalent, modifiers: EventModifiers = .command, localization: Localization) {
        self.key = key
        self.modifiers = modifiers
        self.localization = localization
    }

    internal var modifierFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers.contains(.capsLock) { flags.insert(.capsLock) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        if modifiers.contains(.control) { flags.insert(.control) }
        if modifiers.contains(.option) { flags.insert(.option) }
        if modifiers.contains(.command) { flags.insert(.command) }
        if modifiers.contains(.numericPad) { flags.insert(.numericPad) }
        if modifiers.contains(.function) { flags.insert(.function) }
        return flags
    }
}

private struct NativeKeyboardShortcutKey: EnvironmentKey {
    static let defaultValue: KeyboardShortcut? = nil
}

extension EnvironmentValues {
    // The shortcut buttons inside the modified content take as their key equivalent.
    internal var nativeKeyboardShortcut: KeyboardShortcut? {
        get { self[NativeKeyboardShortcutKey.self] }
        set { self[NativeKeyboardShortcutKey.self] = newValue }
    }
}

public extension View {
    func keyboardShortcut(_ shortcut: KeyboardShortcut) -> some View {
        environment(\.nativeKeyboardShortcut, shortcut)
    }

    func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command) -> some View {
        keyboardShortcut(KeyboardShortcut(key, modifiers: modifiers))
    }

    @_disfavoredOverload func keyboardShortcut(_ shortcut: KeyboardShortcut?) -> some View {
        environment(\.nativeKeyboardShortcut, shortcut)
    }
}

public struct Alert: Sendable {
    public struct Button: @unchecked Sendable {
        fileprivate enum Kind { case normal, cancel, destructive }

        fileprivate let label: Text?
        fileprivate let kind: Kind
        fileprivate let action: (() -> Void)?

        public static func `default`(_ label: Text, action: (() -> Void)? = {}) -> Button {
            Button(label: label, kind: .normal, action: action)
        }

        public static func cancel(_ label: Text, action: (() -> Void)? = {}) -> Button {
            Button(label: label, kind: .cancel, action: action)
        }

        public static func cancel(_ action: (() -> Void)? = {}) -> Button {
            Button(label: nil, kind: .cancel, action: action)
        }

        public static func destructive(_ label: Text, action: (() -> Void)? = {}) -> Button {
            Button(label: label, kind: .destructive, action: action)
        }

        fileprivate var title: String {
            label?.content ?? (kind == .cancel ? "Cancel" : "OK")
        }
    }

    fileprivate let title: Text
    fileprivate let message: Text?
    fileprivate let buttons: [Button]

    public init(title: Text, message: Text? = nil, dismissButton: Button? = nil) {
        self.title = title
        self.message = message
        buttons = [dismissButton ?? .default(Text(verbatim: "OK"))]
    }

    public init(title: Text, message: Text? = nil, primaryButton: Button, secondaryButton: Button) {
        self.title = title
        self.message = message
        buttons = [primaryButton, secondaryButton]
    }

    public static func sideBySideButtons(title: Text, message: Text? = nil, primaryButton: Button, secondaryButton: Button) -> Alert {
        Alert(title: title, message: message, primaryButton: primaryButton, secondaryButton: secondaryButton)
    }

    @MainActor fileprivate func run(in window: NSWindow?, dismissed: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = title.content
        alert.informativeText = message?.content ?? ""
        for button in buttons {
            let control = alert.addButton(withTitle: button.title)
            if button.kind == .cancel { control.keyEquivalent = "\u{1B}" }
        }
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            dismissed()
            let index = response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            if buttons.indices.contains(index) { buttons[index].action?() }
        }
        if let window { alert.beginSheetModal(for: window, completionHandler: finish) }
        else { finish(alert.runModal()) }
    }
}

public extension View {
    // Apps build the alert from state that is only valid while it is presented.
    func alert(isPresented: Binding<Bool>, content: () -> Alert) -> some View {
        NativeClassicAlertContent(content: self, isPresented: isPresented, alert: isPresented.wrappedValue ? content() : nil)
    }

    func alert<Item: Identifiable>(item: Binding<Item?>, content: (Item) -> Alert) -> some View {
        let isPresented = Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        return NativeClassicAlertContent(content: self, isPresented: isPresented, alert: item.wrappedValue.map(content))
    }
}

@MainActor private final class NativeAlertPresentation {
    var isPresenting = false
}

private struct NativeClassicAlertContent<Content: View>: NativeTransparentContent {
    let content: Content
    let isPresented: Binding<Bool>
    let alert: Alert?

    func makeCoordinator() -> NativeAlertPresentation { NativeAlertPresentation() }

    func makeNSViewController(context: Context) -> NativeSingleContentController {
        NativeSingleContentController(nibName: nil, bundle: nil)
    }

    // The alert runs after the update, outside layout, and clears the binding when dismissed.
    func updateNSViewController(_ controller: NativeSingleContentController, context: Context) {
        controller.update(content)
        let presentation = context.coordinator
        guard isPresented.wrappedValue, let alert, !presentation.isPresenting else { return }
        presentation.isPresenting = true
        let isPresented = isPresented
        DispatchQueue.main.async { [weak controller] in
            alert.run(in: controller?.view.window) {
                presentation.isPresenting = false
                isPresented.wrappedValue = false
            }
        }
    }

    static func dismantleNSViewController(_ controller: NativeSingleContentController, coordinator: NativeAlertPresentation) {
        controller.dismantle()
    }
}

public struct KeyPress: Sendable {
    public enum Result: Sendable {
        case handled
        case ignored
    }

    public struct Phases: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static var down: Phases { Phases(rawValue: 1) }
        public static var `repeat`: Phases { Phases(rawValue: 2) }
        public static var up: Phases { Phases(rawValue: 4) }
        public static var all: Phases { [.down, .repeat, .up] }
    }

    public var phase: Phases
    public var key: KeyEquivalent
    public var characters: String
    public var modifiers: EventModifiers
}

public extension View {
    nonisolated func focusable(_ isFocusable: Bool = true) -> some View { self }

    // Pomlet does not yet route key events to these handlers; the view shows unchanged.
    nonisolated func onKeyPress(_ key: KeyEquivalent, action: @escaping () -> KeyPress.Result) -> some View { self }

    nonisolated func onKeyPress(phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        self
    }
}
