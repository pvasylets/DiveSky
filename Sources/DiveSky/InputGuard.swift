import AppKit

/// HID time ignores synthetic events posted to another process. Retain the
/// original stamp across awaits, including OCR and app activation.
struct InputGuard: Sendable {
    private let start = timestamp()

    var unchanged: Bool { Self.timestamp() <= start + 0.005 }

    func check() throws {
        try Task.checkCancellation()
        guard unchanged else { throw DesktopError.intervened }
    }

    private static func timestamp() -> TimeInterval {
        let types: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel]
        let newest = types.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }
            .min() ?? 0
        return ProcessInfo.processInfo.systemUptime - newest
    }
}
