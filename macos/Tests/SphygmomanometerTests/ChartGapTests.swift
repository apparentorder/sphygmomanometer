import XCTest
@testable import SphygmomanometerCore

final class ChartGapTests: XCTestCase {
    func testConnectsAcrossOneMissingPeriod() {
        let points = samples([0, 60, 180, 240])
        let segments = ChartGaps.segments(points, period: 60)
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments[0].map(\.value), [0, 1, 2, 3])
    }

    func testBreaksWhenMoreThanOnePeriodIsMissing() {
        let points = samples([0, 60, 240, 300])
        let segments = ChartGaps.segments(points, period: 60)
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].map(\.value), [0, 1])
        XCTAssertEqual(segments[1].map(\.value), [2, 3])
    }

    func testLeavesALoneSampleAsItsOwnSegment() {
        let points = samples([0, 60, 300])
        let segments = ChartGaps.segments(points, period: 60)
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[1].map(\.value), [2])
    }

    private func samples(_ offsets: [TimeInterval]) -> [Datapoint] {
        offsets.enumerated().map { index, offset in
            Datapoint(timestamp: Date(timeIntervalSince1970: offset), value: Double(index))
        }
    }
}
