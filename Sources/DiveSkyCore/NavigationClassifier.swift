import Foundation

/// Closed-set nearest-prototype classifier over multilingual concepts.
/// Each prototype is a set of semantic features, independent of word order.
/// Rare features (a direction, a tab, a boundary) carry more weight than
/// conversational scaffolding. Unknown content words veto classification.
enum NavigationClassifier {
    private enum Feature: String, Hashable, Sendable {
        case scroll, go, show, see, keep, further, page, feed, more, up, down, top, bottom
        case left, right, tab, next, previous, back, all, small, half, controls, read, screen, text
        case bigger, smaller, zoom, reset, click, towards
    }

    private enum Intent {
        case up, down, top, bottom, previousTab, nextTab, inspect, read, zoomIn, zoomOut, resetZoom

        // These constraints are independent of match scores. A high score
        // cannot supply a missing direction or resolve conflicting slots.
        func supports(_ f: Set<Feature>) -> Bool {
            switch self {
            case .up: f.contains(.up)
            case .down: f.contains(.down) || f.contains(.more) ||
                (f.contains(.further) && !f.isDisjoint(with: [.scroll, .feed, .show, .see, .keep]))
            case .top: f.contains(.top) && f.isSubset(of: [.top, .go, .scroll, .show, .see, .page, .feed, .all, .back])
            case .bottom: f.contains(.bottom) && f.isSubset(of: [.bottom, .go, .scroll, .show, .see, .page, .feed, .all, .back])
            case .nextTab: f.contains(.tab) && f.isSubset(of: [.go, .show, .tab, .next, .right]) && !f.isDisjoint(with: [.next, .right])
            case .previousTab: f.contains(.tab) && f.isSubset(of: [.go, .show, .tab, .previous, .left, .back]) && !f.isDisjoint(with: [.previous, .left, .back])
            case .inspect: f.isSubset(of: [.controls, .click, .see, .show, .screen, .page]) && f.contains(.controls) && !f.isDisjoint(with: [.show, .see])
            case .read: f.isSubset(of: [.read, .text, .screen]) && f.contains(.read) && !f.isDisjoint(with: [.screen, .text])
            case .zoomIn: f.contains(.bigger) && f.isSubset(of: [.bigger, .zoom, .page])
            case .zoomOut: f.contains(.smaller) && f.isSubset(of: [.smaller, .zoom, .page])
            case .resetZoom: f.contains(.zoom) && f.contains(.reset) && f.isSubset(of: [.reset, .zoom, .go, .back])
            }
        }
    }

    private static let synonyms: [String: Feature] = CommandLanguage.aliases([
        (.scroll, "scroll|scrolling|browse|skim|flick|swipe|advance|glide|gliding|move|slide|shift|roll|pan|прокрути|прокрутить|прокручивай|проскролль|скроль|скролль|скролл|скролить|пролистай|листай|листни|листани|пролистаем|пролистать|промотай|мотни|сдвинь|przewiń|przewijaj|przewinąć|przesuń|przescrolluj|przeleć"),
        (.go, "go|going|proceed|get|take|jump|head|bring|switch|change|return|open|navigate|skip|перейди|перейдем|переключи|переключись|открой|вернись|верни|вернемся|переходи|прыгни|przejdź|przełącz|przenieś|otwórz|wróć|skocz"),
        (.show, "show|display|reveal|покажи|показывай|дай|pokaż|wyświetl"),
        (.see, "see|view|look|looking|watch|посмотреть|посмотрим|увидеть|глянуть|глянем|zobaczyć|zobaczmy|zobacz|obejrzeć"),
        (.keep, "keep|continue|continuing|продолжай|продолжи|kontynuuj"),
        (.further, "further|farther|along|onward|onwards|дальше|далее|dalej"),
        (.page, "page|pages|window|webpage|document|screenful|screenfuls|страницу|страницы|странице|страница|страниц|страницах|окне|окна|окно|страничку|strona|stronę|strony|stron|stronie|oknie|okna|okno"),
        (.feed, "feed|posts|post|content|items|results|articles|list|news|stories|entries|updates|tweets|comments|replies|photos|pictures|videos|messages|ленту|ленте|ленты|лента|постов|посты|поста|список|списка|списке|контента|записей|новостей|результатов|posty|postów|treści|lista|listy|listę|liście|wyniki|wyników|aktualności"),
        (.more, "more|еще|больше|więcej"),
        (.down, "down|downwards|downward|lower|below|underneath|вниз|ниже|пониже|опустись|спустись|опусти|dół|niżej|dołu"),
        (.up, "up|upwards|upward|higher|above|вверх|выше|повыше|поднимись|подними|górę|wyżej|góry"),
        (.top, "top|start|beginning|front|topmost|наверх|началу|начало|начала|верх|верху|верха|początek|początku"),
        (.bottom, "bottom|end|bottommost|концу|конец|конца|низ|низу|низа|koniec|końca"),
        (.left, "left|слева|левую|левее|lewej|lewą|lewo"),
        (.right, "right|справа|правую|правее|prawej|prawą|prawo"),
        (.tab, "tab|tabs|вкладка|вкладку|вкладке|вкладки|kartę|karta|karty|zakładkę|zakładka|zakładki"),
        (.next, "following|next|следующую|следующей|следующая|следующие|следующих|следующее|następną|kolejną|kolejne|kolejnych"),
        (.previous, "previous|preceding|предыдущую|предыдущей|предыдущая|прошлую|poprzednią"),
        (.back, "back|обратно|назад|wstecz"),
        (.all, "all|very|completely|straight|entirely|самый|самого|самое|самому|самой|самую|полностью|сразу|sam|samą|samego|całkiem"),
        (.small, "little|slightly|slight|tiny|bit|nudge|tad|touch|notch|smidge|sliver|fraction|hair|чуть|чуть-чуть|немного|немножко|слегка|капельку|чуточку|trochę|troszkę|lekko|odrobinę|nieco"),
        (.half, "half|полстраницы|половину|наполовину|пол|pół|połowę"),
        (.controls, "buttons|controls|links|options|кнопки|кнопок|элементы|управления|ссылки|przyciski|elementy|kontrolki|linki"),
        (.read, "read|прочти|прочитай|зачитай|przeczytaj|odczytaj"),
        (.screen, "screen|displayed|visible|экране|экран|видно|ekranie|ekran"),
        (.text, "text|текст|tekst"),
        (.bigger, "bigger|larger|enlarge|увеличь|побольше|покрупнее|крупнее|powiększ|większy"),
        (.smaller, "smaller|shrink|reduce|уменьши|поменьше|помельче|мельче|pomniejsz|mniejszy"),
        (.zoom, "zoom|size|scale|масштаб|размер|powiększenie|rozmiar|widok"),
        (.reset, "reset|actual|normal|original|default|сбрось|исходный|обычный|нормальный|przywróć|domyślny|normalny"),
        (.click, "click|clickable|нажать|kliknąć"),
        (.towards, "towards|toward"),
    ])

    private static let filler = Set("""
        the a an of on this that these those me my to in for by from at through just some few couple comes currently
        let let's lets us i want can we please now what's what is are available here there current way straightaway full entire whole web browser farthermost
        make it over out into side only another stuff else
        на по в за с из до к и мне меня я давай можно сейчас тут там что есть здесь эту этой это
        как бы пожалуйста пару порцию соседнюю одну сделай текстовые доступные доступно только
        w na do o z po mi mnie sie prosze teraz chce tu jest sa dostepne kilka te ten tej tylko
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    private struct Example {
        let label: Intent
        let features: Set<Feature>
        let weight: Double
    }

    private struct Model {
        var examples: [Example] = []
        var weights: [Feature: Double] = [:]

        init() {
            let groups: [(Intent, String)] = [
                (.down, "down|scroll down|go down|show down|see down|down page|scroll page down|scroll feed down|go page down|show further down|see further down|see down feed|go further down|keep go further down|keep scroll further|keep scroll further down|keep scroll down|go down feed|show down feed|show down page|see down page|scroll further down page|scroll further down feed|go further down page|go further down feed|show more page|see more page|see more|more down feed|scroll further|scroll more feed|scroll further feed|show further|see further|show more|show more feed|see more feed|more feed|show next feed|see next feed|show further feed|go further feed|more down"),
                (.up, "up|scroll up|go up|show up|see up|up page|scroll page up|scroll feed up|go page up|go back up|back up page|scroll back up|go further up|see further up|see up feed|show further up|keep scroll further up|keep scroll up|more up|show up page|show up feed|go up feed|go further up page|go further up feed|scroll further up page|scroll further up feed|see up page"),
                (.top, "top|go top|top page|go top page|scroll top|scroll top feed|go back top|go all back top|go all top|go top feed|scroll top page|show top page|see all top page|show all top page|see top page|show top feed|go back top page|scroll all top page|all top page|all top|all top feed|go all top page|back top|back top feed"),
                (.bottom, "bottom|go bottom|bottom page|go bottom page|scroll bottom|scroll bottom feed|go all bottom|go bottom feed|scroll bottom page|show bottom page|see all bottom page|show all bottom page|see bottom page|show bottom feed|scroll all bottom page|all bottom|all bottom page|go all bottom feed"),
                (.previousTab, "previous tab|tab left|go previous tab|go tab left|show tab left|show previous tab|go back tab"),
                (.nextTab, "next tab|tab right|go next tab|go tab right|show next tab|show tab right"),
                (.inspect, "show controls|show controls page|see controls|show controls screen|show controls click"),
                (.read, "read text|read screen|read text screen|read text page"),
                (.zoomIn, "bigger|zoom bigger|page bigger"), (.zoomOut, "smaller|zoom smaller|page smaller"),
                (.resetZoom, "reset zoom|go reset zoom")
            ]
            var rows: [(Intent, Set<Feature>)] = []
            var counts: [Feature: Int] = [:]
            for (label, patterns) in groups {
                for pattern in patterns.split(separator: "|") {
                    let features = Set(pattern.split(separator: " ").compactMap { Feature(rawValue: String($0)) })
                    precondition(features.count == pattern.split(separator: " ").count, "Invalid prototype: \(pattern)")
                    rows.append((label, features))
                    for f in features { counts[f, default: 0] += 1 }
                }
            }
            for (feature, count) in counts { weights[feature] = 1 + log(Double(rows.count) / Double(count)) }
            for (label, features) in rows {
                examples.append(Example(label: label, features: features, weight: mass(features)))
            }
        }

        func mass(_ features: Set<Feature>) -> Double {
            features.reduce(0) { $0 + (weights[$1] ?? 4) }
        }

        func predict(_ features: Set<Feature>) -> Intent? {
            let weight = mass(features)
            guard weight > 0 else { return nil }
            var best = 0.0, runner = 0.0
            var winner: Intent?
            for example in examples {
                let intersection = mass(features.intersection(example.features))
                let score = intersection / sqrt(weight * example.weight)
                if score > best {
                    if winner != example.label { runner = best }
                    winner = example.label
                    best = score
                } else if winner != example.label {
                    runner = max(runner, score)
                }
            }
            guard best >= 0.78, best - runner >= 0.075, let winner, winner.supports(features) else { return nil }
            return winner
        }
    }
    private static let model = Model()

    static func actions(_ phrase: String, spoken: Bool) -> [Action]? {
        // "up" is part of the phrasal verb in "bring up Photos".
        // Never reinterpret the object of a launch as a scroll target.
        guard !phrase.hasPrefix("open up "), !phrase.hasPrefix("bring up "),
              !phrase.hasPrefix("start "), !phrase.hasPrefix("open ") || phrase.contains("tab") else { return nil }
        var tokens = phrase.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        guard !tokens.isEmpty, tokens.count <= 28 else { return nil }
        guard let measure = ScrollParameters(&tokens) else { return nil }
        var features: Set<Feature> = []
        for word in tokens {
            if let feature = synonyms[word] { features.insert(feature) }
            else if word == "one" && (tokens.contains("tab") || tokens.contains("more")) { continue }
            else if spoken && ["skroll","scrawl","скрол","скрольни","скроллни"].contains(word) { features.insert(.scroll) }
            else if !filler.contains(word) { return nil }
        }
        return classify(features, phrase: phrase, tokens: tokens, measure: measure)
    }

    private static func classify(_ input: Set<Feature>, phrase: String, tokens: [String],
                                 measure: ScrollParameters) -> [Action]? {
        var features = input
        let count = measure.count
        let pixels = measure.pixels
        if phrase.contains("right back") && features.contains(.back) &&
            !features.isDisjoint(with: [.top, .bottom]) { features.remove(.right) }
        if tokens.contains("and") || tokens.contains("и") { return nil }
        if features.contains(.more) && !features.isDisjoint(with: [.top, .bottom, .tab, .zoom]) { return nil }
        if features.contains(.show) && features.contains(.see) { features.remove(.show) }
        if features.contains(.next) && features.contains(.feed) {
            guard features.isDisjoint(with: [.up, .down, .top, .bottom, .tab]) else { return nil }
            features.insert(.more)
            features.remove(.next)
        }
        if features.contains(.more) && !features.isDisjoint(with: [.up,.down]) { features.remove(.more) }
        if features.contains(.keep) && features.contains(.scroll) { features.insert(.further) }
        if features.contains(.towards) && features.contains(.scroll) && features.contains(.page) {
            if features.remove(.top) != nil { features.insert(.up) }
            if features.remove(.bottom) != nil { features.insert(.down) }
            features.remove(.towards)
        }
        if ["na gore","na dol"].contains(where: phrase.hasSuffix) { features.insert(.all) }
        if features.contains(.all) {
            if features.remove(.up) != nil { features.insert(.top) }
            if features.remove(.down) != nil { features.insert(.bottom) }
        }
        if features.contains(.scroll), phrase.split(separator: " ").contains("screen"),
           !features.isDisjoint(with: [.up, .down]), features.remove(.screen) != nil {
            features.insert(.page)
        }
        if features.contains(.read), features.remove(.page) != nil { features.insert(.screen) }
        if features.contains(.more) && !features.isDisjoint(with: [.scroll, .see, .show]),
           features.isDisjoint(with: [.up, .down, .further, .feed, .page]) { features.insert(.feed) }
        let small = features.remove(.small) != nil
        let half = features.remove(.half) != nil
        guard [small, half, pixels != nil, measure.pages].filter({ $0 }).count <= 1 else { return nil }
        let amount: ScrollAmount? = pixels.map(ScrollAmount.pixels) ?? (small ? .small : half ? .half : nil)
        let slots: Set<Feature> = [.up, .down, .top, .bottom, .previous, .next, .left, .right, .bigger, .smaller, .reset]
        guard features.intersection(slots).count <= 1 else { return nil }
        // Do not infer input from a bare question or interpret a stray verb
        // as a direction. "Go down" is an arrow and is routed earlier.
        guard let intent = model.predict(features) else { return nil }
        let action: Action
        switch intent {
        case .up, .down:
            let allowed: Set<Feature> = [.up,.down,.more,.go,.show,.see,.page,.feed,.scroll,.further,.back,.keep]
            guard features.isSubset(of: allowed),
                  !features.isDisjoint(with: [.scroll,.show,.see,.go,.page,.feed,.keep]) ||
                    amount != nil || ["ниже","выше","ниже по странице","повыше","пониже","wyzej","nizej","lower","higher"].contains(phrase)
            else { return nil }
            let direction: Action.Direction = intent == .down ? .down : .up
            action = amount.map { .scrollBy(direction, $0) } ?? .scroll(direction)
        case .top: action = .navigate(.top)
        case .bottom: action = .navigate(.bottom)
        case .nextTab: action = .navigate(.nextTab)
        case .previousTab: action = .navigate(.previousTab)
        case .inspect: action = .inspect
        case .read: action = .readWindow
        case .zoomIn: action = .shortcut(.zoomIn)
        case .zoomOut: action = .shortcut(.zoomOut)
        case .resetZoom: action = .shortcut(.actualSize)
        }
        if intent != .up && intent != .down {
            guard amount == nil, count == 1, features.isDisjoint(with: [.scroll]) || intent == .top || intent == .bottom else { return nil }
        }
        if measure.pages && intent != .up && intent != .down { return nil }
        return Array(repeating: action, count: count)
    }
}
