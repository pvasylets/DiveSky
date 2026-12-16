import ApplicationServices
import Foundation

enum AXGeometry {
    static func frame(_ window: AXUIElement) throws -> CGRect {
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
