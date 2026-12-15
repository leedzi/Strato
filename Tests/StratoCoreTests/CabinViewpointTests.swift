import XCTest
@testable import StratoCore

final class CabinViewpointTests: XCTestCase {
    private let runway = GeoPoint(22.308, 113.918)

    func testGroundViewKeepsRunwayInFrame() {
        let view = CabinViewpoint(position: runway, track: 73, heightMeters: 0)
        XCTAssertLessThan(Geo.distanceKm(runway, view.center), 0.01)
        XCTAssertTrue((1_000...2_000).contains(view.distance))
        XCTAssertEqual(view.pitch, 54, accuracy: 0.1)
    }

    func testCruiseLooksRightFromAircraftHeight() {
        let view = CabinViewpoint(position: runway, track: 315, heightMeters: 11_000)
        XCTAssertEqual(view.heading, 45, accuracy: 0.001)
        XCTAssertEqual(Geo.bearing(runway, view.center), 45, accuracy: 0.001)
        XCTAssertTrue((9...15).contains(Geo.distanceKm(runway, view.center)))
        XCTAssertEqual(view.distance * cos(view.pitch * .pi / 180), 11_000, accuracy: 100)
    }

    func testTakeoffAndClimbTransitionWithoutZoomSteps() {
        var previous = CabinViewpoint(position: runway, track: 0, heightMeters: 0)
        for height in stride(from: 10.0, through: 12_000, by: 10) {
            let view = CabinViewpoint(position: runway, track: 0, heightMeters: height)
            XCTAssertGreaterThan(view.distance, previous.distance)
            XCTAssertLessThan(view.distance - previous.distance, 20)
            XCTAssertLessThan(abs(view.pitch - previous.pitch), 0.03)
            XCTAssertLessThan(Geo.distanceKm(previous.center, view.center), 0.015)
            previous = view
        }
        XCTAssertGreaterThan(previous.distance, 15_000)
    }

    func testRightWindowWrapsAcrossDateLine() {
        let position = GeoPoint(0, 179.99)
        let view = CabinViewpoint(position: position, track: 0, heightMeters: 10_000)
        XCTAssertTrue((-180.0 ... -179.0).contains(view.center.lon))
        XCTAssertEqual(Geo.bearing(position, view.center), 90, accuracy: 0.001)
        XCTAssertLessThan(Geo.distanceKm(position, view.center), 15)
    }

    func testMissingAndBelowGroundReadingsKeepCameraUsable() {
        for height in [-120.0, .nan, .infinity] {
            let view = CabinViewpoint(position: runway, track: .nan, heightMeters: height)
            XCTAssertEqual(view.heading, 90)
            XCTAssertTrue(view.distance.isFinite && view.distance > 0)
            XCTAssertLessThan(Geo.distanceKm(runway, view.center), 0.01)
        }
    }
}
