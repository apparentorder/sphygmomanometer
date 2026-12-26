import Foundation

/// CloudWatch bills GetMetricData per metric requested.
/// List price used here is $0.01 per 1,000 metrics ($0.00001 each).
/// GetMetricData is excluded from the CloudWatch API free tier.
/// The AWS invoice is authoritative; region contracts can differ.
public enum GetMetricDataPricing {
    public static let usdPerThousandMetrics = 0.01
    public static let usdPerMetric = usdPerThousandMetrics / 1000

    public static func usd(metricRequests: Int) -> Double {
        Double(max(metricRequests, 0)) * usdPerMetric
    }

    public static func formatUSD(_ value: Double) -> String {
        if value == 0 { return "$0.00" }
        if value < 0.01 { return String(format: "$%.5f", value) }
        return String(format: "$%.4f", value)
    }

    public static func summary(metricRequests: Int) -> String {
        let noun = metricRequests == 1 ? "metric" : "metrics"
        return "\(metricRequests) \(noun) · \(formatUSD(usd(metricRequests: metricRequests)))"
    }
}
