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

        guard let image = renderBitmap(view, size: CGSize(width: 1280, height: 800)) else {
            XCTFail("NSHostingView produced no bitmap")
            return
        }

        let directory = snapshotDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("metrics-populated.png")
        try writePNG(image, to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
        XCTAssertGreaterThan(size?.intValue ?? 0, 1000)
        XCTAssertGreaterThan(inkPixels(in: image, x: 0, width: 240), 200, "sidebar rendered without readable labels")
        XCTAssertGreaterThan(inkPixels(in: image, x: 240, width: 1040), 800, "chart pane rendered without traces or labels")
    }

    func testWritesALBDashboardSnapshot() async throws {
        let model = await AppClients.dashboardSnapshotModel()
        XCTAssertEqual(model.selectedDashboardID, "alb")
        XCTAssertEqual(model.dashboardState, .loaded)
        XCTAssertEqual(model.lastMetricRequests, 7)

        let view = MetricsRootView(model: model, snapshotLayout: true, animateChart: false)
            .frame(width: 1280, height: 800)

        guard let image = renderBitmap(view, size: CGSize(width: 1280, height: 800)) else {
            XCTFail("NSHostingView produced no bitmap")
            return
        }

        let directory = snapshotDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("alb-dashboard.png")
        try writePNG(image, to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertGreaterThan(inkPixels(in: image, x: 0, width: 240), 200, "dashboard list rendered without labels")
        XCTAssertGreaterThan(inkPixels(in: image, x: 240, width: 1040), 800, "dashboard panels rendered without traces or labels")
    }

    func testWritesLegendHighlightSnapshot() async throws {
        let model = await AppClients.snapshotModel()
        let highlighted = try XCTUnwrap(model.series.first?.id)
        XCTAssertGreaterThanOrEqual(model.series.count, 2)

        let view = SeriesChartView(
            series: model.series,
            period: model.chartPeriodSeconds,
            plotHeight: 280,
            highlightedSeriesID: highlighted
        )
        .padding(16)
        .background(InstrumentTheme.slate)
        .frame(width: 900, height: 360)

        guard let image = renderBitmap(view, size: CGSize(width: 900, height: 360)) else {
            XCTFail("NSHostingView produced no bitmap")
            return
        }

        let directory = snapshotDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("legend-highlight.png")
        try writePNG(image, to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertGreaterThan(inkPixels(in: image, x: 0, width: 900), 400, "highlighted chart rendered without traces or labels")
    }

    private func inkPixels(in image: CGImage, x: Int, width: Int) -> Int {
        let sampleWidth = min(width, image.width - x)
        let sampleHeight = image.height
        guard sampleWidth > 0, sampleHeight > 0 else { return 0 }
        var pixels = [UInt8](repeating: 0, count: sampleWidth * sampleHeight * 4)
        guard let context = CGContext(
            data: &pixels,
            width: sampleWidth,
            height: sampleHeight,
            bitsPerComponent: 8,
            bytesPerRow: sampleWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return 0 }
        context.draw(image, in: CGRect(x: -x, y: 0, width: image.width, height: image.height))
        var count = 0
        for index in stride(from: 0, to: pixels.count, by: 16) {
            let red = Int(pixels[index])
            let green = Int(pixels[index + 1])
            let blue = Int(pixels[index + 2])
            if red + green + blue > 280 { count += 1 }
        }
        return count
    }

    private func renderBitmap<Content: View>(_ view: Content, size: CGSize) -> CGImage? {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: hosting.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            window.close()
            return nil
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.close()
        return rep.cgImage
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
