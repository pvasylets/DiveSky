import AppKit
import ApplicationServices
import ClearstepCore

struct DesktopApp: Identifiable, Hashable, Sendable {
    let id: pid_t
    let name: String
    let bundle: String

    init?(_ app: NSRunningApplication) {
        guard let name = app.localizedName, let bundle = app.bundleIdentifier else { return nil }
        id = app.processIdentifier
        self.name = name
        self.bundle = bundle
    }
}

struct DesktopSnapshot: Sendable {
    let controls: [Control]
    let title: String?
    let elapsed: Double
}

enum DesktopError: LocalizedError {
    case permission, closed, noTarget, foreground, intervened, window, focus, stale, unsupported(String), missing(String), ambiguous([Control]), system(Int32)

    var errorDescription: String? {
        switch self {
        case .permission: "Allow Clearstep in Accessibility, then try the command again."
        case .closed: "The target app closed. Choose a running app."
        case .noTarget: "Choose an app to control or run Open with an app name."
        case .foreground: "Focus moved to another app. Run the command again when ready."
        case .intervened: "Command paused when you used the keyboard or mouse."
        case .window: "No active window is available in this app."
        case .focus: "Focus a regular text field in the target app before typing."
        case .stale: "The window or selected control changed. Inspect it again before continuing."
        case .unsupported(let message): message
        case .missing(let label): "No matching control for “\(label)”. Try Show controls."
        case .ambiguous(let matches):
            "More than one control matched: " + matches.map { "#\($0.id) \($0.name)" }.joined(separator: ", ")
        case .system(let code): "macOS did not complete the Accessibility action (\(code))."
        }
    }
}

actor Desktop {
    private struct Entry {
        let control: Control
        let element: AXUIElement
        let action: String?
    }

    private struct Observation {
        let pid: pid_t
        let window: AXUIElement?
        let focused: AXUIElement?
        let entries: [Entry]
    }

    private var observation: Observation?
    private let system = AXUIElementCreateSystemWide()
    private let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
    private let controlRoles: Set<String> = [
        "AXButton", "AXPopUpButton", "AXMenuButton", "AXMenuItem", "AXMenuBarItem",
        "AXCheckBox", "AXRadioButton", "AXLink", "AXTab", "AXDisclosureTriangle",
        "AXTextField", "AXTextArea", "AXComboBox", "AXSearchField", "AXIncrementor",
    ]

    func windowTitle(_ target: DesktopApp) throws -> String? {
        try checkPermission(target)
        let app = AXUIElementCreateApplication(target.id)
        guard let window = readElement(app, kAXFocusedWindowAttribute)
            ?? readElement(app, kAXMainWindowAttribute) else { throw DesktopError.window }
        return read(window, kAXTitleAttribute)
    }

    func inspect(_ target: DesktopApp) throws -> DesktopSnapshot {
        try Task.checkCancellation()
        try checkPermission(target)
        let clock = ContinuousClock()
        let start = clock.now
        let app = AXUIElementCreateApplication(target.id)
        let window = readElement(app, kAXFocusedWindowAttribute)
            ?? readElement(app, kAXMainWindowAttribute)
        let title: String? = window.flatMap { read($0, kAXTitleAttribute) }
        let menuBar = readElement(app, kAXMenuBarAttribute)
        let focused = readElement(app, kAXFocusedUIElementAttribute)
        var entries: [Entry] = []

        // App menus are siblings of windows. Visit their top-level items first
        // so a dense document cannot starve navigation controls.
        if let menuBar {
            for item in children(menuBar).prefix(24) {
                try Task.checkCancellation()
                if let entry = entry(for: item, id: entries.count + 1) {
                    entries.append(entry)
                }
            }
        }
        if let focused, let role: String = read(focused, kAXRoleAttribute), role == "AXMenu" {
            for command in children(focused).prefix(24) {
                if let entry = entry(for: command, id: entries.count + 1) {
                    entries.append(entry)
                }
            }
        }

        var queue: [(AXUIElement, Int)] = window.map { [($0, 0)] } ?? []
        var cursor = 0
        var visited = Set<AXUIElement>()
        while cursor < queue.count && cursor < 240 && entries.count < 90 {
            try Task.checkCancellation()
            if Timing.milliseconds(start.duration(to: clock.now)) > 350 { break }
            let (element, depth) = queue[cursor]
            cursor += 1
            guard visited.insert(element).inserted else { continue }
            if let entry = entry(for: element, id: entries.count + 1) { entries.append(entry) }
            if depth < 9 {
                let room = max(0, 240 - queue.count)
                queue.append(contentsOf: children(element).prefix(room).map { ($0, depth + 1) })
            }
        }

        observation = Observation(pid: target.id, window: window, focused: focused, entries: entries)
        return DesktopSnapshot(controls: entries.map(\.control), title: title,
                               elapsed: Timing.milliseconds(start.duration(to: clock.now)))
    }

    func resolve(_ label: String, on target: DesktopApp, rescan: Bool) throws -> Control {
        if rescan { _ = try inspect(target) }
        guard let observation, observation.pid == target.id else { throw DesktopError.stale }
        switch ControlMatcher.match(label, among: observation.entries.map(\.control)) {
        case .found(let control): return control
        case .missing: throw DesktopError.missing(label)
        case .ambiguous(let controls): throw DesktopError.ambiguous(controls)
        }
    }

    func perform(_ action: Action, control: Control?, on target: DesktopApp,
                 revalidateFocus: Bool) throws {
        try Task.checkCancellation()
        try checkPermission(target)
        try requireForeground(target)
        let app = AXUIElementCreateApplication(target.id)
        if revalidateFocus {
            guard let observation, observation.pid == target.id,
                  sameWindow(observation.window, readElement(app, kAXFocusedWindowAttribute)
                             ?? readElement(app, kAXMainWindowAttribute)),
                  sameWindow(observation.focused, readElement(app, kAXFocusedUIElementAttribute))
            else { throw DesktopError.stale }
        }

        switch action {
        case .press:
            guard let observation, observation.pid == target.id,
                  let control,
                  let saved = observation.entries.first(where: { $0.control == control }),
                  sameWindow(observation.window, readElement(app, kAXFocusedWindowAttribute)
                              ?? readElement(app, kAXMainWindowAttribute)),
                  let current = entry(for: saved.element, id: control.id),
                  current.control == control, current.action == saved.action else { throw DesktopError.stale }
            try Task.checkCancellation()
            try requireForeground(target)
            if let action = saved.action {
                try validate(AXUIElementPerformAction(saved.element, action as CFString))
            } else {
                try validate(AXUIElementSetAttributeValue(saved.element, kAXFocusedAttribute as CFString, kCFBooleanTrue))
            }
        case .type(let text):
            guard let field = readElement(app, kAXFocusedUIElementAttribute),
                  let role: String = read(field, kAXRoleAttribute),
                  textRoles.contains(role),
                  (read(field, kAXSubroleAttribute) as String?) != "AXSecureTextField" else { throw DesktopError.focus }
            var settable = DarwinBoolean(false)
            let attribute = kAXSelectedTextAttribute as CFString
            try Task.checkCancellation()
            try requireForeground(target)
            if AXUIElementIsAttributeSettable(field, attribute, &settable) == .success, settable.boolValue {
                try validate(AXUIElementSetAttributeValue(field, attribute, text as CFString))
            } else {
                let units = Array(text.utf16)
                guard units.count <= 1000 else {
                    throw DesktopError.unsupported("This field accepts up to 1000 characters per command.")
                }
                // Unicode events have a limited payload. Break on complete
                // characters so surrogate pairs are never split between events.
                for character in text {
                    try Task.checkCancellation()
                    try requireForeground(target)
                    guard sameWindow(field, readElement(app, kAXFocusedUIElementAttribute)) else {
                        throw DesktopError.focus
                    }
                    guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
                          let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) else {
                        throw DesktopError.unsupported("Could not create a typing event.")
                    }
                    let unicode = Array(String(character).utf16)
                    unicode.withUnsafeBufferPointer {
                        event.keyboardSetUnicodeString(stringLength: $0.count, unicodeString: $0.baseAddress)
                    }
                    event.postToPid(target.id)
                    up.postToPid(target.id)
                }
            }
        case .key(let key):
            let (code, flags) = keyEvent(key)
            try sendKey(code, flags: flags, pid: target.id)
        case .scroll(let direction):
            try sendKey(direction == .up ? 116 : 121, flags: [], pid: target.id)
        case .open, .visit, .pressText, .point, .gesture, .inspect, .readWindow: break
        }
    }

    private func checkPermission(_ target: DesktopApp) throws {
        guard AXIsProcessTrusted() else { throw DesktopError.permission }
        guard NSRunningApplication(processIdentifier: target.id)?.isTerminated == false else {
            throw DesktopError.closed
        }
        AXUIElementSetMessagingTimeout(system, 0.18)
    }

    private func requireForeground(_ target: DesktopApp) throws {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.id else {
            throw DesktopError.foreground
        }
    }

    private func sameWindow(_ first: AXUIElement?, _ second: AXUIElement?) -> Bool {
        switch (first, second) {
        case (nil, nil): true
        case (let first?, let second?): CFEqual(first, second)
        default: false
        }
    }

    private func entry(for element: AXUIElement, id: Int) -> Entry? {
        let attributes = [kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute,
                          kAXDescriptionAttribute, kAXHelpAttribute, kAXEnabledAttribute]
        var raw: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, attributes as CFArray, [],
                                                     &raw) == .success,
              let values = raw as? [Any], values.count == attributes.count,
              let role = values[0] as? String, controlRoles.contains(role),
              values[1] as? String != "AXSecureTextField" else { return nil }
        var supported: CFArray?
        AXUIElementCopyActionNames(element, &supported)
        let names = supported as? [String] ?? []
        let press = [kAXPressAction, kAXPickAction, kAXShowMenuAction].first { names.contains($0) }
        guard press != nil || textRoles.contains(role) else { return nil }
        let name = values[2...4].compactMap { $0 as? String }.first(where: { !$0.isEmpty })
            ?? (textRoles.contains(role) ? "Text field" : "")
        guard !name.isEmpty else { return nil }
        return Entry(control: Control(id: id, role: role, name: String(name.prefix(160)),
                                      enabled: values[5] as? Bool ?? true),
                     element: element, action: press)
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        let visible: [AXUIElement]? = read(element, kAXVisibleChildrenAttribute)
        if let visible, !visible.isEmpty { return visible }
        var values: CFArray?
        guard AXUIElementCopyAttributeValues(element, kAXChildrenAttribute as CFString,
                                             0, 80, &values) == .success else { return [] }
        return values as? [AXUIElement] ?? []
    }

    private func read<Value>(_ element: AXUIElement, _ attribute: String) -> Value? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else { return nil }
        return result as? Value
    }

    private func readElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success,
              let result, CFGetTypeID(result) == AXUIElementGetTypeID() else { return nil }
        return (result as! AXUIElement)
    }

    private func validate(_ result: AXError) throws {
        guard result == .success else { throw DesktopError.system(result.rawValue) }
    }

    private func sendKey(_ code: CGKeyCode, flags: CGEventFlags, pid: pid_t) throws {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false) else {
            throw DesktopError.unsupported("Could not create a keyboard event.")
        }
        down.flags = flags
        up.flags = flags
        down.postToPid(pid)
        up.postToPid(pid)
    }

    private func keyEvent(_ key: Action.Key) -> (CGKeyCode, CGEventFlags) {
        switch key {
        case .tab: (48, [])
        case .space: (49, [])
        case .escape: (53, [])
        case .enter: (36, [])
        case .up: (126, [])
        case .down: (125, [])
        case .left: (123, [])
        case .right: (124, [])
        case .newDocument: (45, .maskCommand)
        case .closeTab: (13, .maskCommand)
        case .goBack: (33, .maskCommand)
        }
    }
}
