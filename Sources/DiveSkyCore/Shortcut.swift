/// A closed set of operations. No arbitrary key chords or shell strings.
public enum Shortcut: String, Sendable, CaseIterable {
    case newTab = "New tab"
    case reopenTab = "Reopen tab"
    case reload = "Reload page"
    case address = "Focus address bar"
    case bookmark = "Bookmark page"
    case zoomIn = "Zoom in"
    case zoomOut = "Zoom out"
    case actualSize = "Reset zoom"
    case nextMatch = "Next match"
    case previousMatch = "Previous match"
    case selectAll = "Select all"
    case copy = "Copy"
    case paste = "Paste"
    case cut = "Cut"
    case undo = "Undo"
    case redo = "Redo"
    case save = "Save"
    case print = "Print"
    case bold = "Bold"
    case italic = "Italic"
    case underline = "Underline"
    case lineStart = "Start of line"
    case lineEnd = "End of line"
    case previousWord = "Previous word"
    case nextWord = "Next word"
    case selectLeft = "Select left"
    case selectRight = "Select right"
    case previousField = "Previous field"
    case preferences = "Open settings"
    case hide = "Hide app"
    case minimize = "Minimize window"
    case fullScreen = "Toggle full screen"

    public var browserOnly: Bool {
        switch self {
        case .newTab, .reopenTab, .reload, .address, .bookmark,
             .zoomIn, .zoomOut, .actualSize: true
        default: false
        }
    }

    public var review: Bool {
        switch self {
        case .selectAll, .nextMatch, .previousMatch, .lineStart, .lineEnd, .nextWord, .previousWord,
             .selectLeft, .selectRight, .previousField, .newTab, .address, .zoomIn, .zoomOut, .actualSize:
            false
        default: true
        }
    }
}

public enum ScrollAmount: Equatable, Sendable {
    case small, half, pixels(Int)

    public var label: String {
        switch self {
        case .small: "a little"
        case .half: "half a page"
        case .pixels(let count): "\(count) px"
        }
    }
}
