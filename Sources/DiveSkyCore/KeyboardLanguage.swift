import Foundation

/// A keyboard request must consume the entire phrase. No user-supplied key
/// codes reach the event layer, including for spoken modifier sequences.
enum KeyboardLanguage {
    private static let operations: [String: Shortcut] = CommandLanguage.aliases([
        (.newTab, "new tab|open new tab|open a tab|open a new tab|open a fresh tab|create a new tab|новая вкладка|новую вкладку|создай новую вкладку|открой новую вкладку|открой вкладку|nowa karta|otwórz nową kartę|otwórz nową zakładkę"),
        (.reopenTab, "reopen tab|reopen closed tab|restore the last tab|reopen the last closed tab|верни вкладку|восстанови вкладку|открой закрытую вкладку|przywróć kartę|otwórz zamkniętą kartę"),
        (.reload, "reload|refresh|refresh page|refresh this page|reload this page|reload page|refresh the page|reload the page|refresh tab|обнови|обнови страницу|перезагрузи страницу|обнови вкладку|odśwież|odśwież stronę|przeładuj stronę"),
        (.address, "address bar|focus the address bar|take me to the address bar|go to the address bar|select the url|select the address bar|focus address bar|адресная строка|перейди к адресной строке|выдели адрес|в адресную строку|перейди в адресную строку|przejdź do paska adresu|pasek adresu|zaznacz adres"),
        (.bookmark, "bookmark this page|add a bookmark|bookmark this|добавь в закладки|добавь закладку|dodaj zakładkę"),
        (.zoomIn, "zoom in|zoom in a bit|zoom in a notch|increase zoom|увеличь масштаб|приблизь|приблизь страницу|przybliż|powiększ"),
        (.zoomOut, "zoom out|zoom out a bit|zoom out a notch|decrease zoom|уменьши масштаб|отдали|отдали страницу|oddal|pomniejsz"),
        (.actualSize, "actual size|reset zoom|reset the zoom|zoom to fit actual size|верни масштаб|масштаб по умолчанию|сбрось масштаб|resetuj powiększenie|przywróć rozmiar"),
        (.nextMatch, "find next|next match|next result|следующее совпадение|следующий результат|найди дальше|znajdź następne|następny wynik"),
        (.previousMatch, "find previous|previous match|previous result|предыдущее совпадение|предыдущий результат|poprzedni wynik"),
        (.selectAll, "select all|select everything|select everything here|select everything on the page|select everything on this page|select all text|select the whole text|highlight everything|выдели все|выделить все|выбери все|выдели весь текст|zaznacz wszystko|zaznacz cały tekst"),
        (.copy, "copy|copy that|copy selection|copy the selection|copy this|copy selected text|copy the selected text|скопируй|скопировать|скопируй это|скопируй выделенное|скопируй выделенный текст|skopiuj|kopiuj|skopiuj zaznaczenie"),
        (.paste, "paste|paste here|paste right here|paste it|paste from clipboard|paste the clipboard|вставь|вставь сюда|вставь из буфера|вставь из буфера обмена|wklej|wklej tutaj|wklej ze schowka"),
        (.cut, "cut|cut selection|cut the selection|вырежи|вырежи выделенное|wytnij|wytnij zaznaczenie"),
        (.undo, "undo|undo that|undo last action|undo my last edit|undo the last change|отмени действие|отмени последнее действие|отмени последнюю правку|верни как было|cofnij|cofnij ostatnią zmianę"),
        (.redo, "redo|redo that|redo last action|верни отмененное|повтори последнее действие|ponów|ponów zmianę"),
        (.save, "save|save file|save this file|save the document|save document|сохрани|сохрани документ|сохрани файл|zapisz|zapisz dokument|zapisz plik"),
        (.print, "print|print page|print this page|print this document|печать|распечатай страницу|распечатай документ|drukuj|wydrukuj stronę"),
        (.bold, "bold|make it bold|make this bold|toggle bold|сделай жирным|жирный шрифт|pogrub|pogrubienie"),
        (.italic, "italic|italicize|make it italic|toggle italic|сделай курсивом|курсив|kursywa"),
        (.underline, "underline|underline this|underline the selection|подчеркни|подчеркни текст|podkreśl"),
        (.lineStart, "start of line|go to the beginning of the line|move to the start of the line|в начало строки|перейди в начало строки|początek wiersza"),
        (.lineEnd, "end of line|go to the end of the line|move to the end of the line|в конец строки|перейди в конец строки|koniec wiersza"),
        (.nextWord, "next word|move one word right|следующее слово|на слово вправо|następne słowo"),
        (.previousWord, "previous word|move one word left|предыдущее слово|на слово влево|poprzednie słowo"),
        (.selectLeft, "select left|выдели символ слева|zaznacz w lewo"),
        (.selectRight, "select right|выдели символ справа|zaznacz w prawo"),
        (.previousField, "previous field|предыдущее поле|poprzednie pole"),
        (.preferences, "open preferences|app preferences|open app settings|открой настройки приложения|ustawienia aplikacji"),
        (.hide, "hide app|hide this app|скрой приложение|скрой окно|ukryj aplikację"),
        (.minimize, "minimize|miniaturize|please minimize|miniaturise|miniaturize window|minimise window|minimize this window|minimize window|сверни окно|сверни приложение|zminimalizuj okno"),
        (.fullScreen, "toggle full screen|toggle fullscreen|полноэкранный режим|переключи полноэкранный режим|przełącz pełny ekran")
    ])

    private static let chords: [String: Action] = [
        "cmd a": .shortcut(.selectAll), "cmd c": .shortcut(.copy), "cmd v": .shortcut(.paste),
        "cmd x": .shortcut(.cut), "cmd z": .shortcut(.undo), "cmd shift z": .shortcut(.redo),
        "cmd b": .shortcut(.bold), "cmd i": .shortcut(.italic), "cmd u": .shortcut(.underline),
        "cmd p": .shortcut(.print), "cmd s": .shortcut(.save), "cmd f": .navigate(.find),
        "cmd g": .shortcut(.nextMatch), "cmd shift g": .shortcut(.previousMatch),
        "cmd t": .shortcut(.newTab), "cmd shift t": .shortcut(.reopenTab),
        "cmd l": .shortcut(.address), "cmd r": .shortcut(.reload), "cmd d": .shortcut(.bookmark),
        "cmd n": .key(.newDocument), "cmd w": .key(.closeTab), "cmd m": .shortcut(.minimize),
        "cmd h": .shortcut(.hide), "cmd 0": .shortcut(.actualSize),
        "cmd plus": .shortcut(.zoomIn), "cmd minus": .shortcut(.zoomOut),
        "cmd left": .shortcut(.lineStart), "cmd right": .shortcut(.lineEnd),
        "option left": .shortcut(.previousWord), "option right": .shortcut(.nextWord),
        "shift left": .shortcut(.selectLeft), "shift right": .shortcut(.selectRight),
        "ctrl tab": .navigate(.nextTab), "ctrl shift tab": .navigate(.previousTab),
        "shift tab": .shortcut(.previousField), "cmd ctrl f": .shortcut(.fullScreen)
    ]

    private static let keys: [String: Action.Key] = CommandLanguage.aliases([
        (.enter, "return|enter|ввод|энтер|ентер|возврат|ret"),
        (.escape, "esc|escape|эскейп|ескейп|эскейп клавишу"),
        (.tab, "tab|таб|табы|табуляция|tabulator"),
        (.space, "space|space bar|spacebar|пробел|spacja|spację"),
        (.up, "up|вверх|w górę"), (.down, "down|вниз|w dół"),
        (.left, "left|влево|w lewo"), (.right, "right|вправо|w prawo")
    ])
    private static let modifiers: [String: String] = CommandLanguage.aliases([
        ("cmd", "command|команд|комманд|команда|cmd|команду"),
        ("ctrl", "control|ctrl|контрол|контроль"), ("shift", "shift|шифт"),
        ("option", "option|alt|альт|опшн")
    ])
    private static let press = WholePhrase(#"(?:press|hit|push|нажми|нажать|зажми|nacisnij|wcisnij)(?: the| на)?(?: key| клавишу| сочетание| klawisz)? (.+?)(?: key)?"#)
    private static let arrow = WholePhrase(#"(?:tap|hit|press|push) (?:the )?(up|down|left|right) arrow(?: key)?"#)
    private static let prefixed = WholePhrase(#"(?:(?:keyboard )?shortcut|сочетание клавиш|skrot) (.+)"#)

    static func looksLikeChord(_ words: String) -> Bool {
        let input = press.capture(words) ?? words
        guard let first = input.split(whereSeparator: { $0 == " " || $0 == "+" }).first else { return false }
        return words.hasPrefix("нажми клавишу ") || modifiers[String(first)] != nil || prefixed.match(words) != nil ||
            input.contains(where: { "⌘⇧⌥⌃".contains($0) }) || input.hasPrefix("клавишу ")
    }

    static func parse(_ words: String) -> Action? {
        guard words.utf8.count <= 256 else { return nil }
        if let command = operations[words] { return .shortcut(command) }
        if let direction = arrow.capture(words), let key = keys[direction] { return .key(key) }
        let key = press.capture(words) ?? prefixed.capture(words)
        if let key, let value = keys[key] { return .key(value) }
        var input = key ?? words
        guard input.count <= 90 else { return nil }
        if input.hasSuffix("++") { input = String(input.dropLast()) + "plus" }
        if input.hasSuffix("+-") { input = String(input.dropLast()) + "minus" }
        input = input.replacingOccurrences(of: "⌘", with: "cmd ")
            .replacingOccurrences(of: "⇧", with: "shift ").replacingOccurrences(of: "⌥", with: "option ")
            .replacingOccurrences(of: "⌃", with: "ctrl ").replacingOccurrences(of: "+", with: " ")
        var parts = input.split(separator: " ").map(String.init)
        guard (2...4).contains(parts.count), let last = parts.popLast() else { return nil }
        if let position = parts.firstIndex(where: { $0 == "plus" || $0 == "плюс" }) {
            guard position > 0 else { return nil }
            parts.remove(at: position)
        }
        let mods = parts.compactMap { modifiers[$0] }
        guard !mods.isEmpty, mods.count == parts.count, Set(mods).count == mods.count else { return nil }
        let order = ["cmd", "ctrl", "option", "shift"].filter(mods.contains)
        let keyName = ["си": "c", "ви": "v", "зет": "z", "эй": "a", "эф": "f", "zero": "0"][last] ?? last
        return chords[(order + [keyName]).joined(separator: " ")]
    }
}
