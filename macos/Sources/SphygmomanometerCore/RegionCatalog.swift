import Foundation

public enum RegionCatalog {
    public static let all: [AwsRegion] = [
        AwsRegion(id: "us-east-1", partition: .commercial, displayName: "US East (N. Virginia)"),
        AwsRegion(id: "us-east-2", partition: .commercial, displayName: "US East (Ohio)"),
        AwsRegion(id: "us-west-1", partition: .commercial, displayName: "US West (N. California)"),
        AwsRegion(id: "us-west-2", partition: .commercial, displayName: "US West (Oregon)"),
        AwsRegion(id: "eu-west-1", partition: .commercial, displayName: "Europe (Ireland)"),
        AwsRegion(id: "eu-central-1", partition: .commercial, displayName: "Europe (Frankfurt)"),
        AwsRegion(id: "ap-southeast-1", partition: .commercial, displayName: "Asia Pacific (Singapore)"),
        AwsRegion(id: "ap-northeast-1", partition: .commercial, displayName: "Asia Pacific (Tokyo)"),
        AwsRegion(id: "eusc-de-east-1", partition: .eusc, displayName: "EU Sovereign Cloud (Germany)"),
    ]

    public static func region(id: String) -> AwsRegion? {
        all.first { $0.id == id }
    }

    /// CloudFront publishes metrics in the partition's primary region.
    public static func cloudFrontRegion(for regionID: String?) -> String {
        switch regionID.flatMap({ region(id: $0)?.partition }) ?? .commercial {
        case .commercial: "us-east-1"
        case .eusc: "eusc-de-east-1"
        case .china: "cn-north-1"
        case .usGov: "us-gov-west-1"
        }
    }
}
