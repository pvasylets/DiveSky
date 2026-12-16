import AppKit
import ApplicationServices
import DiveSkyCore

extension Desktop {
    func insertionCaret(_ field: AXUIElement, value: String) throws -> Int? {
        if EditorPolicy.isEmpty(value) { return nil }
        var raw: CFTypeRef?
        var range = CFRange()
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &raw) == .success,
              let raw, CFGetTypeID(raw) == AXValueGetTypeID(),
              AXValueGetValue(raw as! AXValue, .cfRange, &range),
              range.length == 0, (0...value.utf16.count).contains(range.location) else {
            throw DesktopError.unsupported("Place the cursor without selecting text, or use an empty editor.")
        }
        return range.location
    }

    /// Inspect only the field that already owns keyboard focus. Never select
    /// the first available text box, read secure values or borrow another tab.
    func bindEditor(_ target: DesktopApp, composer: Bool, input: InputGuard) async throws -> UUID {
        let app = AXUIElementCreateApplication(target.id)
        let limit = ContinuousClock.now + .milliseconds(composer ? 6500 : 500)
        var focusRequested = false
        editor = nil
        repeat {
            try input.check()
            try requireForeground(target)
            try checkPermission(target)
            if let window = identity(target), window == pinned,
               let field = readElement(app, kAXFocusedUIElementAttribute),
               let role: String = read(field, kAXRoleAttribute),
               TextFocus.allowsTyping(role: role, subrole: read(field, kAXSubroleAttribute)),
               !composer || role == "AXTextArea" || role == "AXTextField" {
                let name = entry(for: field, id: 1)?.control.name ?? ""
                let placeholder: String = read(field, kAXPlaceholderValueAttribute) ?? ""
                let recognized = EditorPolicy.composer(name) || EditorPolicy.composer(placeholder)
                if !composer || recognized,
                   !TextFocus.isSearch(role: role, subrole: read(field, kAXSubroleAttribute), label: name),
                   !EditorPolicy.isLocation(name), !EditorPolicy.isLocation(placeholder) {
                    let page = try requirePageField(field, target: target)
                    let id = UUID()
                    guard let value: String = read(field, kAXValueAttribute) else {
                        throw DesktopError.unsupported("The editor could not confirm its contents. No text was inserted.")
                    }
                    if composer && !EditorPolicy.isEmpty(value) {
                        throw DesktopError.unsupported("This editor contains text. Focus an empty composer or start dictation explicitly.")
                    }
                    try verifyInsertionTarget(field, target: target)
                    editor = Editor(id: id, window: window, field: field, fingerprint: value.hashValue,
                                    caret: try insertionCaret(field, value: value), page: page)
                    return id
                }
            }
            if composer && !focusRequested, let window = identity(target), window == pinned,
               let root = documentRoot(in: window.element, app: app),
               let destination: URL = read(root, kAXURLAttribute),
               let field = composerField(in: root, at: destination) {
                try input.check()
                try requireForeground(target)
                guard identity(target) == window else { continue }
                try requirePageField(field, target: target)
                try input.check()
                focusRequested = true
                _ = AXUIElementSetAttributeValue(field, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            }
            try await Task.sleep(for: .milliseconds(75))
        } while ContinuousClock.now < limit
        throw DesktopError.unsupported(composer
            ? "Couldn’t verify the post field. Select the editor and say Start dictation."
            : "Focus the intended text editor and say Start dictation again.")
    }

    private func composerField(in root: AXUIElement, at url: URL) -> AXUIElement? {
        guard url.scheme == "https" else { return nil }
        let allowed: Set<String>
        switch (url.host, url.path) {
        case ("www.linkedin.com", "/sharing/compose"): allowed = ["share your thoughts", "what do you want to talk about?"]
        case ("x.com", "/compose/post"): allowed = ["what's happening?", "post text"]
        default: return nil
        }
        var queue = [root]
        var cursor = 0
        while cursor < queue.count && cursor < 100 && !Task.isCancelled {
            let item = queue[cursor]
            cursor += 1
            if let role: String = read(item, kAXRoleAttribute), ["AXTextArea", "AXTextField"].contains(role),
               let candidate = entry(for: item, id: cursor), candidate.control.enabled,
               allowed.contains(candidate.control.name.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .…"))) {
                return item
            }
            queue.append(contentsOf: allChildren(item).prefix(max(0, 100 - queue.count)))
        }
        return nil
    }

    func insertDraft(_ text: String, id: UUID, target: DesktopApp, input: InputGuard) async throws {
        try input.check()
        try requireForeground(target)
        let app = AXUIElementCreateApplication(target.id)
        guard let editor, editor.id == id, identity(target) == editor.window,
              sameWindow(editor.field, readElement(app, kAXFocusedUIElementAttribute)),
              let role: String = read(editor.field, kAXRoleAttribute),
              TextFocus.allowsTyping(role: role, subrole: read(editor.field, kAXSubroleAttribute))
        else { throw DesktopError.stale }
        let value: String? = read(editor.field, kAXValueAttribute)
        guard let value, value.hashValue == editor.fingerprint,
              let expected = EditorPolicy.expectedValue(before: value, caret: editor.caret, inserting: text)
        else { throw DesktopError.stale }
        self.editor = nil
        pinned = editor.window
        committedPage = editor.page
        try requirePageField(editor.field, target: target)
        try await perform(.type(text), control: nil, on: target, revalidateFocus: false, inputGuard: input, reviewedEditor: editor)
        let deadline = ContinuousClock.now + .milliseconds(900)
        repeat {
            try await Task.sleep(for: .milliseconds(45))
            try input.check()
            try requireForeground(target)
            guard sameWindow(editor.field, readElement(app, kAXFocusedUIElementAttribute)),
                  identity(target) == editor.window else { throw DesktopError.stale }
            try requirePageField(editor.field, target: target)
            if let after: String = read(editor.field, kAXValueAttribute),
               after == expected && after != value { return }
        } while .now < deadline
        throw DesktopError.unsupported("Insertion unverified. Draft kept. Check the editor before trying again.")
    }

}
