import Foundation

public struct VoiceTurn: Sendable {
    public static let silence: Duration = .milliseconds(430)
    public static let stableTranscript: Duration = .milliseconds(170)

    public private(set) var text = ""
    private var quickMove = false
    private var updatedAt: ContinuousClock.Instant?

    public init() {}

    public mutating func update(_ transcript: String, at now: ContinuousClock.Instant) {
        guard transcript != text else { return }
        text = transcript
        let phrase = Self.command(transcript, requireAddress: false) ?? ""
        quickMove = CommandParser.spokenDirections(phrase) != nil
        updatedAt = now
    }

    public func isReady(at now: ContinuousClock.Instant, lastSound: ContinuousClock.Instant) -> Bool {
        guard let updatedAt, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if quickMove { return now - updatedAt >= .milliseconds(95) && now - lastSound >= .milliseconds(320) }
        return now - updatedAt >= Self.stableTranscript && now - lastSound >= Self.silence
    }

    /// Addressing is a session input filter, not speaker authentication.
    /// Always allow an immediate stop, even if the session requires a prefix.
    public static func command(_ text: String, requireAddress: Bool) -> String? {
        let phrase = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phrase.isEmpty, phrase.count <= CommandParser.maxInputLength else { return nil }
        if isStop(phrase) { return phrase }
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.!?:"))
        if let split = phrase.rangeOfCharacter(from: separators),
           ["computer", "компьютер", "komputer", "komputerze", "divesky"].contains(phrase[..<split.lowerBound].lowercased()) {
            let tail = phrase[split.upperBound...].drop(while: { $0.isWhitespace || ",.!?:".contains($0) })
            return tail.isEmpty ? nil : String(tail)
        }
        return requireAddress ? nil : phrase
    }

    public static func isStop(_ text: String) -> Bool {
        let normalized = CommandParser.canonical(text)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".!?, "))
        let words = normalized.replacingOccurrences(of: ", ", with: " ")
        return ["stop", "stop now", "please stop", "stop please", "cancel", "cancel that",
                "стоп", "остановись", "остановись пожалуйста", "пожалуйста остановись", "отмена",
                "отмени", "хватит", "прекрати", "всё стоп", "стоп сейчас", "останови выполнение",
                "cancel now", "stop listening", "please cancel", "abort", "stop everything",
                "zatrzymaj", "zatrzymaj się", "anuluj", "przerwij", "koniec", "proszę stop", "stop proszę"].contains(words)
    }
}
