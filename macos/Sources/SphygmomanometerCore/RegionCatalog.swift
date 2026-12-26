import Foundation

public enum RegionCatalog {
    public static let all: [AwsRegion] = [
        AwsRegion(id: "us-east-1", partition: .commercial, displayName: "US East (N. Virginia)"),
        AwsRegion(id: "us-east-2", partition: .commercial, displayName: "US East (Ohio)"),
        AwsRegion(id: "us-west-1", partition: .commercial, displayName: "US West (N. California)"),
        AwsRegion(id: "us-west-2", partition: .commercial, displayName: "US West (Oregon)"),
        AwsRegion(id: "eu-west-1", partition: .commercial, displayName: "Europe (Ireland)"),
        AwsRegion(id: "eu-west-2", partition: .commercial, displayName: "Europe (London)"),
        AwsRegion(id: "eu-west-3", partition: .commercial, displayName: "Europe (Paris)"),
        AwsRegion(id: "eu-central-1", partition: .commercial, displayName: "Europe (Frankfurt)"),
        AwsRegion(id: "eu-central-2", partition: .commercial, displayName: "Europe (Zurich)"),
        AwsRegion(id: "eu-north-1", partition: .commercial, displayName: "Europe (Stockholm)"),
        AwsRegion(id: "eu-south-1", partition: .commercial, displayName: "Europe (Milan)"),
        AwsRegion(id: "eu-south-2", partition: .commercial, displayName: "Europe (Spain)"),
        AwsRegion(id: "ap-northeast-1", partition: .commercial, displayName: "Asia Pacific (Tokyo)"),
        AwsRegion(id: "ap-northeast-2", partition: .commercial, displayName: "Asia Pacific (Seoul)"),
        AwsRegion(id: "ap-northeast-3", partition: .commercial, displayName: "Asia Pacific (Osaka)"),
        AwsRegion(id: "ap-southeast-1", partition: .commercial, displayName: "Asia Pacific (Singapore)"),
        AwsRegion(id: "ap-southeast-2", partition: .commercial, displayName: "Asia Pacific (Sydney)"),
        AwsRegion(id: "ap-southeast-3", partition: .commercial, displayName: "Asia Pacific (Jakarta)"),
        AwsRegion(id: "ap-south-1", partition: .commercial, displayName: "Asia Pacific (Mumbai)"),
        AwsRegion(id: "ap-east-1", partition: .commercial, displayName: "Asia Pacific (Hong Kong)"),
        AwsRegion(id: "ca-central-1", partition: .commercial, displayName: "Canada (Central)"),
        AwsRegion(id: "sa-east-1", partition: .commercial, displayName: "South America (São Paulo)"),
        AwsRegion(id: "me-south-1", partition: .commercial, displayName: "Middle East (Bahrain)"),
        AwsRegion(id: "af-south-1", partition: .commercial, displayName: "Africa (Cape Town)"),
        AwsRegion(id: "il-central-1", partition: .commercial, displayName: "Israel (Tel Aviv)"),
        AwsRegion(id: "mx-central-1", partition: .commercial, displayName: "Mexico (Central)"),
        AwsRegion(id: "eusc-de-east-1", partition: .eusc, displayName: "EU Sovereign Cloud (Germany)"),
        AwsRegion(id: "us-gov-west-1", partition: .usGov, displayName: "AWS GovCloud (US-West)"),
    ]

    public static func region(id: String) -> AwsRegion? {
        all.first { $0.id == id }
    }

    public static func displayName(for id: String, fallback: String) -> String {
        region(id: id)?.displayName ?? fallback
    }

    /// CloudFront publishes metrics in the partition's primary region.
    public static func cloudFrontRegion(for partition: AwsPartition) -> String {
        switch partition {
        case .commercial: "us-east-1"
        case .eusc: "eusc-de-east-1"
        case .china: "cn-north-1"
        case .usGov: "us-gov-west-1"
        }
    }

    public static func cloudFrontRegion(for regionID: String?) -> String {
        cloudFrontRegion(for: regionID.flatMap({ region(id: $0)?.partition }) ?? .commercial)
    }
}
