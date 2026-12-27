import Foundation

/// Turns GetMetricData rows into the series the chart draws.
/// `/s` divides Sum by the period. Envelope keeps Average and stores Minimum and Maximum as a band.
public enum SeriesPresentation {
    public static func present(
        _ series: [MetricSeries],
        queries: [MetricQuery],
        selections: [MetricSelection]
    ) -> [MetricSeries] {
        let byID = Dictionary(series.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return selections.enumerated().compactMap { index, selection in
            let id = "q\(index)"
            guard var item = byID[id] else { return nil }
            item.axis = selection.axis
            switch selection.statistic {
            case .rate:
                let period = queries.first { $0.id == id }?.period ?? 0
                item.datapoints = rate(item.datapoints, period: period)
                item.unit = rateUnit(item.unit)
            case .envelope:
                let minimum = byID["\(id)_min"]
                let maximum = byID["\(id)_max"]
                item.bandMinimum = minimum?.datapoints
                item.bandMaximum = maximum?.datapoints
                if item.statusCode != "PartialData",
                   minimum?.statusCode == "PartialData" || maximum?.statusCode == "PartialData" {
                    item.statusCode = "PartialData"
                }
            default:
                break
            }
            return item
        }
    }

    public static func rate(_ points: [Datapoint], period: Int) -> [Datapoint] {
        guard period > 0 else { return points }
        let seconds = Double(period)
        return points.map { Datapoint(timestamp: $0.timestamp, value: $0.value / seconds) }
    }

    public static func rateUnit(_ unit: String?) -> String? {
        switch unit {
        case "Bytes": "Bytes/Second"
        case "Count": "Count/Second"
        case let value? where value.hasSuffix("/Second"): value
        case let value?: "\(value)/Second"
        case nil: nil
        }
    }
}
