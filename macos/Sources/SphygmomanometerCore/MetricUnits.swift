import Foundation

/// CloudWatch `GetMetricData` does not return units. These are the published units
/// for the metrics the app graphs.
public enum MetricUnits {
    public static func unit(namespace: String, metricName: String) -> String? {
        catalog[namespace]?[metricName]
    }

    public static func applying(_ series: [MetricSeries], queries: [MetricQuery]) -> [MetricSeries] {
        let units = Dictionary(queries.map { query in
            (query.id, unit(namespace: query.namespace, metricName: query.metricName))
        }, uniquingKeysWith: { first, _ in first })
        return series.map { item in
            var copy = item
            if let unit = units[item.id] {
                copy.unit = unit
            }
            return copy
        }
    }

    private static let catalog: [String: [String: String]] = [
        "AWS/ApiGateway": [
            "4XXError": "Count", "4xx": "Count", "5XXError": "Count", "5xx": "Count",
            "ClientError": "Count", "ConnectCount": "Count", "Count": "Count",
            "DataProcessed": "Bytes", "ExecutionError": "Count", "IntegrationError": "Count",
            "IntegrationLatency": "Milliseconds", "Latency": "Milliseconds", "MessageCount": "Count",
        ],
        "AWS/ApplicationELB": [
            "HTTPCode_ELB_5XX_Count": "Count", "HTTPCode_Target_4XX_Count": "Count",
            "HTTPCode_Target_5XX_Count": "Count", "HealthyHostCount": "Count",
            "RequestCount": "Count", "TargetResponseTime": "Seconds", "UnHealthyHostCount": "Count",
        ],
        "AWS/AuroraDSQL": [
            "ClusterConnectionCount": "Count", "ClusterStorageSize": "Bytes",
            "CommitLatency": "Milliseconds", "ComputeDPU": "DPU", "OccConflicts": "Count",
            "QueryTimeouts": "Count", "ReadDPU": "DPU", "TotalTransactions": "Count", "WriteDPU": "DPU",
        ],
        "AWS/CloudFront": [
            "4xxErrorRate": "Percent", "5xxErrorRate": "Percent", "BytesDownloaded": "Bytes",
            "BytesUploaded": "Bytes", "Requests": "Count", "TotalErrorRate": "Percent",
        ],
        "AWS/DynamoDB": [
            "ConditionalCheckFailedRequests": "Count", "ConsumedReadCapacityUnits": "Count",
            "ConsumedWriteCapacityUnits": "Count", "ReadThrottleEvents": "Count",
            "WriteThrottleEvents": "Count",
        ],
        "AWS/EC2": [
            "CPUUtilization": "Percent", "NetworkIn": "Bytes", "NetworkOut": "Bytes",
            "StatusCheckFailed": "Count",
        ],
        "AWS/Lambda": [
            "ConcurrentExecutions": "Count", "Duration": "Milliseconds", "Errors": "Count",
            "Invocations": "Count", "Throttles": "Count",
        ],
        "AWS/RDS": [
            "CPUUtilization": "Percent", "DatabaseConnections": "Count", "DiskQueueDepth": "Count",
            "FreeStorageSpace": "Bytes", "FreeableMemory": "Bytes", "ReadIOPS": "Count/Second",
            "ReadLatency": "Seconds", "SwapUsage": "Bytes", "WriteIOPS": "Count/Second",
            "WriteLatency": "Seconds",
        ],
        "AWS/S3": [
            "4xxErrors": "Count", "5xxErrors": "Count", "AllRequests": "Count",
            "BucketSizeBytes": "Bytes", "BytesDownloaded": "Bytes", "BytesUploaded": "Bytes",
            "FirstByteLatency": "Milliseconds", "GetRequests": "Count", "NumberOfObjects": "Count",
            "PutRequests": "Count", "TotalRequestLatency": "Milliseconds",
        ],
    ]
}

public enum MetricValueFormat {
    /// Byte ticks share one scale so a zero and a gigabyte value use the same suffix.
    public static func byteScale(for values: [Double]) -> Double {
        let magnitude = values.map(abs).max() ?? 0
        if magnitude >= 1_000_000_000_000 { return 1_000_000_000_000 }
        if magnitude >= 1_000_000_000 { return 1_000_000_000 }
        if magnitude >= 1_000_000 { return 1_000_000 }
        if magnitude >= 1_000 { return 1_000 }
        return 1
    }

    public static func string(_ value: Double, unit: String?, byteScale: Double = 1) -> String {
        switch unit {
        case "Bytes":
            return bytes(value, scale: byteScale)
        case "Bytes/Second":
            return bytes(value, scale: byteScale) + "/s"
        case "Percent":
            return number(value) + "%"
        case "Milliseconds":
            return number(value) + " ms"
        case "Seconds":
            return number(value) + " s"
        case "Microseconds":
            return number(value) + " µs"
        case "Count/Second":
            return number(value) + "/s"
        case "DPU":
            return number(value) + " DPU"
        default:
            if let unit, unit.hasSuffix("/Second") {
                return number(value) + "/s"
            }
            return number(value)
        }
    }

    private static func bytes(_ value: Double, scale: Double) -> String {
        let scaled = value / scale
        let suffix: String
        switch scale {
        case 1_000_000_000_000: suffix = "TB"
        case 1_000_000_000: suffix = "GB"
        case 1_000_000: suffix = "MB"
        case 1_000: suffix = "kB"
        default: suffix = "B"
        }
        if scale == 1 {
            return number(value) + " B"
        }
        return String(format: "%.2f %@", scaled, suffix)
    }

    private static func number(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude >= 1_000_000_000 { return String(format: "%.2fG", value / 1_000_000_000) }
        if magnitude >= 1_000_000 { return String(format: "%.2fM", value / 1_000_000) }
        if magnitude >= 1_000 { return String(format: "%.1fk", value / 1_000) }
        if magnitude >= 10 { return String(format: "%.1f", value) }
        if magnitude >= 1 { return String(format: "%.2f", value) }
        return String(format: "%.3f", value)
    }
}
