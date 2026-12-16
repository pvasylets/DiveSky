import ApplicationServices
import DiveSkyCore
import Foundation

/// Page Down applies to the focused element. A wheel event over the
/// viewport also works when the feed is a nested scrolling container.
enum BrowserScroll {
    case page(Action.Direction)
    case measured(Action.Direction, ScrollAmount)
    case top

    init?(_ action: Action) {
        switch action {
        case .scroll(let direction): self = .page(direction)
        case .scrollBy(let direction, let amount): self = .measured(direction, amount)
        case .navigate(.top): self = .top
        default: return nil
        }
    }

    var isMeasured: Bool {
        if case .measured = self { return true }
        return false
    }

    func pixels(height: CGFloat) -> Int32 {
        switch self {
        case .top: return 30_000
        case .measured(let direction, let amount):
            let magnitude: Int32
            switch amount {
            case .pixels(let pixels): magnitude = Int32(min(3000, max(1, pixels)))
            case .small: magnitude = Int32(max(40, min(240, height * 0.18)))
            case .half: magnitude = Int32(max(40, min(1500, height / 2)))
            }
            return direction == .up ? magnitude : -magnitude
        case .page(let direction):
            let amount = Int32(max(80, min(1200, height * 0.65)))
            return direction == .up ? amount : -amount
        }
    }

    func event(window: AXUIElement) throws -> CGEvent {
        let bounds = try AXGeometry.frame(window)
        let point = CGPoint(x: bounds.midX, y: bounds.minY + bounds.height * 0.72)
        var hit: AXUIElement?
        var owner: CFTypeRef?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y),
                                                &hit) == .success, let hit,
              CFEqual(hit, window) ||
                (AXUIElementCopyAttributeValue(hit, kAXWindowAttribute as CFString, &owner) == .success &&
                 owner.map { CFEqual($0, window) } == true) else {
            throw DesktopError.unsupported("The scrolling area is covered. Bring the target window to the front.")
        }
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                  wheel1: pixels(height: bounds.height), wheel2: 0, wheel3: 0)
        else { throw DesktopError.unsupported("Could not create a scroll event.") }
        event.location = point
        event.flags = []
        return event
    }
}
