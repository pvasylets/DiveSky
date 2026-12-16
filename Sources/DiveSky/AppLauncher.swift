import AppKit
import DiveSkyCore

@MainActor
enum AppLauncher {
    nonisolated static let browsers = SiteNavigation.browsers

    /// The console can become frontmost just after Return is received.
    /// Only the first dispatch (or a fresh approval) may transfer focus.
    static func canActivate(foreground: pid_t?, origin: pid_t?, console: pid_t, target: pid_t) -> Bool {
        if foreground == target { return true }
        guard let origin else { return false }
        return foreground == console || foreground == origin
    }

    static func activate(_ app: DesktopApp, from origin: pid_t?) async throws {
        guard let instance = NSRunningApplication(processIdentifier: app.id), !instance.isTerminated else {
            throw DesktopError.closed
        }
        try Task.checkCancellation()
        let foreground = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if foreground == app.id { return }
        let console = ProcessInfo.processInfo.processIdentifier
        guard canActivate(foreground: foreground, origin: origin, console: console, target: app.id) else {
            throw DesktopError.unsupported("The active app changed before switching to the target. Run the command again.")
        }
        if foreground == console { NSApp.yieldActivation(to: instance) }
        guard instance.activate(options: []) else {
            throw DesktopError.unsupported("macOS declined activation. Bring the target to the front and retry.")
        }
        for _ in 0..<30 {
            try Task.checkCancellation()
            let current = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if current == app.id { return }
            if let current, current != foreground {
                throw DesktopError.unsupported("Another app became active during the switch. No further input was sent.")
            }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw DesktopError.unsupported("Timed out waiting for the target to become active. Bring it to the front and retry.")
    }

    static func open(_ name: String) async throws -> DesktopApp {
        let supported = [
            "spotify": "com.spotify.client", "спотифай": "com.spotify.client",
            "опера": "com.operasoftware.OperaAir", "opera air": "com.operasoftware.OperaAir",
            "заметки": "com.apple.Notes", "напоминания": "com.apple.reminders",
            "finder": "com.apple.finder", "textedit": "com.apple.TextEdit", "text edit": "com.apple.TextEdit",
            "preview": "com.apple.Preview", "calculator": "com.apple.calculator",
            "safari": "com.apple.Safari", "notes": "com.apple.Notes",
            "calendar": "com.apple.iCal", "mail": "com.apple.mail", "maps": "com.apple.Maps",
            "календарь": "com.apple.iCal", "почта": "com.apple.mail", "карты": "com.apple.Maps", "reminders": "com.apple.reminders",
            "music": "com.apple.Music", "chrome": "com.google.Chrome", "google chrome": "com.google.Chrome",
            "калькулятор": "com.apple.calculator", "сафари": "com.apple.Safari",
            "файндер": "com.apple.finder", "хром": "com.google.Chrome",
        ]
        let normalized = name.lowercased()
        let apps = NSWorkspace.shared.runningApplications.compactMap(DesktopApp.init)
        let matching = apps.filter { $0.name.lowercased() == normalized }
        let defaultBrowser = ["web browser", "browser", "default browser", "default web browser"].contains(normalized)
        let browser = defaultBrowser ? URL(string: "https://example.com").flatMap {
            NSWorkspace.shared.urlForApplication(toOpen: $0)
        } : nil
        let bundle = supported[normalized] ?? (matching.count == 1 ? matching.first?.bundle : nil)
        let installed = bundle.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        guard let url = browser ?? installed ?? installedApp(named: normalized) else {
            throw DesktopError.unsupported("Could not identify “\(name)”. Launch it in Finder or choose a running app.")
        }
        try Task.checkCancellation()
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        let instance = try await NSWorkspace.shared.openApplication(at: url, configuration: options)
        try Task.checkCancellation()
        return try await resolve(instance)
    }

    static func visit(_ address: URL, using selection: DesktopApp?) async throws -> DesktopApp {
        let chosenBrowser = selection.flatMap { browsers.contains($0.bundle) ? $0.bundle : nil }
        let destination = chosenBrowser.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            ?? NSWorkspace.shared.urlForApplication(toOpen: address)
        guard let destination else { throw DesktopError.unsupported("No browser is registered for this address.") }
        try Task.checkCancellation()
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        let instance = try await NSWorkspace.shared.open([address], withApplicationAt: destination, configuration: options)
        try Task.checkCancellation()
        return try await resolve(instance)
    }

    /// Launch Services can return before Electron has published a name.
    private static func resolve(_ instance: NSRunningApplication) async throws -> DesktopApp {
        let deadline = ContinuousClock.now + .seconds(2)
        repeat {
            try Task.checkCancellation()
            guard !instance.isTerminated else { throw DesktopError.closed }
            if let app = DesktopApp(instance) { return app }
            try await Task.sleep(for: .milliseconds(50))
        } while ContinuousClock.now < deadline
        throw DesktopError.closed
    }

    /// Match installed applications by their complete display or file name.
    /// Input is never interpreted as a path or a shell command.
    private static func installedApp(named name: String) -> URL? {
        let manager = FileManager.default
        let directories = ["/Applications", "/System/Applications", "/System/Applications/Utilities"]
        var matches: Set<URL> = []
        for path in directories {
            let folder = URL(fileURLWithPath: path, isDirectory: true)
            let urls = try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isApplicationKey],
                                                        options: .skipsHiddenFiles)
            for url in urls ?? [] where url.pathExtension == "app" {
                let names = [url.deletingPathExtension().lastPathComponent, manager.displayName(atPath: url.path)]
                guard names.contains(where: { $0.lowercased() == name }),
                      (try? url.resourceValues(forKeys: [.isApplicationKey]).isApplication) == true,
                      url.resolvingSymlinksInPath().deletingLastPathComponent().path == folder.path else { continue }
                matches.insert(url)
            }
        }
        return matches.count == 1 ? matches.first : nil
    }
}
