import Foundation

public enum ChartGaps {
    /// Consecutive samples stay connected across at most one missing period.
    public static func segments(_ points: [Datapoint], period: Int) -> [[Datapoint]] {
        guard let first = points.first else { return [] }
        guard period > 0 else { return [points] }
        var segments: [[Datapoint]] = []
        var current = [first]
        let step = TimeInterval(period)
        for point in points.dropFirst() {
            let delta = point.timestamp.timeIntervalSince(current[current.count - 1].timestamp)
            let periodsApart = Int((delta / step).rounded())
            if periodsApart > 2 {
                segments.append(current)
                current = [point]
            } else {
                current.append(point)
            }
        }
        segments.append(current)
        return segments
    }
}
