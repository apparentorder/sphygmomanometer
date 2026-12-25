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

    public init(metric: MetricDescriptor, statistic: String, label: String? = nil) {
        self.metric = metric
        self.statistic = statistic
        self.label = label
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

    public init(
        id: String,
        title: String,
        namespace: String,
        metricName: String,
        statistic: Statistic,
        statisticTitle: String? = nil,
        queries: [DashboardPanelQuery] = [],
        bodyText: String? = nil,
        unsupportedNote: String? = nil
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
        alb,
        cloudfront,
        ec2,
        lambda,
        rds,
        overview,
    ]

    public static func dashboard(id: String) -> DashboardDefinition? {
        all.first { $0.id == id }
    }

    public static func metrics(for panel: DashboardPanel, in catalog: [MetricDescriptor]) -> [MetricDescriptor] {
        catalog.filter { $0.namespace == panel.namespace && $0.name == panel.metricName }
            .sorted { $0.id < $1.id }
    }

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
        summary: "Requests, bytes, and error rates by distribution. CloudWatch stores these in us-east-1.",
        panels: [
            panel("cloudfront-requests", "Requests", "AWS/CloudFront", "Requests", .sum),
            panel("cloudfront-bytes-down", "Bytes downloaded", "AWS/CloudFront", "BytesDownloaded", .sum),
            panel("cloudfront-bytes-up", "Bytes uploaded", "AWS/CloudFront", "BytesUploaded", .sum),
            panel("cloudfront-4xx", "4xx error rate", "AWS/CloudFront", "4xxErrorRate", .average),
            panel("cloudfront-5xx", "5xx error rate", "AWS/CloudFront", "5xxErrorRate", .average),
            panel("cloudfront-errors", "Total error rate", "AWS/CloudFront", "TotalErrorRate", .average),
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
        summary: "Database CPU, connections, and free storage",
        panels: [
            panel("rds-cpu", "CPU utilization", "AWS/RDS", "CPUUtilization", .average),
            panel("rds-connections", "Connections", "AWS/RDS", "DatabaseConnections", .average),
            panel("rds-storage", "Free storage", "AWS/RDS", "FreeStorageSpace", .average),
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
