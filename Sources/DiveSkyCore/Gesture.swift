import Foundation

public struct Gesture: Equatable, Sendable {
    public enum Kind: String, Sendable { case drag, rotate, zoom }
    public let kind: Kind
    public let x: Int
    public let y: Int
    public let endX: Int
    public let endY: Int
    public let steps: Int

    public init?(operation: String, argument: String) {
        guard let kind = Kind(rawValue: operation.lowercased()) else { return nil }
        let fields = argument.split(separator: ",", omittingEmptySubsequences: false)
        let numbers = fields.compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard numbers.count == fields.count, numbers.count == (kind == .zoom ? 3 : 4),
              numbers.prefix(kind == .zoom ? 2 : 4).allSatisfy({ (1...999).contains($0) }) else { return nil }
        self.kind = kind
        x = numbers[0]
        y = numbers[1]
        steps = kind == .zoom ? numbers[2] : 0
        endX = kind == .zoom ? x : numbers[2]
        endY = kind == .zoom ? y : numbers[3]
        if kind == .zoom {
            guard (-5...5).contains(steps), steps != 0 else { return nil }
        } else if x == endX && y == endY { return nil }
    }

    public var label: String {
        if kind == .zoom { return "Scroll \(steps) steps at \(x), \(y)" }
        return "\(kind == .rotate ? "Control-drag" : "Drag") from \(x), \(y) to \(endX), \(endY)"
    }
}
