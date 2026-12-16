import Foundation

/// Resolve an explicit role before comparing labels. A link named “Open”
/// cannot satisfy a request for the button with the same name.
public struct ControlQuery: Sendable {
    public enum Kind: Sendable {
        case button, link, field

        func accepts(_ role: String) -> Bool {
            switch self {
            case .button: ["AXButton", "AXPopUpButton", "AXMenuButton"].contains(role)
            case .link: role == "AXLink"
            case .field: ["AXTextField", "AXSearchField", "AXComboBox", "AXTextArea"].contains(role)
            }
        }
    }

    private static let patterns: [(Kind, WholePhrase)] = [
        (.button, WholePhrase(#"(?:button|кнопку|кнопка)(?: called| labeled| labelled| с названием)? (.+)"#)),
        (.link, WholePhrase(#"(?:link|ссылку|ссылка)(?: called| labeled| labelled| с названием)? (.+)"#)),
        (.field, WholePhrase(#"(?:text field|field|поле)(?: called| labeled| labelled| с названием)? (.+)"#)),
    ]
    private static let article = WholePhrase(#"(?:on the|on|the|на) (.+)"#)
    private static let quoted = WholePhrase(#"["“«](.+)["”»]"#)

    public let label: String
    public let kind: Kind?

    public init(_ query: String) {
        let words = CommandParser.canonical(query)
        let target = Self.article.capture(words) ?? words
        for (role, pattern) in Self.patterns {
            if let name = pattern.capture(target) {
                kind = role
                label = Self.quoted.capture(name) ?? name
                return
            }
        }
        kind = nil
        label = Self.quoted.capture(target) ?? target
    }

    public var isReference: Bool {
        label.hasPrefix("#") && Int(label.dropFirst()) != nil
    }

    public func resolve(among controls: [Control]) -> Match {
        let candidates = controls.filter { kind?.accepts($0.role) ?? true }
        return ControlMatcher.match(label, among: candidates)
    }

    public func requiresReview(_ control: Control) -> Bool {
        if label == "#\(control.id)" { return false }
        return ControlMatcher.normalize(label) != ControlMatcher.normalize(control.name)
    }
}
