import XCTest
@testable import StratoCore

final class FlightDisplayMotionTests: XCTestCase {
    func testFeedCorrectionMovesContinuouslyRatherThanJumping() {
        var motion = FlightDisplayMotion()
        let origin = GeoPoint(31, 121)
        let correction = GeoPoint(31, 121.2)
        motion.reset(to: origin, at: 0)
        let firstFrame = motion.advance(toward: correction, at: 1.0 / 30)
        XCTAssertGreaterThan(Geo.distanceKm(origin, firstFrame), 0)
        XCTAssertLessThan(Geo.distanceKm(origin, firstFrame), Geo.distanceKm(origin, correction) * 0.1)
        var previous = firstFrame
        for frame in 2...60 {
            let next = motion.advance(toward: correction, at: Double(frame) / 30)
            XCTAssertLessThan(Geo.distanceKm(next, correction), Geo.distanceKm(previous, correction))
            previous = next
        }
        XCTAssertLessThan(Geo.distanceKm(previous, correction), 1)
    }

    func testFrameRatesConvergeToTheSamePosition() {
        func renderedPoint(fps: Int) -> GeoPoint {
            var motion = FlightDisplayMotion()
            motion.reset(to: GeoPoint(35, 139), at: 0)
            var last = GeoPoint(35, 139)
            for frame in 1...fps {
                last = motion.advance(toward: GeoPoint(36, 140), at: Double(frame) / Double(fps))
            }
            return last
        }
        XCTAssertLessThan(Geo.distanceKm(renderedPoint(fps: 30), renderedPoint(fps: 60)), 0.001)
    }

    func testDateLineUsesShortCrossing() {
        var motion = FlightDisplayMotion()
        motion.reset(to: GeoPoint(0, 179.9), at: 0)
        let point = motion.advance(toward: GeoPoint(0, -179.9), at: 0.5)
        XCTAssertGreaterThan(abs(point.lon), 179.8)
        XCTAssertLessThan(Geo.distanceKm(GeoPoint(0, 179.9), point), 23)
    }

    func testResumingAfterBackgroundUsesCurrentFix() {
        var motion = FlightDisplayMotion()
        motion.reset(to: GeoPoint(31, 121), at: 0)
        let current = GeoPoint(32, 123)
        XCTAssertEqual(motion.advance(toward: current, at: 180), current)
    }
}
