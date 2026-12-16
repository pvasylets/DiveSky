import CoreGraphics
import DiveSkyCore

extension Shortcut {
    func event(in bundle: String) throws -> (CGKeyCode, CGEventFlags) {
        if browserOnly && !AppLauncher.browsers.contains(bundle) {
            throw DesktopError.unsupported("Select a supported browser for this command.")
        }
        let cmd = CGEventFlags.maskCommand
        let shift: CGEventFlags = [cmd, .maskShift]
        switch self {
        case .newTab: return (17, cmd)
        case .reopenTab: return (17, shift)
        case .reload: return (15, cmd)
        case .address: return (37, cmd)
        case .bookmark: return (2, cmd)
        case .zoomIn: return (24, cmd)
        case .zoomOut: return (27, cmd)
        case .actualSize: return (29, cmd)
        case .nextMatch: return (5, cmd)
        case .previousMatch: return (5, shift)
        case .selectAll: return (0, cmd)
        case .copy: return (8, cmd)
        case .paste: return (9, cmd)
        case .cut: return (7, cmd)
        case .undo: return (6, cmd)
        case .redo: return (6, shift)
        case .save: return (1, cmd)
        case .print: return (35, cmd)
        case .bold: return (11, cmd)
        case .italic: return (34, cmd)
        case .underline: return (32, cmd)
        case .lineStart: return (123, cmd)
        case .lineEnd: return (124, cmd)
        case .previousWord: return (123, .maskAlternate)
        case .nextWord: return (124, .maskAlternate)
        case .selectLeft: return (123, .maskShift)
        case .selectRight: return (124, .maskShift)
        case .previousField: return (48, .maskShift)
        case .preferences: return (43, cmd)
        case .hide: return (4, cmd)
        case .minimize: return (46, cmd)
        case .fullScreen: return (3, [cmd, .maskControl])
        }
    }
}
