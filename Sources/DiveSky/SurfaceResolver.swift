import AppKit
import ApplicationServices
import DiveSkyCore

extension Desktop {
    private func accessibilityReady(_ application: AXUIElement) -> Bool {
        let ready: Bool? = read(application, "AXManualAccessibility")
        return ready == true
    }

    /// Find a renderer hidden behind browser chrome via the enclosing
    /// document, without moving the mouse, clicking or reading page text.
    func documentRoot(in window: AXUIElement, app: AXUIElement) -> AXUIElement? {
        guard let bounds = try? AXGeometry.frame(window) else { return nil }
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(app, Float(bounds.midX), Float(bounds.midY), &hit) == .success
        else { return nil }
        return pageAncestor(of: hit, in: window, outermost: true)
    }

    /// The center point may hit an embedded frame. Follow the entire path
    /// to the trusted window before treating any web area as the page.
    func pageAncestor(of element: AXUIElement?, in window: AXUIElement, outermost: Bool) -> AXUIElement? {
        var node = element
        var root: AXUIElement?
        for _ in 0..<64 {
            guard let item = node else { return nil }
            if CFEqual(item, window) { return root }
            guard let role: String = read(item, kAXRoleAttribute) else { return nil }
            if role == "AXWebArea" {
                guard outermost || root == nil else { return nil }
                root = item
            }
            node = readElement(item, kAXParentAttribute)
        }
        return nil
    }

    @discardableResult
    func requirePageField(_ field: AXUIElement, target: DesktopApp) throws -> Page? {
        guard AppLauncher.browsers.contains(target.bundle) else { return nil }
        guard let window = pinned?.element, let page = pageAncestor(of: field, in: window, outermost: false),
              let url: URL = read(page, kAXURLAttribute), url.scheme == "https",
              let root = documentRoot(in: window, app: AXUIElementCreateApplication(target.id)),
              CFEqual(page, root) else { throw DesktopError.stale }
        if let committedPage {
            guard committedPage.element == page, committedPage.url == url else { throw DesktopError.stale }
        }
        return Page(element: page, url: url)
    }

    func waitForDestination(_ destination: URL, in app: DesktopApp, input: InputGuard) async throws {
        let until = ContinuousClock.now + .seconds(8)
        repeat {
            try await Task.sleep(for: .milliseconds(120))
            try input.check()
            try requireForeground(app)
            do {
                try await pin(app)
                if let address = try browserLocation(app, input: input),
                   SiteNavigation.arrived(at: address, for: destination),
                   let window = pinned?.element,
                   let root = documentRoot(in: window, app: AXUIElementCreateApplication(app.id)),
                   let url: URL = read(root, kAXURLAttribute),
                   SiteNavigation.arrived(at: url, for: destination) {
                    try validateWindow(app)
                    committedPage = Page(element: root, url: url)
                    return
                }
            } catch DesktopError.stale {
                // A navigation can change title and document in two AX updates.
                // Retry observation only, never issue a second navigation.
                continue
            }
        } while .now < until
        throw DesktopError.unsupported("Could not verify the new page. Check the editor before starting dictation.")
    }

    func browserLocation(_ target: DesktopApp, input: InputGuard) throws -> URL? {
        try input.check()
        try validateWindow(target)
        try requireForeground(target)
        guard AppLauncher.browsers.contains(target.bundle), let window = pinned else { return nil }
        if let document = window.document, let url = URL(string: document), url.scheme == "https" { return url }
        let application = AXUIElementCreateApplication(target.id)
        if target.bundle.contains("operasoftware"), !accessibilityReady(application) {
            AXUIElementSetAttributeValue(application, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        if let root = documentRoot(in: window.element, app: application),
           let url: URL = read(root, kAXURLAttribute), url.scheme == "https" { return url }
        // Only inspect browser chrome outside the page. A site cannot
        // supply an address by drawing a field that looks like a URL bar.
        var queue: [AXUIElement] = [window.element]
        var cursor = 0
        while cursor < queue.count && cursor < 450 {
            try input.check()
            let item = queue[cursor]
            cursor += 1
            let role: String? = read(item, kAXRoleAttribute)
            if role == "AXWebArea" { continue }
            if role == "AXTextField" || role == "AXComboBox" {
                let name = entry(for: item, id: cursor)?.control.name.lowercased() ?? ""
                if EditorPolicy.isLocation(name),
                   let value: String = read(item, kAXValueAttribute), !value.isEmpty,
                   let url = URL(string: value.contains("://") ? value : "https://" + value), url.scheme == "https" {
                    try validateWindow(target)
                    return url
                }
            }
            queue.append(contentsOf: allChildren(item).prefix(max(0, 450 - queue.count)))
        }
        return nil
    }

    private typealias Candidate = (Entry, String?)

    private func surfaceCandidates(_ intent: SurfaceIntent, on target: DesktopApp, input: InputGuard)
            throws -> (webCount: Int, matches: [Candidate], disclosures: [Candidate]) {
        try input.check()
        try validateWindow(target)
        try requireForeground(target)
        guard let window = pinned else { throw DesktopError.window }
        let application = AXUIElementCreateApplication(target.id)
        let web = AppLauncher.browsers.contains(target.bundle)
        var webCount = 0
        let deadline = ContinuousClock.now + .milliseconds(1200)
        let root = documentRoot(in: window.element, app: application) ?? window.element
        var queue: [(AXUIElement, String?)] = [(root, nil)]
        var seen = Set<AXUIElement>()
        var index = 0
        var matches: [(Entry, String?)] = []
        var disclosures: [(Entry, String?)] = []
        while index < queue.count && index < 1200 && .now < deadline {
            try input.check()
            let (item, inherited) = queue[index]
            index += 1
            guard seen.insert(item).inserted else { continue }
            let role: String? = read(item, kAXRoleAttribute)
            var host = inherited
            if role == "AXWebArea" {
                // A third-party frame must never supply a top-level site action.
                guard inherited == nil else { continue }
                let address: URL? = read(item, kAXURLAttribute)
                if web && address?.scheme != "https" { continue }
                host = address?.scheme == "https" ? address?.host : nil
                webCount += 1
            }
            if let role, controlRoles.contains(role), (!web || inherited != nil),
               let entry = entry(for: item, id: index) {
                let url: URL? = role == "AXLink" ? read(item, kAXURLAttribute) : nil
                if matchesSurface(intent, entry: entry, host: host, url: url) {
                    matches.append((entry, host))
                } else if intent == .search && SurfaceIntent.revealsSearch(entry.control, host: host, url: url) {
                    disclosures.append((entry, host))
                }
            }
            if role != "AXStaticText" && role != "AXImage" && role != "AXMenuBar" {
                let children = try checkedChildren(item, remaining: 1200 - queue.count)
                queue.append(contentsOf: children.map { ($0, host) })
            }
        }
        try input.check()
        try validateWindow(target)
        guard index == queue.count else {
            throw DesktopError.unsupported("Control discovery timed out. No input was sent.")
        }
        try requireForeground(target)
        return (webCount, matches, disclosures)
    }

    /// Larger than the menu inspector because web controls often live under
    /// several nested groups. Keep matching and AX object identity together.
    /// Review each press independently, including links with known destinations.
    /// Consent applies only to this control, URL and window.
    func activateSurface(_ intent: SurfaceIntent, on target: DesktopApp, input: InputGuard,
                         mayRevealSearch: Bool = true,
                         review: @MainActor @Sendable (Control) async throws -> InputGuard)
            async throws -> (needsMedia: Bool, guardAfterReview: InputGuard) {
        try validateWindow(target)
        try requireForeground(target)
        guard let window = pinned else { throw DesktopError.window }
        if intent == .search { requestedField = FieldRequest(pid: target.id) }
        let application = AXUIElementCreateApplication(target.id)
        let web = AppLauncher.browsers.contains(target.bundle)
        if (web || target.bundle == "com.spotify.client"), !accessibilityReady(application) {
            // Chromium and Electron can expose only the window shell until
            // an assistive client requests the current document's AX tree.
            let manual = AXUIElementSetAttributeValue(application, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            if manual == .success { try await Task.sleep(for: .milliseconds(80)) }
            try input.check()
            try validateWindow(target)
        }
        let (webCount, matches, disclosures) = try surfaceCandidates(intent, on: target, input: input)
        if mayRevealSearch, matches.isEmpty, intent == .search, disclosures.count == 1, let (link, host) = disclosures.first {
            let url: URL? = read(link.element, kAXURLAttribute)
            try input.check()
            let consent = try await review(link.control)
            try consent.check()
            try validateWindow(target)
            let rescanned = try surfaceCandidates(intent, on: target, input: consent)
            guard rescanned.matches.isEmpty, rescanned.disclosures.count == 1,
                  let (only, source) = rescanned.disclosures.first, source == host,
                  CFEqual(only.element, link.element) else { throw DesktopError.stale }
            let freshURL: URL? = read(link.element, kAXURLAttribute)
            guard freshURL == url, sameWindow(readElement(link.element, kAXWindowAttribute), window.element),
                  link.action == kAXPressAction,
                  let current = entry(for: link.element, id: link.control.id), current.control == link.control,
                  current.action == link.action, SurfaceIntent.revealsSearch(current.control, host: host, url: url)
            else { throw DesktopError.stale }
            try requireForeground(target)
            try consent.check()
            try validate(AXUIElementPerformAction(link.element, kAXPressAction as CFString))
            if host == "www.instagram.com", let url {
                // The Explore route commits before the heading and input.
                // Retry only discovery and focus, never the original click.
                for attempt in 0..<3 {
                    try await waitForDestination(url, in: target, input: consent)
                    guard pinned?.element == window.element else { throw DesktopError.stale }
                    do {
                        return try await activateSurface(.search, on: target, input: consent,
                                                         mayRevealSearch: false, review: review)
                    } catch DesktopError.stale where attempt < 2 {
                        continue
                    } catch DesktopError.missing where attempt < 2 {
                        continue
                    }
                }
                throw DesktopError.missing("Search")
            }
            try await requireSearchFocus(target, inputGuard: consent, site: true)
            return (false, consent)
        }
        guard !matches.isEmpty else {
            if web && webCount == 0 {
                throw DesktopError.unsupported("The browser hasn't exposed this page yet. Wait for it to load, then retry.")
            }
            throw DesktopError.missing(intent.rawValue)
        }
        guard matches.count == 1, let (selected, host) = matches.first else {
            throw DesktopError.unsupported("Several controls match. Use the exact name or select one manually.")
        }
        let url: URL? = read(selected.element, kAXURLAttribute)
        guard let current = entry(for: selected.element, id: selected.control.id),
              current.control == selected.control, current.action == selected.action,
              matchesSurface(intent, entry: current, host: host, url: url) else { throw DesktopError.stale }
        try input.check()
        try requireForeground(target)
        if intent == .search {
            try requirePageField(selected.element, target: target)
            try await focus(selected, app: AXUIElementCreateApplication(target.id), target: target, inputGuard: input)
            try requirePageField(selected.element, target: target)
            searchField = selected.element
            return (false, input)
        }
        guard selected.action == kAXPressAction || selected.action == kAXPickAction,
              let action = selected.action else { throw DesktopError.stale }
        // A web link may run a handler instead of following its advertised URL.
        // Only navigation via Launch Services avoids a UI press.
        let guardAtPress = try await review(current.control)
        try guardAtPress.check()
        try validateWindow(target)
        try requireForeground(target)
        let rescanned = try surfaceCandidates(intent, on: target, input: guardAtPress)
        guard rescanned.matches.count == 1, let (only, source) = rescanned.matches.first,
              source == host, CFEqual(only.element, selected.element) else { throw DesktopError.stale }
        let destination: URL? = read(selected.element, kAXURLAttribute)
        guard destination == url, let fresh = entry(for: selected.element, id: selected.control.id),
              fresh.control == current.control, fresh.action == action,
              sameWindow(readElement(fresh.element, kAXWindowAttribute), window.element)
        else { throw DesktopError.stale }
        try guardAtPress.check()
        try validate(AXUIElementPerformAction(selected.element, action as CFString))
        if intent == .compose, ["instagram.com", "www.instagram.com"].contains(host) {
            let mediaGuard = try await openMediaMenu(on: target, input: guardAtPress, review: review)
            return (true, mediaGuard)
        }
        return (false, guardAtPress)
    }

    private func matchesSurface(_ intent: SurfaceIntent, entry: Entry, host: String?, url: URL?) -> Bool {
        guard intent == .search else { return intent.matches(entry.control, host: host, url: url) }
        guard entry.control.enabled, TextFocus.roles.contains(entry.control.role) else { return false }
        let placeholder: String = read(entry.element, kAXPlaceholderValueAttribute) ?? ""
        guard !EditorPolicy.isLocation(entry.control.name), !EditorPolicy.isLocation(placeholder) else { return false }
        if let subrole: String = read(entry.element, kAXSubroleAttribute), subrole == "AXSearchField" { return true }
        let alternate = Control(id: entry.control.id, role: entry.control.role, name: placeholder)
        return intent.permitsDirect(entry.control, host: host, url: url)
            || intent.permitsDirect(alternate, host: host, url: url)
    }

    /// Instagram presents three navigation links inside Create. Re-find
    /// that menu after its animation, since the original AX node can expire.
    private func openMediaMenu(on target: DesktopApp, input: InputGuard,
                               review: @MainActor @Sendable (Control) async throws -> InputGuard) async throws -> InputGuard {
        let until = ContinuousClock.now + .seconds(2)
        repeat {
            try await Task.sleep(for: .milliseconds(90))
            try input.check()
            try requireForeground(target)
            try validateWindow(target)
            guard let window = pinned?.element else { throw DesktopError.window }
            guard let (link, parent, url) = try mediaLink(in: window, target: target, input: input) else { continue }
            try validateWindow(target)
            try requireForeground(target)
            try input.check()
            let consent = try await review(link.control)
            try consent.check()
            try validateWindow(target)
            try requireForeground(target)
            guard let (only, container, address) = try mediaLink(in: window, target: target, input: consent),
                  CFEqual(only.element, link.element), CFEqual(container, parent), address == url else {
                throw DesktopError.stale
            }
            try validateWindow(target)
            try requireForeground(target)
            let destination: URL? = read(link.element, kAXURLAttribute)
            guard destination == url, let fresh = entry(for: link.element, id: link.control.id),
                  fresh.control == link.control, fresh.action == link.action,
                  sameWindow(readElement(link.element, kAXParentAttribute), parent),
                  sameWindow(readElement(link.element, kAXWindowAttribute), window) else { throw DesktopError.stale }
            try consent.check()
            try validate(AXUIElementPerformAction(link.element, kAXPressAction as CFString))
            return consent
        } while .now < until
        throw DesktopError.unsupported("Choose Post in Instagram’s Create menu. No media was selected.")
    }

    private func mediaLink(in window: AXUIElement, target: DesktopApp, input: InputGuard)
            throws -> (Entry, AXUIElement, URL)? {
        guard let root = documentRoot(in: window, app: AXUIElementCreateApplication(target.id)),
              let address: URL = read(root, kAXURLAttribute),
              address.scheme == "https", address.host == "www.instagram.com" else { return nil }
        var queue = [root]
        var index = 0
        var links = [Entry]()
        while index < queue.count && index < 1200 {
            try input.check()
            let node = queue[index]
            index += 1
            let role: String? = read(node, kAXRoleAttribute)
            if role == "AXWebArea" && node != root { continue }
            if role == "AXLink", let candidate = entry(for: node, id: index), candidate.control.enabled {
                links.append(candidate)
            }
            if role != "AXStaticText" && role != "AXImage" {
                queue.append(contentsOf: try checkedChildren(node, remaining: 1200 - queue.count))
            }
        }
        let post = links.filter { ["post", "post post"].contains($0.control.name.lowercased()) }
        guard post.count == 1, let link = post.first, link.action == kAXPressAction,
              let parent = readElement(link.element, kAXParentAttribute),
              links.contains(where: {
                  ["live video", "live video live video"].contains($0.control.name.lowercased()) &&
                  sameWindow(readElement($0.element, kAXParentAttribute), parent)
              }),
              let url: URL = read(link.element, kAXURLAttribute), url.scheme == "https",
              url.host == "www.instagram.com", url.path == "/" || url.path.isEmpty, url.query == nil,
              entry(for: link.element, id: link.control.id)?.control == link.control
        else { return nil }
        return (link, parent, url)
    }

    /// Ask for one more object than fits so truncation cannot be mistaken
    /// for a unique match. A leaf need not implement AXChildren.
    private func checkedChildren(_ item: AXUIElement, remaining: Int) throws -> [AXUIElement] {
        var items: CFArray?
        let status = AXUIElementCopyAttributeValues(item, kAXChildrenAttribute as CFString, 0, remaining + 1, &items)
        if status == .attributeUnsupported || status == .noValue { return [] }
        guard status == .success, let children = items as? [AXUIElement] else { throw DesktopError.stale }
        guard children.count <= remaining else {
            throw DesktopError.unsupported("Too many controls to verify a unique match. Select the intended control manually.")
        }
        return children
    }

    func allChildren(_ item: AXUIElement) -> [AXUIElement] {
        var items: CFArray?
        AXUIElementCopyAttributeValues(item, kAXChildrenAttribute as CFString, 0, 100, &items)
        return items as? [AXUIElement] ?? []
    }
}
