import CoreGraphics
import DiveSkyCore

extension Navigation {
    func shortcut(in bundle: String) throws -> (CGKeyCode, CGEventFlags) {
        guard requiredBundle == nil || requiredBundle == bundle else {
            throw DesktopError.unsupported("Select the matching application before using this shortcut.")
        }
        switch self {
        case .top: return (115, [])
        case .bottom: return (119, [])
        case .find: return (3, .maskCommand)
        case .nextTab: return (48, .maskControl)
        case .previousTab: return (48, [.maskControl, .maskShift])
        case .forward: return (30, .maskCommand)
        case .today: return (17, .maskCommand)
        case .day: return (18, .maskCommand)
        case .week: return (19, .maskCommand)
        case .month: return (20, .maskCommand)
        case .nextPeriod: return (124, .maskCommand)
        case .previousPeriod: return (123, .maskCommand)
        case .musicSearch: return (40, .maskCommand)
        case .musicHome: return (4, [.maskAlternate, .maskShift])
        }
    }
}
