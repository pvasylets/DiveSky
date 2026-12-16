import Foundation

public struct VoiceTurn: Sendable {
    public static let silence: Duration = .milliseconds(375)
    public static let stableTranscript: Duration = .milliseconds(110)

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

    public func isReady(at now: ContinuousClock.Instant, lastSound: ContinuousClock.Instant,
                        heardSpeech: Bool = false, dictating: Bool = false) -> Bool {
        let silence = now - lastSound
        let dictationPause: Duration = .milliseconds(850)
        guard let updatedAt, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            // Short commands may end before the first decoder window fills.
            // Close the audio stream, then wait for the real final result.
            return heardSpeech && silence >= (dictating ? dictationPause : Self.silence)
        }
        if dictating { return silence >= dictationPause && now - updatedAt >= Self.stableTranscript }
        // A decoded connector signals a pause inside a command. Do not let
        // the general silence deadline cut a chain at "then" or a repair.
        let unfinished = ["and", "then", "the", "to", "into", "with", "actually", "or", "computer"]
        let last = text.lowercased().split { !$0.isLetter }.last.map(String.init) ?? ""
        if unfinished.contains(last) {
            return silence >= .milliseconds(660) && now - updatedAt >= Self.stableTranscript
        }
        // The last partial may be a whole decoder window behind the audio.
        // After sustained silence finalize the audio instead of waiting for
        // another partial. No words are dispatched until finalization.
        if heardSpeech && silence >= .milliseconds(440) { return true }
        if quickMove { return now - updatedAt >= .milliseconds(95) && silence >= .milliseconds(320) }
        return now - updatedAt >= Self.stableTranscript && silence >= Self.silence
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

    private static let stopRequest = WholePhrase(#"(?:(?:hey|wait|okay|ok|no|please|just|can you|could you|would you) ){0,3}(?:stop(?: (?:what(?:ever)? (?:you['’]re|you are) doing|all (?:actions|commands|tasks)|that|this|right there|there|everything|doing (?:it|that|this)|(?:the |this |that |the current )?(?:action|command|scroll|scrolling|movement|task|playback)))?|(?:cancel|abort)(?: (?:the whole thing|that|this|it|everything|(?:the |that |this |the current )?(?:action|task|operation|command|request)))?|hold (?:on|up|it)(?: (?:for )?(?:a|one) (?:sec|second|moment))?|pause (?:there|that|for a second)|never ?mind(?: that)?)(?: (?:please|now|right now|thanks|immediately)){0,2}"#)

    public static func isStop(_ text: String) -> Bool {
        let normalized = CommandParser.canonical(text)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".!?, "))
        let words = normalized.replacingOccurrences(of: ", ", with: " ")
        if stopRequest.match(words) != nil || ["don’t do that stop", "don't do that stop", "do not do that stop"].contains(words) { return true }
        return ["stop that", "stop this", "stop scrolling", "please stop scrolling", "stop moving",
                "stop whatever you're doing", "stop whatever you’re doing", "stop what you're doing",
                "hold on", "hold it", "stop the action", "cancel this action", "cancel the action",
                "cancel the command", "cancel this", "never mind", "never mind that", "nevermind",
                "stop", "stop now", "please stop", "stop please", "cancel", "cancel that",
                "стоп", "остановись", "остановись пожалуйста", "пожалуйста остановись", "отмена",
                "отмени", "хватит", "прекрати", "всё стоп", "стоп сейчас", "останови выполнение",
                "cancel now", "stop listening", "please cancel", "abort", "stop everything",
                "zatrzymaj", "zatrzymaj się", "anuluj", "przerwij", "koniec", "proszę stop", "stop proszę"].contains(words)
    }
}


/// Ignore short transients. Endpoint timing is independent of when a
/// decoder first produces words and never authorizes an action on its own.
public struct SpeechActivity: Sendable {
    public private(set) var lastSound: ContinuousClock.Instant
    public private(set) var heardSpeech = false
    private var voicedSeconds: Double = 0
    private var floor: Float?
    private static let minimumPower: Float = 0.000064
    private static let maximumFloor: Float = 0.0016

    public init(now: ContinuousClock.Instant = .now) { lastSound = now }

    public mutating func observe(power: Float, seconds: Double, at now: ContinuousClock.Instant) {
        guard power.isFinite, power >= 0, seconds.isFinite, seconds > 0 else { return }
        // Track the lower envelope. A constant fan may be louder than
        // quiet-room speech. Never learn a sustained loud vowel as silence.
        let previous = floor ?? min(power, Self.maximumFloor)
        let rate = Float(min(1, seconds / (power < previous ? 0.045 : 1.8)))
        let estimate = previous + rate * (min(power, Self.maximumFloor) - previous)
        // Use hysteresis only after onset to retain softer speech in noise.
        let threshold = max(Self.minimumPower, (heardSpeech ? 1.65 : 2.4) * estimate)
        if power >= threshold {
            if now - lastSound > .milliseconds(140) { voicedSeconds = 0 }
            lastSound = now
            voicedSeconds += min(seconds, 0.064)
            heardSpeech = heardSpeech || voicedSeconds >= 0.085
            floor = previous
        } else {
            floor = estimate
        }
    }
}
