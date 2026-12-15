import Foundation

public enum Timing {
    public static func milliseconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
    }

    public static func percentile(_ fraction: Double, _ samples: [Double]) -> Double? {
        guard !samples.isEmpty, (0...1).contains(fraction) else { return nil }
        let sorted = samples.sorted()
        let rank = max(0, Int(ceil(Double(sorted.count) * fraction)) - 1)
        return sorted[rank]
    }
}
