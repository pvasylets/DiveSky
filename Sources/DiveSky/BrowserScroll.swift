import ApplicationServices
import DiveSkyCore
import Foundation

/// Page Down applies to the focused element. A wheel event over the
/// viewport also works when the feed is a nested scrolling container.
enum BrowserScroll {
    case page(Action.Direction)
    case top

    init?(_ action: Action) {
        switch action {
        case .scroll(let direction): self = .page(direction)
        case .navigate(.top): self = .top
        default: return nil
        }
    }

    func pixels(height: CGFloat) -> Int32 {
        switch self {
        case .top: return 30_000
        case .page(let direction):
            let amount = Int32(max(80, min(1200, height * 0.65)))
            return direction == .up ? amount : -amount
        }
    }

    func event(window: AXUIElement) throws -> CGEvent {
        let bounds = try Self.frame(window)
        let point = CGPoint(x: bounds.midX, y: bounds.minY + bounds.height * 0.72)
        var hit: AXUIElement?
        var owner: CFTypeRef?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y),
                                                &hit) == .success, let hit,
              CFEqual(hit, window) ||
                (AXUIElementCopyAttributeValue(hit, kAXWindowAttribute as CFString, &owner) == .success &&
                 owner.map { CFEqual($0, window) } == true) else {
            throw DesktopError.unsupported("The scrolling area is covered. Bring the browser window to the front.")
        }
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                  wheel1: pixels(height: bounds.height), wheel2: 0, wheel3: 0)
        else { throw DesktopError.unsupported("Could not create a scroll event.") }
        event.location = point
        event.flags = []
        return event
    }

    private static func frame(_ window: AXUIElement) throws -> CGRect {
        func attribute(_ name: String) throws -> AXValue {
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(window, name as CFString, &raw) == .success,
                  let raw, CFGetTypeID(raw) == AXValueGetTypeID() else { throw DesktopError.window }
            return raw as! AXValue
        }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(try attribute(kAXPositionAttribute), .cgPoint, &origin),
              AXValueGetValue(try attribute(kAXSizeAttribute), .cgSize, &size),
              size.width > 0, size.height > 0 else { throw DesktopError.window }
        return CGRect(origin: origin, size: size)
    }
}
