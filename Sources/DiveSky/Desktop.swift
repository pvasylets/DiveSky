import AppKit
import ApplicationServices
import DiveSkyCore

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
        case .permission: "Allow DiveSky in Accessibility, then try the command again."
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
            "More than one control matched: " + matches.prefix(6).map { "#\($0.id) \($0.role.dropFirst(2)) \($0.name)" }.joined(separator: ", ")
        case .system(let code): "macOS did not complete the Accessibility action (\(code))."
        }
    }
}

/// Keep the AX object on the desktop actor. The value also records tab
/// metadata because browsers often reuse their window object across tabs.
struct WindowIdentity<Element: Equatable>: Equatable {
    let pid: pid_t
    let element: Element
    let title: String?
    let document: String?
}

enum TextFocus {
    static let roles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]

    static func allowsTyping(role: String, subrole: String?) -> Bool {
        roles.contains(role) && subrole != "AXSecureTextField"
    }

    static func isPageFind(role: String, subrole: String?, labels: [String]) -> Bool {
        guard allowsTyping(role: role, subrole: subrole), role != "AXComboBox" else { return false }
        let allowed: Set<String> = [
            "find", "find in page", "find on page", "find on this page", "find in this page",
            "найти", "найти на странице", "знайти", "знайти на сторінці", "znajdź", "znajdź na stronie"
        ]
        let names = labels.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .…:")) }
            .filter { !$0.isEmpty }
        return !names.isEmpty && names.allSatisfy(allowed.contains)
    }

    static func isSearch(role: String, subrole: String?, label: String) -> Bool {
        guard allowsTyping(role: role, subrole: subrole) else { return false }
        guard !EditorPolicy.isLocation(label) else { return false }
        if role == "AXSearchField" || subrole == "AXSearchField" { return true }
        if SurfaceIntent.search.matches(Control(id: 1, role: role, name: label), host: nil) { return true }
        let words = label.lowercased().split { !$0.isLetter && !$0.isNumber }
        return words.contains { ["search", "find", "поиск", "знайти", "пошук", "szukaj", "найти"].contains($0) }
    }
}

/// Keep a requested field separate from ordinary focus. Failure to resolve
/// a field must not leave the old editor eligible for the next insertion.
struct FieldRequest<Element: Equatable> {
    let pid: pid_t
    let created: ContinuousClock.Instant
    var verified: Element?

    init(pid: pid_t, now: ContinuousClock.Instant = .now) {
        self.pid = pid
        created = now
    }

    func protects(_ target: pid_t, at now: ContinuousClock.Instant = .now) -> Bool {
        target == pid && now - created < .seconds(30)
    }

    func matches(_ current: Element?) -> Bool {
        guard let verified, let current else { return false }
        return verified == current
    }
}

actor Desktop {
    struct Entry {
        let control: Control
        let element: AXUIElement
        let action: String?
    }

    private struct Observation {
        let pid: pid_t
        let window: WindowIdentity<AXUIElement>?
        let focused: AXUIElement?
        let entries: [Entry]
    }

    struct Page {
        let element: AXUIElement
        let url: URL
    }

    struct Editor {
        let id: UUID
        let window: Window
        let field: AXUIElement
        let fingerprint: Int
        let caret: Int?
        let page: Page?
    }
    var editor: Editor?

    private var observation: Observation?
    private let system = AXUIElementCreateSystemWide()
    let controlRoles: Set<String> = [
        "AXButton", "AXPopUpButton", "AXMenuButton", "AXMenuItem", "AXMenuBarItem",
        "AXCheckBox", "AXRadioButton", "AXLink", "AXTab", "AXDisclosureTriangle",
        "AXTextField", "AXTextArea", "AXComboBox", "AXSearchField", "AXIncrementor",
    ]

    typealias Window = WindowIdentity<AXUIElement>
    private var scrollDocument: (element: AXUIElement, url: URL)?
    var committedPage: Page?
    var pinned: Window? {
        didSet {
            scrollDocument = nil
            committedPage = nil
        }
    }

    /// Keep a follow-up scroll on the same live document even when the
    /// unread count changes in the title. All other actions stay strict.
    func rememberScrollDocument(_ target: DesktopApp) {
        guard AppLauncher.browsers.contains(target.bundle), let anchor = pinned,
              let root = documentRoot(in: anchor.element, app: AXUIElementCreateApplication(target.id)),
              let url: URL = read(root, kAXURLAttribute), url.scheme == "https" else { return }
        scrollDocument = (root, url)
    }

    func validateScrollDocument(_ target: DesktopApp, input: InputGuard) async throws {
        guard let anchor = pinned else { throw DesktopError.stale }
        guard let saved = scrollDocument else { return try validateWindow(target) }
        // Lazy loading can briefly remove the center hit or its URL. Only
        // retry missing observations. A changed identity always ends the turn.
        for attempt in 0...3 {
            if attempt > 0 { try await Task.sleep(for: .milliseconds(35)) }
            try input.check()
            try checkPermission(target)
            guard pinned == anchor, let current = identity(target),
                  current.pid == anchor.pid, current.element == anchor.element,
                  current.document == anchor.document else { throw DesktopError.stale }
            guard let root = documentRoot(in: current.element, app: AXUIElementCreateApplication(target.id)) else { continue }
            guard root == saved.element else { throw DesktopError.stale }
            guard let url: URL = read(root, kAXURLAttribute) else { continue }
            guard url == saved.url else { throw DesktopError.stale }
            pinned = current
            scrollDocument = saved
            return
        }
        throw DesktopError.stale
    }

    private var browserFind: AXUIElement?
    var searchField: AXUIElement? {
        didSet { browserFind = nil }
    }

    /// A page can intercept Cmd-F and put focus on its own search field.
    /// Require a complete path to the browser window outside all web areas.
    private func requireBrowserChrome(_ field: AXUIElement) throws {
        guard let window = pinned?.element else { throw DesktopError.window }
        let attributes = [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute]
        guard let role: String = read(field, kAXRoleAttribute),
              TextFocus.isPageFind(role: role, subrole: read(field, kAXSubroleAttribute),
                                   labels: attributes.compactMap { read(field, $0) }) else { throw DesktopError.stale }
        var node: AXUIElement? = field
        for _ in 0..<64 {
            try Task.checkCancellation()
            guard let item = node else { break }
            if CFEqual(item, window) { return }
            guard let role: String = read(item, kAXRoleAttribute), role != "AXWebArea" else { break }
            node = readElement(item, kAXParentAttribute)
        }
        throw DesktopError.stale
    }
    private var focusBeforeSearch: AXUIElement?
    var requestedField: FieldRequest<AXUIElement>?

    func identity(_ target: DesktopApp) -> Window? {
        let app = AXUIElementCreateApplication(target.id)
        guard let window = readElement(app, kAXFocusedWindowAttribute)
            ?? readElement(app, kAXMainWindowAttribute) else { return nil }
        return Window(pid: target.id, element: window, title: read(window, kAXTitleAttribute),
                      document: read(window, kAXDocumentAttribute))
    }

    /// The console serializes runs. Each run must establish its own anchor.
    func pin(_ target: DesktopApp, expectingNewDocument: Bool = false) async throws {
        try checkPermission(target)
        searchField = nil
        focusBeforeSearch = nil
        let deadline = ContinuousClock.now + .seconds(target.bundle == "com.apple.TextEdit" ? 4 : 1)
        repeat {
            try Task.checkCancellation()
            if let current = identity(target), !expectingNewDocument || current != pinned {
                pinned = current
                return
            }
            try await Task.sleep(for: .milliseconds(40))
        } while ContinuousClock.now < deadline
        throw DesktopError.window
    }

    func hasCurrentAnchor(_ target: DesktopApp) -> Bool {
        guard let pinned else { return false }
        return identity(target) == pinned
    }

    func pinSwitchedTab(_ target: DesktopApp, input: InputGuard) async throws {
        guard AppLauncher.browsers.contains(target.bundle), let old = pinned else { throw DesktopError.stale }
        let end = ContinuousClock.now + .milliseconds(750)
        repeat {
            try input.check()
            try requireForeground(target)
            guard let current = identity(target), current.element == old.element else { throw DesktopError.stale }
            if current != old {
                pinned = current
                searchField = nil
                return
            }
            try await Task.sleep(for: .milliseconds(30))
        } while .now < end
        throw DesktopError.unsupported("Could not verify the tab switch. Check the tab before continuing.")
    }

    func validateWindow(_ target: DesktopApp) throws {
        try checkPermission(target)
        guard let pinned, identity(target) == pinned else { throw DesktopError.stale }
    }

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
        let anchor = identity(target)
        let window = anchor?.element
        let title = anchor?.title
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

        guard identity(target) == anchor else { throw DesktopError.stale }
        observation = Observation(pid: target.id, window: anchor, focused: focused, entries: entries)
        return DesktopSnapshot(controls: entries.map(\.control), title: title,
                               elapsed: Timing.milliseconds(start.duration(to: clock.now)))
    }

    func resolve(_ label: String, on target: DesktopApp, rescan: Bool) throws -> Control {
        let query = ControlQuery(label)
        if query.kind == .field { requestedField = FieldRequest(pid: target.id) }
        if rescan { _ = try inspect(target) }
        guard let observation, observation.pid == target.id else { throw DesktopError.stale }
        if let spatial = query.spatial {
            guard let match = spatialMatch(spatial, in: observation) else {
                throw DesktopError.unsupported("Could not verify a unique neighboring control. Use its visible name.")
            }
            return match
        }
        switch query.resolve(among: observation.entries.map(\.control)) {
        case .found(let control): return control
        case .missing: throw DesktopError.missing(label)
        case .ambiguous(let controls): throw DesktopError.ambiguous(controls)
        }
    }

    private func spatialMatch(_ query: SpatialQuery, in snapshot: Observation) -> Control? {
        query.resolve(among: snapshot.entries.map(\.control)) { control in
            guard let saved = snapshot.entries.first(where: { $0.control.id == control.id }) else { return nil }
            return try? AXGeometry.frame(saved.element)
        }
    }

    func perform(_ action: Action, control: Control?, on target: DesktopApp,
                 revalidateFocus: Bool, inputGuard: InputGuard, reviewedEditor: Editor? = nil) async throws {
        try inputGuard.check()
        try checkPermission(target)
        try requireForeground(target)
        let app = AXUIElementCreateApplication(target.id)
        try validateWindow(target)
        // Escape and repeat are meaningful only in the same search UI.
        // A tab or dialog can change focus without changing the window title.
        if let searchField, !sameWindow(searchField, readElement(app, kAXFocusedUIElementAttribute)) {
            throw DesktopError.stale
        }
        if revalidateFocus {
            guard let observation, observation.pid == target.id,
                  let window = observation.window, identity(target) == window,
                  sameWindow(observation.focused, readElement(app, kAXFocusedUIElementAttribute))
            else { throw DesktopError.stale }
        }

        if let scroll = BrowserScroll(action),
           AppLauncher.browsers.contains(target.bundle) || scroll.isMeasured {
            guard let window = pinned?.element else { throw DesktopError.window }
            // Wheel events need the window server to route the location to
            // the nested view. Hit-test immediately before posting.
            try requireForeground(target)
            let event = try scroll.event(window: window)
            try requireForeground(target)
            try inputGuard.check()
            event.post(tap: .cgSessionEventTap)
            return
        }

        switch action {
        case .press(let label):
            guard let observation, observation.pid == target.id,
                  let control,
                  let saved = observation.entries.first(where: { $0.control == control }),
                  let window = observation.window, identity(target) == window,
                  let current = entry(for: saved.element, id: control.id),
                  current.control == control, current.action == saved.action else { throw DesktopError.stale }
            try inputGuard.check()
            if let spatial = ControlQuery(label).spatial {
                _ = try inspect(target)
                guard let fresh = self.observation, fresh.window == window,
                      spatialMatch(spatial, in: fresh) == control,
                      let match = fresh.entries.first(where: { $0.control == control }),
                      CFEqual(match.element, saved.element),
                      case .found(let anchor) = spatial.anchor.resolve(among: observation.entries.map(\.control)),
                      let original = observation.entries.first(where: { $0.control == anchor }),
                      let current = fresh.entries.first(where: { $0.control == anchor }),
                      CFEqual(original.element, current.element) else { throw DesktopError.stale }
                try validateWindow(target)
                try inputGuard.check()
            }
            try requireForeground(target)
            if TextFocus.roles.contains(control.role) {
                try await focus(saved, app: app, target: target, inputGuard: inputGuard)
            } else if let action = saved.action {
                try validate(AXUIElementPerformAction(saved.element, action as CFString))
            } else { throw DesktopError.stale }
        case .type(let text):
            let receiver = readElement(app, kAXFocusedUIElementAttribute)
            try verifyInsertionTarget(receiver, target: target)
            guard let field = receiver,
                  let role: String = read(field, kAXRoleAttribute),
                  TextFocus.allowsTyping(role: role, subrole: read(field, kAXSubroleAttribute)) else { throw DesktopError.focus }
            if revalidateFocus && !sameWindow(observation?.focused, field) { throw DesktopError.stale }
            if let reviewedEditor {
                guard reviewedEditor.window == identity(target), CFEqual(reviewedEditor.field, field),
                      let value: String = read(field, kAXValueAttribute),
                      value.hashValue == reviewedEditor.fingerprint,
                      try insertionCaret(field, value: value) == reviewedEditor.caret else { throw DesktopError.stale }
            }
            if let searchField, !CFEqual(searchField, field) { throw DesktopError.stale }
            if browserFind != nil { try requireBrowserChrome(field) }
            if committedPage != nil { try requirePageField(field, target: target) }
            var settable = DarwinBoolean(false)
            let attribute = kAXSelectedTextAttribute as CFString
            try inputGuard.check()
            try requireForeground(target)
            // Chromium can acknowledge AXSelectedText without firing a
            // contenteditable input event. Use Unicode events in browsers.
            if !AppLauncher.browsers.contains(target.bundle),
               AXUIElementIsAttributeSettable(field, attribute, &settable) == .success, settable.boolValue {
                try inputGuard.check()
                try requireForeground(target)
                try validateWindow(target)
                guard sameWindow(field, readElement(app, kAXFocusedUIElementAttribute)) else { throw DesktopError.focus }
                try inputGuard.check()
                try validate(AXUIElementSetAttributeValue(field, attribute, text as CFString))
            } else {
                let units = Array(text.utf16)
                guard units.count <= 1000 else {
                    throw DesktopError.unsupported("This field accepts up to 1000 characters per command.")
                }
                // Unicode events have a limited payload. Break on complete
                // characters so surrogate pairs are never split between events.
                guard !text.unicodeScalars.contains(where: {
                    CharacterSet.controlCharacters.contains($0) && $0 != "\n"
                }) else { throw DesktopError.unsupported("This editor cannot accept control characters.") }
                for character in text {
                    try inputGuard.check()
                    try requireForeground(target)
                    try validateWindow(target)
                    if let page = committedPage {
                        guard let current: URL = read(page.element, kAXURLAttribute), current == page.url else {
                            throw DesktopError.stale
                        }
                    }
                    guard sameWindow(field, readElement(app, kAXFocusedUIElementAttribute)),
                          let currentRole: String = read(field, kAXRoleAttribute),
                          TextFocus.allowsTyping(role: currentRole, subrole: read(field, kAXSubroleAttribute)) else {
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
                    try inputGuard.check()
                    event.postToPid(target.id)
                    up.postToPid(target.id)
                    if AppLauncher.browsers.contains(target.bundle) { try await Task.sleep(for: .milliseconds(5)) }
                }
            }
        case .shortcut(let shortcut):
            if shortcut == .paste || shortcut == .cut {
                try verifyInsertionTarget(readElement(app, kAXFocusedUIElementAttribute), target: target)
            }
            let (code, flags) = try shortcut.event(in: target.bundle)
            try inputGuard.check()
            try sendKey(code, flags: flags, pid: target.id)
        case .navigate(let navigation):
            let (code, flags) = try navigation.shortcut(in: target.bundle)
            if navigation == .find || navigation == .musicSearch {
                requestedField = FieldRequest(pid: target.id)
                focusBeforeSearch = readElement(app, kAXFocusedUIElementAttribute)
                searchField = nil
            }
            try inputGuard.check()
            try sendKey(code, flags: flags, pid: target.id)
        case .key(let key):
            let (code, flags) = keyEvent(key)
            try inputGuard.check()
            try sendKey(code, flags: flags, pid: target.id)
            if key == .escape { searchField = nil }
        case .scroll(let direction):
            try inputGuard.check()
            try sendKey(direction == .up ? 116 : 121, flags: [], pid: target.id)
        case .surface, .scrollBy: throw DesktopError.window
        case .open, .visit, .pressText, .point, .gesture, .inspect, .readWindow: break
        }
    }

    func verifyInsertionTarget(_ field: AXUIElement?, target: DesktopApp) throws {
        guard let request = requestedField, request.protects(target.id) else { return }
        guard request.matches(field) else {
            throw DesktopError.unsupported("The requested field is not focused. Select the field again before typing.")
        }
        requestedField = nil
    }

    /// A field can expose AXShowMenu or AXPress without transferring focus.
    /// Always request focus explicitly and verify the actual input receiver.
    func focus(_ entry: Entry, app: AXUIElement, target: DesktopApp, inputGuard: InputGuard) async throws {
        requestedField = FieldRequest(pid: target.id)
        if !sameWindow(entry.element, readElement(app, kAXFocusedUIElementAttribute)) {
            try inputGuard.check()
            try requireForeground(target)
            try validate(AXUIElementSetAttributeValue(entry.element, kAXFocusedAttribute as CFString, kCFBooleanTrue))
        }
        let deadline = ContinuousClock.now + .milliseconds(500)
        repeat {
            try inputGuard.check()
            try requireForeground(target)
            try validateWindow(target)
            if let field = readElement(app, kAXFocusedUIElementAttribute), CFEqual(field, entry.element),
               let role: String = read(field, kAXRoleAttribute),
               TextFocus.allowsTyping(role: role, subrole: read(field, kAXSubroleAttribute)) {
                requestedField?.verified = field
                return
            }
            try await Task.sleep(for: .milliseconds(25))
        } while ContinuousClock.now < deadline
        throw DesktopError.unsupported("Could not verify focus in the selected field. Check the target before typing.")
    }

    /// Require a focus transition. Never read field contents. A generic editable role alone cannot
    /// establish that the intended search field received focus.
    func requireSearchFocus(_ target: DesktopApp, inputGuard: InputGuard, site: Bool = false) async throws {
        let app = AXUIElementCreateApplication(target.id)
        // Some web-backed apps expose the focused field only while
        // assistive technology is actively requesting their accessibility tree.
        let manual = "AXManualAccessibility" as CFString
        let wasDisabled = (read(app, manual as String) as Bool?) == false
        let enabled = wasDisabled && AXUIElementSetAttributeValue(app, manual, kCFBooleanTrue) == .success
        defer { if enabled { AXUIElementSetAttributeValue(app, manual, kCFBooleanFalse) } }
        let deadline = ContinuousClock.now + .milliseconds(800)
        repeat {
            try inputGuard.check()
            try requireForeground(target)
            try validateWindow(target)
            if let field = readElement(app, kAXFocusedUIElementAttribute),
               !sameWindow(focusBeforeSearch, field),
               let role: String = read(field, kAXRoleAttribute), TextFocus.roles.contains(role) {
                let attributes = [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute]
                let labels: [String] = attributes.compactMap { read(field, $0) }
                let subrole: String? = read(field, kAXSubroleAttribute)
                if !labels.contains(where: EditorPolicy.isLocation),
                   (labels.isEmpty ? [""] : labels).contains(where: {
                       TextFocus.isSearch(role: role, subrole: subrole, label: $0)
                   }) {
                    let browser = !site && AppLauncher.browsers.contains(target.bundle)
                    if browser { try requireBrowserChrome(field) }
                    if site { try requirePageField(field, target: target) }
                    requestedField = FieldRequest(pid: target.id)
                    requestedField?.verified = field
                    searchField = field
                    if browser { browserFind = field }
                    return
                }
            }
            try await Task.sleep(for: .milliseconds(40))
        } while ContinuousClock.now < deadline
        throw DesktopError.unsupported("Search shortcut sent. Focus could not be verified. No further input was sent.")
    }

    func checkPermission(_ target: DesktopApp) throws {
        guard AXIsProcessTrusted() else { throw DesktopError.permission }
        guard let app = NSRunningApplication(processIdentifier: target.id),
              !app.isTerminated, app.bundleIdentifier == target.bundle else {
            throw DesktopError.closed
        }
        AXUIElementSetMessagingTimeout(system, 0.18)
    }

    func requireForeground(_ target: DesktopApp) throws {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.id else {
            throw DesktopError.foreground
        }
    }

    func sameWindow(_ first: AXUIElement?, _ second: AXUIElement?) -> Bool {
        switch (first, second) {
        case (nil, nil): true
        case (let first?, let second?): CFEqual(first, second)
        default: false
        }
    }

    func entry(for element: AXUIElement, id: Int) -> Entry? {
        let attributes = [kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute,
                          kAXDescriptionAttribute, kAXHelpAttribute, kAXEnabledAttribute, kAXPlaceholderValueAttribute]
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
        guard press != nil || TextFocus.roles.contains(role) else { return nil }
        let name = [values[2], values[3], values[6], values[4]].compactMap { $0 as? String }.first(where: { !$0.isEmpty })
            ?? (TextFocus.roles.contains(role) ? "Text field" : "")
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

    func read<Value>(_ element: AXUIElement, _ attribute: String) -> Value? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else { return nil }
        return result as? Value
    }

    func readElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success,
              let result, CFGetTypeID(result) == AXUIElementGetTypeID() else { return nil }
        return (result as! AXUIElement)
    }

    func validate(_ result: AXError) throws {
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
