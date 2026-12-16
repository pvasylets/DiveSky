import Foundation

/// Only product vocabulary and the selected app's short name. Window
/// titles, field values, browsing history and dictated text are excluded.
public enum SpeechVocabulary {
    private static let shared = "DiveSky|GitHub|LinkedIn|Spotify|Instagram|Twitter|Safari|Chrome|Opera Air|Firefox|Finder|TextEdit|Slack|Zoom|Notion|Telegram|Discord|YouTube|2048"
    private static let hints = [
        "en": "Computer|stop|cancel|right|left|up|down|move right|move left|move up|move down|twice|three times|open|open 2048|launch|show controls|read window|scroll down|scroll up|scroll|half a page|pixels|to the top|to the bottom|click|click text|button|link|field|next to|find on page|type|draft|new document|next tab|previous tab|new tab|address bar|zoom in|zoom out|select all|copy|undo|escape|command|shift|option|return|calendar|next week|today|tomorrow|again|go back|then",
        "ru": "Компьютер|стоп|отмена|остановись|вправо|влево|вверх|вниз|дважды|три раза|открой|запусти|покажи элементы|прочитай экран|прокрути|пролистай|листни|ниже|выше|полстраницы|пикселей|наверх|в начало|в конец|нажми|кликни|кнопку|ссылку|поле|рядом с|найди на странице|напечатай|введи|напиши|новый документ|следующая вкладка|предыдущая вкладка|масштаб|выдели все|скопируй|команд|шифт|календарь|следующая неделя|сегодня|завтра|еще раз|обратно|затем|гитхаб|спотифай|линкедин|инстаграм",
        "pl": "Komputer|stop|zatrzymaj|anuluj|w prawo|w lewo|w górę|w dół|dwa razy|trzy razy|otwórz|uruchom|pokaż przyciski|przeczytaj ekran|przewiń|niżej|wyżej|pół strony|pikseli|na górę|na dół|kliknij|naciśnij|przycisk|link|pole|obok|znajdź na stronie|wpisz|napisz|nowy dokument|następna karta|poprzednia karta|nowa karta|powiększ|pomniejsz|zaznacz wszystko|skopiuj|kalendarz|następny tydzień|dzisiaj|jutro|jeszcze raz|wróć|potem"
    ]

    public static func hints(language: String, appName: String? = nil) -> [String] {
        let local = hints[language] ?? hints["en"]!
        var values = (local + "|" + shared).split(separator: "|").map(String.init)
        if let appName, !appName.isEmpty, appName.count <= 40, !values.contains(appName),
           appName.allSatisfy({ $0.isLetter || $0.isNumber || " .-".contains($0) }) {
            values.append(appName)
        }
        return Array(values.prefix(95))
    }

    /// Repairs are confined to complete spoken destinations.
    static let destinations: [String: String] = CommandLanguage.aliases([
        ("GitHub", "get hub|git hap|git hab|jet hub|jethub|gitab|jit hub|гит хаб|гид хаб|гит хабб"),
        ("LinkedIn", "linked inn|link din|линк един|линк ин|линкединн"),
        ("Spotify", "spot if i|spot i fy|споти фай|спотифаи"),
        ("Instagram", "insta gram|инста грам|инста грамм"),
        ("TextEdit", "text edit"), ("YouTube", "you tube"),
        ("Calendar", "calender|кален дарь"), ("2048", "twenty forty 8|двадцать сорок восемь")
    ])
}
