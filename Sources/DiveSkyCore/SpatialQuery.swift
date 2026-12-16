#if canImport(CoreGraphics)
import CoreGraphics
#else
import Foundation
#endif

/// Resolve relationships between named Accessibility controls. Coordinates
/// are evidence for choosing a control, never a click destination.
public struct SpatialQuery: Sendable {
    private enum Relation { case beside, left, right, above, below }
    private static let patterns: [(Relation, WholePhrase)] = [
        (.beside, WholePhrase(#"(?:next to|beside|рядом с|возле|obok) (.+)"#)),
        (.left, WholePhrase(#"(?:(?:to the )?left of|слева от|po lewej (?:stronie )?od) (.+)"#)),
        (.right, WholePhrase(#"(?:(?:to the )?right of|справа от|po prawej (?:stronie )?od) (.+)"#)),
        (.above, WholePhrase(#"(?:above|over|над|выше|nad) (.+)"#)),
        (.below, WholePhrase(#"(?:below|under|под|ниже|pod) (.+)"#))
    ]
    private let relation: Relation
    private let kind: ControlQuery.Kind
    public let anchor: ControlQuery

    init?(kind: ControlQuery.Kind?, description: String) {
        guard let kind else { return nil }
        for (relation, pattern) in Self.patterns {
            if let label = pattern.capture(description) {
                self.kind = kind
                self.relation = relation
                self.anchor = ControlQuery(label)
                return
            }
        }
        return nil
    }

    public func resolve(among controls: [Control], frame: (Control) -> CGRect?) -> Control? {
        guard !anchor.isReference, case .found(let origin) = anchor.resolve(among: controls),
              !anchor.requiresReview(origin), let center = frame(origin), !center.isEmpty else { return nil }
        var scores: [(Control, CGFloat)] = []
        for candidate in controls where candidate.enabled && candidate.id != origin.id && kind.accepts(candidate.role) {
            guard let bounds = frame(candidate), !bounds.isEmpty else { return nil }
            if let distance = gap(from: center, to: bounds), distance <= 160 {
                scores.append((candidate, distance))
            }
        }
        scores.sort { $0.1 < $1.1 }
        guard let best = scores.first, scores.count == 1 || scores[1].1 - best.1 >= 12 else { return nil }
        return best.0
    }

    private func gap(from a: CGRect, to b: CGRect) -> CGFloat? {
        let row = min(a.maxY, b.maxY) - max(a.minY, b.minY) >= min(a.height, b.height) / 2
        let column = min(a.maxX, b.maxX) - max(a.minX, b.minX) >= min(a.width, b.width) / 2
        switch relation {
        case .beside where row && !a.intersects(b): return max(a.minX - b.maxX, b.minX - a.maxX)
        case .left where row && b.maxX <= a.minX: return a.minX - b.maxX
        case .right where row && b.minX >= a.maxX: return b.minX - a.maxX
        case .above where column && b.maxY <= a.minY: return a.minY - b.maxY
        case .below where column && b.minY >= a.maxY: return b.minY - a.maxY
        default: return nil
        }
    }
}
