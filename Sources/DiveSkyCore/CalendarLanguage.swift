/// Calendar navigation has two slots, a view and an offset from today.
/// Relative requests always reset the base date before moving.
enum CalendarLanguage {
    private static let leading = WholePhrase(#"(?:(?:show(?: me)?|open|view|go to|switch to|take me(?: to)?|back to|bring up|pull up|look at|let me see|jump to|head to|display|покажи(?: мне)?|посмотреть|вернись к|перейди (?:на|к|в)|открой|запусти|включи|поставь|pokaz(?: mi)?|przejdz (?:do|na)|otworz|wroc do|wyswietl) )?(?:(?:the |my )?(?:calendar|schedule|agenda) (?:for |to |on |in |at )?|(?:мой )?календарь (?:на |в )?|в календаре |kalendarz (?:na )?|w kalendarzu )?(?:the )?(.+?)(?: (?:in|on) (?:my |the )?(?:calendar|schedule|agenda)|'s (?:calendar|schedule|agenda)| в (?:моем )?календаре| w kalendarzu)?"#)
    private static let periods: [String: [Navigation]] = CommandLanguage.aliases([
        ([.today], "today|сегодня|сегодняшний день|сегодняшнему дню|dzisiaj|dziś|dzisiejszy dzień"),
        ([.day, .today, .nextPeriod], "tomorrow|tomorrow's schedule|завтра|завтрашний день|jutro|jutra"),
        ([.day, .today, .previousPeriod], "yesterday|вчера|вчерашний день|wczoraj"),
        ([.day, .today, .nextPeriod, .nextPeriod], "day after tomorrow|послезавтра|pojutrze"),
        ([.day, .today, .previousPeriod, .previousPeriod], "day before yesterday|позавчера|przedwczoraj"),
        ([.week], "week view|вид недели|недельный вид|режим недели|widok tygodnia"),
        ([.day], "day view|вид дня|дневной вид|режим дня|widok dnia"),
        ([.month], "month view|вид месяца|месячный вид|режим месяца|widok miesiąca"),
        ([.week, .today], "this week|current week|эту неделю|текущую неделю|этой неделе|ten tydzień|bieżący tydzień"),
        ([.week, .today, .nextPeriod], "next week|following week|week ahead|следующую неделю|следующей неделе|следующая неделя|неделю вперед|następny tydzień|następnego tygodnia|przyszły tydzień"),
        ([.week, .today, .previousPeriod], "last week|previous week|прошлую неделю|прошлой неделе|предыдущую неделю|неделю назад|poprzedni tydzień|poprzedniego tygodnia|zeszły tydzień"),
        ([.month, .today], "this month|current month|этот месяц|текущий месяц|этом месяце|ten miesiąc"),
        ([.month, .today, .nextPeriod], "next month|following month|следующий месяц|следующем месяце|następny miesiąc|następnego miesiąca|przyszły miesiąc"),
        ([.month, .today, .previousPeriod], "last month|previous month|прошлый месяц|предыдущий месяц|прошлом месяце|poprzedni miesiąc|poprzedniego miesiąca|zeszły miesiąc")
    ])

    private static let relative = WholePhrase(#"(?:in )?([a-z]+|[0-9]) (days?|weeks?|months?)(?: (ago|from now|from today|ahead))?"#)

    static func steps(_ words: String) -> [Navigation]? {
        guard let period = leading.capture(words) else { return nil }
        if let result = periods[period] { return result }
        guard let number = relative.capture(period), let count = CommandLanguage.number(number),
              (1...9).contains(count), let unit = relative.capture(period, index: 2),
              period.hasPrefix("in ") || relative.capture(period, index: 3) != nil else { return nil }
        let view: Navigation = unit.hasPrefix("day") ? .day : unit.hasPrefix("week") ? .week : .month
        let step: Navigation = period.hasSuffix(" ago") ? .previousPeriod : .nextPeriod
        return [view, .today] + Array(repeating: step, count: count)
    }
}
