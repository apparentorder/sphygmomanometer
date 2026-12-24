import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import XCTest
@testable import SphygmomanometerApp
@testable import SphygmomanometerCore

@MainActor
final class MetricsSnapshotTests: XCTestCase {
    func testWritesPopulatedMetricsSnapshot() async throws {
        let model = await AppClients.snapshotModel()
        XCTAssertEqual(model.chartState, .loaded)
        XCTAssertGreaterThanOrEqual(model.series.count, 2)

        let view = MetricsRootView(model: model, snapshotLayout: true, animateChart: false)
            .frame(width: 1280, height: 800)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(width: 1280, height: 800)

        guard let image = renderer.cgImage else {
            XCTFail("ImageRenderer produced no CGImage")
            return
        }

        let directory = snapshotDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("metrics-populated.png")
        try writePNG(image, to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
        XCTAssertGreaterThan(size?.intValue ?? 0, 1000)
    }

    private func snapshotDirectory() -> URL {
        if let override = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return URL(fileURLWithPath: "/tmp/sphygmomanometer-snapshots", isDirectory: true)
    }

    private func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(domain: "SphygmomanometerTests", code: 1)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "SphygmomanometerTests", code: 2)
        }
    }
}
