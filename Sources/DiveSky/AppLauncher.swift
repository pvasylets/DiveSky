import AppKit
import DiveSkyCore

@MainActor
enum AppLauncher {
    static func activate(_ app: DesktopApp, from origin: pid_t?) async throws {
        guard let instance = NSRunningApplication(processIdentifier: app.id), !instance.isTerminated else {
            throw DesktopError.closed
        }
        try Task.checkCancellation()
        let foreground = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if foreground == app.id { return }
        let console = ProcessInfo.processInfo.processIdentifier
        guard let origin, foreground == origin else {
            throw DesktopError.foreground
        }
        if foreground == console { NSApp.yieldActivation(to: instance) }
        guard instance.activate(options: []) else { throw DesktopError.foreground }
        for _ in 0..<30 {
            try Task.checkCancellation()
            let current = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if current == app.id { return }
            if current != foreground { throw DesktopError.foreground }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw DesktopError.foreground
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
            "music": "com.apple.Music", "google chrome": "com.google.Chrome",
            "калькулятор": "com.apple.calculator", "сафари": "com.apple.Safari",
            "файндер": "com.apple.finder", "хром": "com.google.Chrome",
        ]
        let normalized = ControlMatcher.normalize(name)
        let apps = NSWorkspace.shared.runningApplications.compactMap(DesktopApp.init)
        let matching = apps.filter { ControlMatcher.normalize($0.name) == normalized }
        let bundle = supported[normalized] ?? (matching.count == 1 ? matching.first?.bundle : nil)
        let installed = bundle.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        guard let url = installed ?? installedApp(named: normalized) else {
            throw DesktopError.unsupported("Could not identify “\(name)”. Launch it in Finder or choose a running app.")
        }
        try Task.checkCancellation()
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        let instance = try await NSWorkspace.shared.openApplication(at: url, configuration: options)
        try Task.checkCancellation()
        guard let app = DesktopApp(instance) else { throw DesktopError.closed }
        return app
    }

    static func visit(_ address: URL, using selection: DesktopApp?) async throws -> DesktopApp {
        let browsers: Set<String> = ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox",
                                     "com.operasoftware.OperaAir", "com.microsoft.edgemac", "com.brave.Browser",
                                     "company.thebrowser.Browser", "com.operasoftware.Opera"]
        let chosenBrowser = selection.flatMap { browsers.contains($0.bundle) ? $0.bundle : nil }
        let destination = chosenBrowser.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            ?? NSWorkspace.shared.urlForApplication(toOpen: address)
        guard let destination else { throw DesktopError.unsupported("No browser is registered for this address.") }
        try Task.checkCancellation()
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        let instance = try await NSWorkspace.shared.open([address], withApplicationAt: destination, configuration: options)
        try Task.checkCancellation()
        guard let browser = DesktopApp(instance) else { throw DesktopError.closed }
        return browser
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
                guard names.contains(where: { ControlMatcher.normalize($0) == name }),
                      (try? url.resourceValues(forKeys: [.isApplicationKey]).isApplication) == true,
                      url.resolvingSymlinksInPath().deletingLastPathComponent().path == folder.path else { continue }
                matches.insert(url)
            }
        }
        return matches.count == 1 ? matches.first : nil
    }
}
