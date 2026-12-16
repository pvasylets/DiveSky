import AppKit
import ApplicationServices
import Testing
@testable import DiveSky

/// Draw in memory. Never capture the desktop, send a click or prompt for access.
@Test(.enabled(if: ProcessInfo.processInfo.environment["DIVESKY_TIME_PANEL"] == "1"))
@MainActor func syntheticTextRegions() async throws {
    print("Runner AX trusted", AXIsProcessTrusted(), "screen preflight", CGPreflightScreenCaptureAccess())
    func frame(duplicate: Bool) throws -> WindowReader.Frame {
        let rect = CGRect(x: 0, y: 0, width: 800, height: 420)
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 420,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0))
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        rect.fill()
        for y in duplicate ? [300, 60] : [300] {
            ("Create post" as NSString).draw(at: CGPoint(x: 80, y: CGFloat(y)),
                withAttributes: [.font: NSFont.systemFont(ofSize: 44), .foregroundColor: NSColor.black])
        }
        return WindowReader.Frame(windowID: 0, bounds: rect, image: try #require(rep.cgImage))
    }
    let single = try frame(duplicate: false)
    let hit = try await WindowReader.locate(text: "Create post", in: single, title: nil)
    #expect((150...370).contains(hit.x) && (100...340).contains(hit.y))
    do {
        _ = try await WindowReader.locate(text: "Create", in: single, title: nil)
        Issue.record("Partial OCR label resolved")
    } catch DesktopError.unsupported(let reason) {
        #expect(reason.contains("part of the text"))
    } catch DesktopError.missing { }
    let pair = try frame(duplicate: true)
    do {
        _ = try await WindowReader.locate(text: "Create post", in: pair, title: nil)
        Issue.record("Duplicate OCR label resolved")
    } catch DesktopError.unsupported(let reason) {
        #expect(reason.contains("More than one"))
    }
}
