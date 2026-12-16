import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit
import Vision
import DiveSkyCore

enum WindowReader {
    struct Frame {
        let windowID: CGWindowID
        let bounds: CGRect
        let image: CGImage

        var jpeg: String? {
            NSBitmapImageRep(cgImage: image)
                .representation(using: .jpeg, properties: [.compressionFactor: 0.72])?
                .base64EncodedString()
        }

        func point(x: Int, y: Int) -> CGPoint {
            CGPoint(x: bounds.minX + CGFloat(x) / 1000 * bounds.width,
                    y: bounds.minY + CGFloat(y) / 1000 * bounds.height)
        }

        // A small grayscale neighborhood is enough to detect a changed
        // target without hashing an entire large window.
        func fingerprint(x: Int, y: Int) -> [UInt8]? {
            let u = image.width * x / 1000
            let v = image.height * y / 1000
            let sample = CGRect(x: max(0, u - 16), y: max(0, v - 16), width: 32, height: 32)
                .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let crop = image.cropping(to: sample) else { return nil }
            var buffer = [UInt8](repeating: 0, count: 64)
            let rendered = buffer.withUnsafeMutableBytes { memory -> Bool in
                guard let context = CGContext(data: memory.baseAddress, width: 8, height: 8,
                                              bitsPerComponent: 8, bytesPerRow: 8,
                                              space: CGColorSpaceCreateDeviceGray(),
                                              bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
                context.draw(crop, in: CGRect(x: 0, y: 0, width: 8, height: 8))
                return true
            }
            return rendered ? buffer : nil
        }
    }

    private struct TextBlock {
        let text: String
        let box: CGRect
    }

    static func read(app: DesktopApp, title: String?) async throws -> String {
        let frame = try await capture(app: app, title: title)
        let blocks = try await recognize(frame.image)
        try Task.checkCancellation()
        return String(blocks.map(\.text).joined(separator: "\n").prefix(4000))
    }

    struct TextHit {
        let frame: Frame
        let title: String?
        let x: Int
        let y: Int
    }

    /// Matching never dispatches input. The caller must pass the proposal
    /// through the same review path as a model-suggested point.
    static func locate(text: String, app: DesktopApp, title: String?) async throws -> TextHit {
        let frame = try await capture(app: app, title: title)
        return try await locate(text: text, in: frame, title: title)
    }

    static func locate(text: String, in frame: Frame, title: String?) async throws -> TextHit {
        let blocks = try await recognize(frame.image)
        try Task.checkCancellation()
        let candidates = blocks.enumerated().map {
            Control(id: $0.offset + 1, role: "Recognized text", name: $0.element.text)
        }
        let hit: Control
        switch ControlMatcher.match(text, among: candidates) {
        case .found(let control): hit = control
        case .missing: throw DesktopError.missing(text)
        case .ambiguous(let matches):
            let labels = matches.map(\.name).joined(separator: ", ")
            throw DesktopError.unsupported("More than one text region matched: \(labels). Use the full label.")
        }
        guard ControlMatcher.normalize(text) == ControlMatcher.normalize(hit.name) else {
            throw DesktopError.unsupported("Only part of the text matched. Use the complete visible label.")
        }
        let rect = blocks[hit.id - 1].box
        let x = Int(rect.midX * 1000)
        let y = Int((1 - rect.midY) * 1000)
        return TextHit(frame: frame, title: title, x: x, y: y)
    }

    static func click(x: Int, y: Int, from previous: Frame, app: DesktopApp, title: String?, inputGuard: InputGuard) async throws {
        let current = try await capture(app: app, title: title)
        guard previous.windowID == current.windowID, previous.bounds == current.bounds,
              let original = previous.fingerprint(x: x, y: y),
              let updated = current.fingerprint(x: x, y: y) else { throw DesktopError.stale }
        let delta = zip(original, updated).map { abs(Int($0) - Int($1)) }.reduce(0, +)
        guard delta <= 160 else { throw DesktopError.stale }
        let point = current.point(x: x, y: y)
        try Task.checkCancellation()
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.id else {
            throw DesktopError.foreground
        }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                 kCGNullWindowID) as? [[String: Any]] ?? []
        let top = windows.first { item in
            guard item[kCGWindowLayer as String] as? Int == 0,
                  let rect = windowBounds(item) else { return false }
            return rect.contains(point)
        }
        guard let top,
              top[kCGWindowNumber as String] as? UInt32 == current.windowID,
              windowBounds(top) == current.bounds else { throw DesktopError.stale }
        guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                 mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                               mouseCursorPosition: point, mouseButton: .left) else {
            throw DesktopError.unsupported("Could not create a click event.")
        }
        try inputGuard.check()
        down.postToPid(app.id)
        up.postToPid(app.id)
    }

    private static func windowBounds(_ item: [String: Any]) -> CGRect? {
        guard let bounds = item[kCGWindowBounds as String] as? [String: Any] else { return nil }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary)
    }

    private static func recognize(_ image: CGImage) async throws -> [TextBlock] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.minimumTextHeightFraction = 0.008
        let observations = try await request.perform(on: image)
        return observations.compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string, !text.isEmpty else { return nil }
            return TextBlock(text: text, box: observation.boundingBox.cgRect)
        }
    }

    static func capture(app: DesktopApp, title: String?) async throws -> Frame {
        try Task.checkCancellation()
        guard CGPreflightScreenCaptureAccess() else {
            throw DesktopError.unsupported("Allow Screen Recording for DiveSky, then try the window command again.")
        }
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let eligible = content.windows.filter { $0.owningApplication?.processID == app.id && $0.windowLayer == 0 }
        let exact = eligible.filter { title != nil && $0.title == title }
        let candidates = exact.isEmpty && (title?.isEmpty ?? true) ? eligible : exact
        guard candidates.count == 1, let window = candidates.first else {
            throw DesktopError.unsupported("DiveSky could not uniquely identify the chosen window. Focus it or close similar windows.")
        }
        return try await capture(window: window)
    }

    /// Sample only the previously selected window. This records a pixel
    /// change, which can include unrelated animation in that window.
    static func changeDelay(from baseline: Frame, app: DesktopApp,
                            since end: ContinuousClock.Instant) async -> Double? {
        let clock = ContinuousClock()
        let deadline = clock.now + .milliseconds(800)
        guard let initial = thumbnail(baseline.image) else { return nil }
        while !Task.isCancelled, clock.now < deadline {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.id,
                  let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true),
                  let window = content.windows.first(where: { $0.windowID == baseline.windowID &&
                      $0.owningApplication?.processID == app.id && $0.frame == baseline.bounds }),
                  let current = try? await capture(window: window),
                  let next = thumbnail(current.image) else { return nil }
            let changed = zip(initial, next).lazy.filter { abs(Int($0) - Int($1)) > 18 }.count
            if changed >= 14 { return Timing.milliseconds(clock.now - end) }
            try? await Task.sleep(for: .milliseconds(22))
        }
        return nil
    }

    private static func thumbnail(_ image: CGImage) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: 128 * 80)
        let ok = pixels.withUnsafeMutableBytes { memory -> Bool in
            guard let context = CGContext(data: memory.baseAddress, width: 128, height: 80,
                                          bitsPerComponent: 8, bytesPerRow: 128,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: 128, height: 80))
            return true
        }
        return ok ? pixels : nil
    }

    private static func capture(window: SCWindow) async throws -> Frame {
        let config = SCStreamConfiguration()
        let scale = min(2, 1400 / max(1, max(window.frame.width, window.frame.height)))
        config.width = max(1, Int(window.frame.width * scale))
        config.height = max(1, Int(window.frame.height * scale))
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config
        )
        try Task.checkCancellation()
        return Frame(windowID: window.windowID, bounds: window.frame, image: image)
    }
}

extension WindowReader {
    /// Release the pointer even if the session stops in the middle of a drag.
    static func perform(_ gesture: Gesture, from before: Frame, app: DesktopApp, title: String?, inputGuard: InputGuard) async throws {
        let now = try await capture(app: app, title: title)
        guard before.windowID == now.windowID, before.bounds == now.bounds else { throw DesktopError.stale }
        let start = now.point(x: gesture.x, y: gesture.y)
        let end = now.point(x: gesture.endX, y: gesture.endY)
        for (x, y) in [(gesture.x, gesture.y), (gesture.endX, gesture.endY)] {
            guard let a = before.fingerprint(x: x, y: y), let b = now.fingerprint(x: x, y: y),
                  zip(a, b).reduce(0, { $0 + abs(Int($1.0) - Int($1.1)) }) <= 160 else { throw DesktopError.stale }
        }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                 kCGNullWindowID) as? [[String: Any]] ?? []
        for point in [start, end] {
            let top = windows.first { item in
                item[kCGWindowLayer as String] as? Int == 0 && windowBounds(item)?.contains(point) == true
            }
            guard top?[kCGWindowNumber as String] as? UInt32 == now.windowID else { throw DesktopError.stale }
        }
        try Task.checkCancellation()
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.id else { throw DesktopError.foreground }
        if gesture.kind == .zoom {
            guard let wheel = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1,
                                      wheel1: Int32(gesture.steps), wheel2: 0, wheel3: 0) else { throw DesktopError.stale }
            wheel.location = start
            try inputGuard.check()
            wheel.postToPid(app.id)
            return
        }
        let flags: CGEventFlags = gesture.kind == .rotate ? .maskControl : []
        guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                 mouseCursorPosition: start, mouseButton: .left),
              let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                               mouseCursorPosition: start, mouseButton: .left) else { throw DesktopError.stale }
        down.flags = flags
        up.flags = flags
        let began = ProcessInfo.processInfo.systemUptime
        try inputGuard.check()
        down.postToPid(app.id)
        defer { up.postToPid(app.id) }
        for index in 1...24 {
            try await Task.sleep(for: .milliseconds(16))
            let elapsed = ProcessInfo.processInfo.systemUptime - began
            let inputs: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDown, .scrollWheel]
            guard inputs.allSatisfy({ CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) >= elapsed }),
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == app.id else { throw DesktopError.intervened }
            let t = CGFloat(index) / 24
            let p = CGPoint(x: start.x + t * (end.x - start.x), y: start.y + t * (end.y - start.y))
            guard let drag = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged,
                                     mouseCursorPosition: p, mouseButton: .left) else { throw DesktopError.stale }
            try Task.checkCancellation()
            drag.flags = flags
            drag.postToPid(app.id)
            up.location = p
        }
    }
}
