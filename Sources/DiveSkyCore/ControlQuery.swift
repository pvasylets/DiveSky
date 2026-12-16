import Foundation

/// Resolve an explicit role before comparing labels. A link named “Open”
/// cannot satisfy a request for the button with the same name.
public struct ControlQuery: Sendable {
    public enum Kind: Sendable {
        case button, link, field, tab, option

        func accepts(_ role: String) -> Bool {
            switch self {
            case .button: ["AXButton", "AXPopUpButton", "AXMenuButton"].contains(role)
            case .link: role == "AXLink"
            case .tab: role == "AXTab"
            case .option: ["AXMenuItem", "AXRadioButton", "AXCheckBox"].contains(role)
            case .field: ["AXTextField", "AXSearchField", "AXComboBox", "AXTextArea"].contains(role)
            }
        }
    }

    private static let patterns: [(Kind, WholePhrase)] = [
        (.button, WholePhrase(#"(?:button|кнопку|кнопка|przycisk)(?: called| named| labeled| labelled| с названием)? (.+)"#)),
        (.link, WholePhrase(#"(?:link|ссылку|ссылка|odnośnik|odnosnik)(?: called| named| labeled| labelled| с названием)? (.+)"#)),
        (.tab, WholePhrase(#"tab(?: called| named| labeled| labelled)? (.+)"#)),
        (.option, WholePhrase(#"option(?: called| named| labeled| labelled)? (.+)"#)),
        (.field, WholePhrase(#"(?:text field|text box|field|поле|pole)(?: called| named| labeled| labelled| с названием)? (.+)"#)),
    ]
    private static let article = WholePhrase(#"(?:on the|on|the|на|w) (.+)"#)
    private static let quoted = WholePhrase(#"["“«](.+)["”»]"#)

    public let label: String
    public let kind: Kind?
    private let quotedLabel: Bool

    public var spatial: SpatialQuery? {
        quotedLabel ? nil : SpatialQuery(kind: kind, description: label)
    }

    public init(_ query: String) {
        let words = CommandParser.canonical(query)
        let target = Self.article.capture(words) ?? words
        for (role, pattern) in Self.patterns {
            if let name = pattern.capture(target) {
                kind = role
                let quoted = Self.quoted.capture(name)
                quotedLabel = quoted != nil
                label = quoted ?? name
                return
            }
        }
        kind = nil
        let quoted = Self.quoted.capture(target)
        quotedLabel = quoted != nil
        label = quoted ?? target
    }

    public var isReference: Bool {
        !quotedLabel && label.hasPrefix("#") && Int(label.dropFirst()) != nil
    }

    public func resolve(among controls: [Control]) -> Match {
        let candidates = controls.filter { kind?.accepts($0.role) ?? true }
        if quotedLabel {
            let exact = candidates.filter { $0.enabled && CommandParser.canonical($0.name) == label }
            if exact.count == 1 { return .found(exact[0]) }
            return exact.isEmpty ? .missing : .ambiguous(exact)
        }
        return ControlMatcher.match(label, among: candidates)
    }

    public func requiresReview(_ control: Control) -> Bool {
        if isReference && label == "#\(control.id)" { return false }
        return label != CommandParser.canonical(control.name)
    }
}
