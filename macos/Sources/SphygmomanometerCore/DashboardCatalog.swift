import Foundation

public enum DashboardTab: String, Hashable, Sendable, CaseIterable {
    case builtIn
    case cloudWatch

    public var title: String {
        switch self {
        case .builtIn: "Built-in"
        case .cloudWatch: "CloudWatch"
        }
    }
}

public struct DashboardPanelQuery: Hashable, Sendable {
    public var metric: MetricDescriptor
    public var statistic: String
    public var label: String?
    public var region: String?
    public var axis: YAxisSide

    public init(
        metric: MetricDescriptor,
        statistic: String,
        label: String? = nil,
        region: String? = nil,
        axis: YAxisSide = .left
    ) {
        self.metric = metric
        self.statistic = statistic
        self.label = label
        self.region = region
        self.axis = axis
    }
}

public struct DashboardPanel: Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var namespace: String
    public var metricName: String
    public var statistic: Statistic
    public var statisticTitle: String
    public var queries: [DashboardPanelQuery]
    public var bodyText: String?
    public var unsupportedNote: String?
    public var region: String?

    public init(
        id: String,
        title: String,
        namespace: String,
        metricName: String,
        statistic: Statistic,
        statisticTitle: String? = nil,
        queries: [DashboardPanelQuery] = [],
        bodyText: String? = nil,
        unsupportedNote: String? = nil,
        region: String? = nil
    ) {
        self.id = id
        self.title = title
        self.namespace = namespace
        self.metricName = metricName
        self.statistic = statistic
        self.statisticTitle = statisticTitle ?? statistic.title
        self.queries = queries
        self.bodyText = bodyText
        self.unsupportedNote = unsupportedNote
        self.region = region
    }
}

public struct DashboardDefinition: Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var summary: String
    public var panels: [DashboardPanel]

    public init(id: String, title: String, summary: String, panels: [DashboardPanel]) {
        self.id = id
        self.title = title
        self.summary = summary
        self.panels = panels
    }
}

public enum DashboardCatalog {
    public static let all: [DashboardDefinition] = [
        apigateway,
        alb,
        cloudfront,
        dynamodb,
        dsql,
        ec2,
        lambda,
        rds,
        s3,
        overview,
    ]

    public static func dashboard(id: String) -> DashboardDefinition? {
        all.first { $0.id == id }
    }

    public static func metrics(for panel: DashboardPanel, in catalog: [MetricDescriptor]) -> [MetricDescriptor] {
        catalog.filter { $0.namespace == panel.namespace && $0.name == panel.metricName }
            .sorted { $0.id < $1.id }
    }

    public static let apigateway = DashboardDefinition(
        id: "apigateway",
        title: "API Gateway",
        summary: "Requests, latency, errors, and WebSocket traffic. REST errors use 4XXError and 5XXError; HTTP APIs use 4xx and 5xx.",
        panels: [
            panel("apigateway-count", "Requests", "AWS/ApiGateway", "Count", .sum),
            panel("apigateway-latency", "Latency", "AWS/ApiGateway", "Latency", .average),
            panel("apigateway-integration", "Integration latency", "AWS/ApiGateway", "IntegrationLatency", .average),
            panel("apigateway-rest-4xx", "REST 4XX", "AWS/ApiGateway", "4XXError", .sum),
            panel("apigateway-rest-5xx", "REST 5XX", "AWS/ApiGateway", "5XXError", .sum),
            panel("apigateway-http-4xx", "HTTP 4xx", "AWS/ApiGateway", "4xx", .sum),
            panel("apigateway-http-5xx", "HTTP 5xx", "AWS/ApiGateway", "5xx", .sum),
            panel("apigateway-data", "Data processed", "AWS/ApiGateway", "DataProcessed", .sum),
            panel("apigateway-connects", "WebSocket connects", "AWS/ApiGateway", "ConnectCount", .sum),
            panel("apigateway-messages", "WebSocket messages", "AWS/ApiGateway", "MessageCount", .sum),
            panel("apigateway-client", "WebSocket client errors", "AWS/ApiGateway", "ClientError", .sum),
            panel("apigateway-integration-error", "WebSocket integration errors", "AWS/ApiGateway", "IntegrationError", .sum),
            panel("apigateway-execution", "WebSocket execution errors", "AWS/ApiGateway", "ExecutionError", .sum),
        ]
    )

    public static let alb = DashboardDefinition(
        id: "alb",
        title: "ALB overview",
        summary: "Request volume, latency, errors, and target health",
        panels: [
            panel("alb-requests", "Requests", "AWS/ApplicationELB", "RequestCount", .sum),
            panel("alb-latency", "Target response time", "AWS/ApplicationELB", "TargetResponseTime", .average),
            panel("alb-target-5xx", "Target 5xx", "AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", .sum),
            panel("alb-elb-5xx", "Load balancer 5xx", "AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count", .sum),
            panel("alb-target-4xx", "Target 4xx", "AWS/ApplicationELB", "HTTPCode_Target_4XX_Count", .sum),
            panel("alb-healthy", "Healthy hosts", "AWS/ApplicationELB", "HealthyHostCount", .average),
            panel("alb-unhealthy", "Unhealthy hosts", "AWS/ApplicationELB", "UnHealthyHostCount", .maximum),
        ]
    )

    public static let cloudfront = DashboardDefinition(
        id: "cloudfront",
        title: "CloudFront",
        summary: "Requests, bytes, and error rates by distribution. Queries the partition's primary region, us-east-1 on commercial AWS.",
        panels: [
            panel("cloudfront-requests", "Requests", "AWS/CloudFront", "Requests", .sum),
            panel("cloudfront-bytes-down", "Bytes downloaded", "AWS/CloudFront", "BytesDownloaded", .sum),
            panel("cloudfront-bytes-up", "Bytes uploaded", "AWS/CloudFront", "BytesUploaded", .sum),
            panel("cloudfront-4xx", "4xx error rate", "AWS/CloudFront", "4xxErrorRate", .average),
            panel("cloudfront-5xx", "5xx error rate", "AWS/CloudFront", "5xxErrorRate", .average),
            panel("cloudfront-errors", "Total error rate", "AWS/CloudFront", "TotalErrorRate", .average),
        ]
    )

    public static let dynamodb = DashboardDefinition(
        id: "dynamodb",
        title: "DynamoDB",
        summary: "Consumed capacity, throttles, and failed conditional writes by table",
        panels: [
            panel("dynamodb-read", "Consumed read capacity", "AWS/DynamoDB", "ConsumedReadCapacityUnits", .sum),
            panel("dynamodb-write", "Consumed write capacity", "AWS/DynamoDB", "ConsumedWriteCapacityUnits", .sum),
            panel("dynamodb-read-throttle", "Read throttle events", "AWS/DynamoDB", "ReadThrottleEvents", .sum),
            panel("dynamodb-write-throttle", "Write throttle events", "AWS/DynamoDB", "WriteThrottleEvents", .sum),
            panel("dynamodb-conditional", "Conditional check failures", "AWS/DynamoDB", "ConditionalCheckFailedRequests", .sum),
        ]
    )

    public static let dsql = DashboardDefinition(
        id: "dsql",
        title: "DSQL",
        summary: "Transactions, latency, conflicts, DPU usage, and storage by cluster",
        panels: [
            panel("dsql-transactions", "Total transactions", "AWS/AuroraDSQL", "TotalTransactions", .sum),
            panel("dsql-commit", "Commit latency", "AWS/AuroraDSQL", "CommitLatency", .average),
            panel("dsql-conflicts", "OCC conflicts", "AWS/AuroraDSQL", "OccConflicts", .sum),
            panel("dsql-timeouts", "Query timeouts", "AWS/AuroraDSQL", "QueryTimeouts", .sum),
            panel("dsql-read-dpu", "Read DPU", "AWS/AuroraDSQL", "ReadDPU", .sum),
            panel("dsql-write-dpu", "Write DPU", "AWS/AuroraDSQL", "WriteDPU", .sum),
            panel("dsql-compute-dpu", "Compute DPU", "AWS/AuroraDSQL", "ComputeDPU", .sum),
            panel("dsql-connections", "Connections", "AWS/AuroraDSQL", "ClusterConnectionCount", .average),
            panel("dsql-storage", "Cluster storage", "AWS/AuroraDSQL", "ClusterStorageSize", .average),
        ]
    )

    public static let ec2 = DashboardDefinition(
        id: "ec2",
        title: "EC2",
        summary: "CPU, network, and status checks by instance",
        panels: [
            panel("ec2-cpu", "CPU utilization", "AWS/EC2", "CPUUtilization", .average),
            panel("ec2-net-in", "Network in", "AWS/EC2", "NetworkIn", .sum),
            panel("ec2-net-out", "Network out", "AWS/EC2", "NetworkOut", .sum),
            panel("ec2-status", "Status check failed", "AWS/EC2", "StatusCheckFailed", .maximum),
        ]
    )

    public static let lambda = DashboardDefinition(
        id: "lambda",
        title: "Lambda",
        summary: "Invocations, errors, duration, throttles, and concurrency",
        panels: [
            panel("lambda-invocations", "Invocations", "AWS/Lambda", "Invocations", .sum),
            panel("lambda-errors", "Errors", "AWS/Lambda", "Errors", .sum),
            panel("lambda-duration", "Duration", "AWS/Lambda", "Duration", .average),
            panel("lambda-throttles", "Throttles", "AWS/Lambda", "Throttles", .sum),
            panel("lambda-concurrency", "Concurrent executions", "AWS/Lambda", "ConcurrentExecutions", .maximum),
        ]
    )

    public static let rds = DashboardDefinition(
        id: "rds",
        title: "RDS",
        summary: "CPU, connections, memory, storage, latency, and I/O",
        panels: [
            panel("rds-cpu", "CPU utilization", "AWS/RDS", "CPUUtilization", .average),
            panel("rds-connections", "Connections", "AWS/RDS", "DatabaseConnections", .average),
            panel("rds-memory", "Freeable memory", "AWS/RDS", "FreeableMemory", .average),
            panel("rds-storage", "Free storage", "AWS/RDS", "FreeStorageSpace", .average),
            panel("rds-read-latency", "Read latency", "AWS/RDS", "ReadLatency", .average),
            panel("rds-write-latency", "Write latency", "AWS/RDS", "WriteLatency", .average),
            panel("rds-read-iops", "Read IOPS", "AWS/RDS", "ReadIOPS", .average),
            panel("rds-write-iops", "Write IOPS", "AWS/RDS", "WriteIOPS", .average),
            panel("rds-queue", "Disk queue depth", "AWS/RDS", "DiskQueueDepth", .average),
            panel("rds-swap", "Swap usage", "AWS/RDS", "SwapUsage", .average),
        ]
    )

    public static let s3 = DashboardDefinition(
        id: "s3",
        title: "S3",
        summary: "Bucket size, object count, requests, errors, bytes, and latency. Request metrics appear after a bucket metrics configuration is enabled. Storage metrics are published once a day.",
        panels: [
            panel("s3-size", "Bucket size", "AWS/S3", "BucketSizeBytes", .average),
            panel("s3-objects", "Object count", "AWS/S3", "NumberOfObjects", .average),
            panel("s3-requests", "All requests", "AWS/S3", "AllRequests", .sum),
            panel("s3-get", "GET requests", "AWS/S3", "GetRequests", .sum),
            panel("s3-put", "PUT requests", "AWS/S3", "PutRequests", .sum),
            panel("s3-download", "Bytes downloaded", "AWS/S3", "BytesDownloaded", .sum),
            panel("s3-upload", "Bytes uploaded", "AWS/S3", "BytesUploaded", .sum),
            panel("s3-4xx", "4xx errors", "AWS/S3", "4xxErrors", .sum),
            panel("s3-5xx", "5xx errors", "AWS/S3", "5xxErrors", .sum),
            panel("s3-first-byte", "First byte latency", "AWS/S3", "FirstByteLatency", .average),
            panel("s3-latency", "Total request latency", "AWS/S3", "TotalRequestLatency", .average),
        ]
    )

    public static let overview = DashboardDefinition(
        id: "overview",
        title: "Service overview",
        summary: "A short cross-service view of traffic, errors, and saturation",
        panels: [
            panel("overview-alb-requests", "ALB requests", "AWS/ApplicationELB", "RequestCount", .sum),
            panel("overview-alb-5xx", "ALB target 5xx", "AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", .sum),
            panel("overview-ec2-cpu", "EC2 CPU", "AWS/EC2", "CPUUtilization", .average),
            panel("overview-lambda-errors", "Lambda errors", "AWS/Lambda", "Errors", .sum),
            panel("overview-rds-cpu", "RDS CPU", "AWS/RDS", "CPUUtilization", .average),
            panel("overview-cloudfront-requests", "CloudFront requests", "AWS/CloudFront", "Requests", .sum),
        ]
    )

    private static func panel(
        _ id: String,
        _ title: String,
        _ namespace: String,
        _ metricName: String,
        _ statistic: Statistic
    ) -> DashboardPanel {
        DashboardPanel(
            id: id,
            title: title,
            namespace: namespace,
            metricName: metricName,
            statistic: statistic
        )
    }
}

public struct DashboardPanelResult: Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var statistic: Statistic
    public var statisticTitle: String
    public var series: [MetricSeries]
    public var state: MetricsLoadState
    public var metricRequests: Int
    public var bodyText: String?
    public var note: String?

    public init(
        id: String,
        title: String,
        statistic: Statistic,
        statisticTitle: String? = nil,
        series: [MetricSeries] = [],
        state: MetricsLoadState = .idle,
        metricRequests: Int = 0,
        bodyText: String? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.title = title
        self.statistic = statistic
        self.statisticTitle = statisticTitle ?? statistic.title
        self.series = series
        self.state = state
        self.metricRequests = metricRequests
        self.bodyText = bodyText
        self.note = note
    }
}
