/// A small grammar of complete, ordered phrases. Each argument is one
/// slot. Alternatives can be multiword. An empty alternative is optional.
/// Index only the possible first words, never the Cartesian product.
enum EnglishPatterns {
    private struct Rule: Sendable {
        let action: Action
        let slots: [[[Substring]]]

        init(_ action: Action, _ forms: String...) {
            self.action = action
            slots = forms.map { slot in
                slot.split(separator: "|", omittingEmptySubsequences: false).map { $0.split(separator: " ") }
            }
        }

        func matches(_ input: ArraySlice<Substring>, at i: Int = 0) -> Bool {
            guard i < slots.count else { return input.isEmpty }
            for form in slots[i] where input.starts(with: form) {
                if matches(input.dropFirst(form.count), at: i + 1) { return true }
            }
            return false
        }
    }

    private static let article = "|a|the|this|my|the current"
    private static let select = "select|highlight|mark"
    private static let move = "go to|move over to|switch over to|jump to|take me to|get me to|move to|move the cursor to|move my cursor to|put the cursor at|place the cursor at|navigate to|switch to|head to|bring me to"
    private static let show = "show|show me|display|list|list out|let me see|pull up|bring up"
    private static let create = "open|open up|create|make|start|give me|bring up"
    private static let tab = "tab|browser tab"
    private static let page = "tab|webpage|web page|page|browser tab|website"
    private static let selected = "selection|highlighted text|selected text|selected part|highlighted part|selected content"
    private static let app = "application|app|program"
    private static let address = "address bar|url bar|location bar|address field|url field|web address"
    private static let line = "line|line of text"
    private static let rules: [Rule] = [
        Rule(.scroll(.down), "can i see|could i see|may i see", "|a few|some", "more",
             "posts|items|results|articles|stories|comments|updates|entries|photos|pictures|videos"),
        Rule(.navigate(.bottom), "scroll|go", "|right|straight|all the way", "down to", "the bottom|the end", "|of the page"),
        Rule(.navigate(.top), "scroll|go", "|right|straight|all the way", "up to", "the top|the beginning", "|of the page"),
        Rule(.shortcut(.newTab), "could i get|can i get|may i have", "a|another", "new|fresh|blank|empty", tab),
        Rule(.shortcut(.newTab), "get|start", "a|another", "new|fresh|blank|empty", tab, "going|open"),
        Rule(.shortcut(.newTab), create, "a|another|one|one more|", "new|fresh|blank|empty", tab),
        Rule(.shortcut(.newTab), create, "another|one more", tab),
        Rule(.shortcut(.reopenTab), "restore|reopen|bring back|get back|recover|open again", article,
             "last|last closed|recently closed|most recently closed|closed|previously closed", tab),
        Rule(.shortcut(.reopenTab), "restore|reopen|bring back|get back", "the|that", tab,
             "i closed|i just closed|i closed by mistake|i accidentally closed"),
        Rule(.key(.closeTab), "close|shut", "the", tab, "i'm looking at|i am looking at|i have open|i'm in|i am in"),
        Rule(.key(.closeTab), "close|shut|close out of", "the|this|my|the current|the active", tab),
        Rule(.shortcut(.reload), "give", "this|the|the current", page, "a refresh|a reload"),
        Rule(.shortcut(.reload), "reload|refresh|refresh the contents of|reload the contents of", article, page),
        Rule(.shortcut(.reload), "reload|refresh", "the|this", page, "i'm looking at|i'm on|i am on|i have open|i'm in|i am in"),
        Rule(.shortcut(.bookmark), "bookmark|add a bookmark for|save a bookmark for", article, page),
        Rule(.shortcut(.bookmark), "add|save", "this|the current", page, "to bookmarks|to my bookmarks|as a bookmark"),
        Rule(.shortcut(.address), move, article, address),
        Rule(.shortcut(.address), "focus|focus on|select|highlight|activate|click in|put the cursor in|put my cursor in|move the cursor to|move my cursor to", article, address),
        Rule(.navigate(.nextTab), move, "the|my|", "next|following", tab),
        Rule(.navigate(.previousTab), move, "the|my|", "previous|preceding", tab),
        Rule(.navigate(.nextTab), "move|switch|go|jump", "one|a", tab, "right|to the right|over to the right"),
        Rule(.navigate(.previousTab), "move|switch|go|jump", "one|a", tab, "left|to the left|over to the left"),
        Rule(.key(.goBack), "go|get|navigate|move|take me|bring me", "back to", "the|",
             "previous|last", "screen|page|view", "|of the app|in this app|in the app"),
        Rule(.key(.goBack), "go|navigate|take me|bring me|move", "back", "one page|by one page|a page|in history|in the browser|to the previous page"),
        Rule(.navigate(.forward), "go|navigate|take me|bring me|move", "forward", "one page|by one page|a page|in history|in the browser|to the next page"),
        Rule(.key(.goBack), move, "the|my", "previous page|last page i visited"),
        Rule(.navigate(.find), "open|activate|focus|show|bring up", article, "find bar|find dialog|page search|find in page|search bar"),
        Rule(.navigate(.find), "find|search|look for text", "in|on|within", "this|the|the current", "page|document|window"),
        Rule(.key(.escape), "dismiss|close|exit|hide", article, "search|find bar|find dialog|search bar"),
        Rule(.shortcut(.nextMatch), move, "the|", "next|following", "match|search match|search result|occurrence"),
        Rule(.shortcut(.previousMatch), move, "the|", "previous|preceding", "match|search match|search result|occurrence"),
        Rule(.shortcut(.zoomIn), "zoom in|increase the zoom|zoom in on this page", "|a little|a little bit|a bit|just a bit|just a little|just a little bit|slightly|a step|one step|one notch|one level"),
        Rule(.shortcut(.zoomOut), "zoom out|decrease the zoom|zoom out of this page", "|a little|a little bit|a bit|just a bit|just a little|just a little bit|slightly|a step|one step|one notch|one level"),
        Rule(.shortcut(.zoomIn), "make", "it|this|the text|the page|everything|this page", "|a bit|slightly|a little", "bigger|larger"),
        Rule(.shortcut(.zoomOut), "make", "it|this|the text|the page|everything|this page", "|a bit|slightly|a little", "smaller"),
        Rule(.shortcut(.actualSize), "put|set|change", "the zoom|the zoom level|the page zoom", "back to|to", "normal|100%|100 percent|its original size"),
        Rule(.shortcut(.actualSize), "reset|restore|reset the|restore the", "page zoom|zoom level|zoom|original size|default zoom"),
        Rule(.shortcut(.actualSize), "return to|go back to|zoom to|reset zoom to", "actual size|normal size|100%|100 percent|one hundred percent"),
        Rule(.shortcut(.selectAll), select, "all|all the|all of the|all of this|all of that|the entire|the whole", "text|content|document|page"),
        Rule(.shortcut(.selectAll), select, "the whole thing|the entire thing"),
        Rule(.shortcut(.selectAll), select, "everything|all text|all the text|all", "here|in this window|on this page|in this document|in the field|in this field"),
        Rule(.shortcut(.copy), "copy|copy over", article, selected, "|to the clipboard|to my clipboard"),
        Rule(.shortcut(.copy), "copy", "it|this|that|what i selected|what i highlighted|what i've selected|what i've highlighted|what i just highlighted|what i just selected|what's selected|what's highlighted",
             "|to my clipboard|to the clipboard"),
        Rule(.shortcut(.cut), "cut|cut out", article, selected),
        Rule(.shortcut(.paste), "paste|paste in", "it|that|this|the clipboard|from my clipboard|from the clipboard|what i copied|what i just copied|what i have copied|what i've copied|what's on my clipboard",
             "|here|in here|right here|at the cursor|into this field"),
        Rule(.shortcut(.undo), "undo|revert|reverse|take back|roll back", "my|the|my last|the last|the most recent|that last|that", "edit|action|change|thing i did"),
        Rule(.shortcut(.redo), "redo|reapply", "what i just undid|what i undid|that last thing"),
        Rule(.shortcut(.redo), "redo|reapply", "my|the|my last|the last|the most recent|that last|that", "edit|action|change"),
        Rule(.shortcut(.save), "save", article, "document|file|changes|work"),
        Rule(.shortcut(.print), "print|open the print dialog for", article, "document|page|file|webpage"),
        Rule(.shortcut(.bold), "make", "this|it|that|the selection|the selected text|the highlighted text", "bold|boldface"),
        Rule(.shortcut(.italic), "make", "this|it|that|the selection|the selected text|the highlighted text", "italic|italics|italicized"),
        Rule(.shortcut(.underline), "underline|add an underline to", "it|this|that|the selection|the selected text|the highlighted text"),
        Rule(.shortcut(.lineStart), move, "the|", "start|beginning", "of", article, line),
        Rule(.shortcut(.lineEnd), move, "the|", "end", "of", article, line),
        Rule(.shortcut(.previousWord), "move|go|jump|move the cursor", "a word|one word", "left|to the left|back|backward"),
        Rule(.shortcut(.nextWord), "move|go|jump|move the cursor", "a word|one word", "right|to the right|forward"),
        Rule(.shortcut(.selectLeft), select, "one|the|a", "letter|character", "to the left|on the left"),
        Rule(.shortcut(.selectRight), select, "one|the|a", "letter|character", "to the right|on the right"),
        Rule(.shortcut(.previousField), move, "the|", "previous|preceding", "field|input|text field"),
        Rule(.key(.tab), move, "the|", "next|following", "field|input|text field"),
        Rule(.key(.newDocument), create, "a|another|", "new|fresh|blank|empty", "document|file"),
        Rule(.shortcut(.preferences), "open|show|bring up|go to", "this app's|the app's|application|the application|app", "preferences|settings"),
        Rule(.shortcut(.hide), "hide", "this|the|the current|the active", app),
        Rule(.shortcut(.minimize), "minimize|minimise|miniaturize", "the|the active|the current|this|my", "window"),
        Rule(.shortcut(.fullScreen), "toggle|switch in and out of", "full screen|fullscreen|full screen mode|fullscreen mode"),
        Rule(.inspect, show, "|all|the|all the|the available|the visible|the clickable",
             "controls|buttons|interactive elements|clickable elements|links", "|here|in this window|on screen|on this page|on the screen"),
        Rule(.inspect, "what|which", "buttons|links|controls|interactive elements", "can i click|are available|can i use|do i have|are visible|are there", "|here|on this page|in this window|on screen"),
        Rule(.inspect, "what can i click|what can i click on|tell me what i can click on|show me what i can click|show me what i can click on|show me what's clickable", "|here|on this page|in this window|on screen"),
        Rule(.readWindow, "read|read out|read back|read me|read out loud", "the text|the visible text|the words|what's|what is",
             "here|in this window|on screen|on this page|on the screen|on my screen|in the current window")
    ]

    private static let index: [Substring: [Rule]] = {
        var index: [Substring: [Rule]] = [:]
        for rule in rules {
            for first in Set(rule.slots[0].compactMap(\.first)) { index[first, default: []].append(rule) }
        }
        return index
    }()

    static func match(_ phrase: String) -> Action? {
        let words = phrase.split(separator: " ")
        guard let first = words.first, let candidates = index[first], words.count <= 20 else { return nil }
        var result: Action?
        for rule in candidates where rule.matches(words[...]) {
            if let result, result != rule.action { return nil }
            result = rule.action
        }
        return result
    }
}
