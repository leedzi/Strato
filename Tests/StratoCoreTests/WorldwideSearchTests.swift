import XCTest
@testable import StratoCore

final class WorldwideSearchTests: XCTestCase {
    func testBusyHongKongAirspaceCannotCrowdOutWorldwide45MinuteCandidates() {
        let local = (0..<650).map { i in
            AircraftState(hex: "hk\(i)", callsign: "CPA\(i)", lat: 22.3, lon: 114.1,
                          altitudeFt: 26000, groundSpeedKt: 350, verticalRateFpm: -700,
                          positionTime: Fixtures.t0, source: .opensky)
        }
        let distant = [Fixtures.lhr, Fixtures.jfk, Fixtures.hnd].map {
            AircraftState(hex: $0.code, callsign: "BAW123", lat: $0.lat, lon: $0.lon,
                          altitudeFt: 33000, groundSpeedKt: 400, verticalRateFpm: 0,
                          positionTime: Fixtures.t0, source: .opensky)
        }
        let first = Matching.candidates(from: local + distant, targetMinutes: 45, destination: nil,
                                        now: Fixtures.t0, maxAge: 180, limit: 120)
        XCTAssertEqual(Set(first.map(\.hex)).count, 120)
        XCTAssertTrue(Set(distant.map(\.hex)).isSubset(of: Set(first.map(\.hex))))
    }

    func testDestinationFilterStillPrioritizesClosestETAAndIgnoresStaleReports() {
        let route = Fixtures.route(Fixtures.pvg, Fixtures.hnd)
        var near = Fixtures.nearDestination(route, km: 100, gs: 250, hex: "near")
        var far = Fixtures.nearDestination(route, km: 450, gs: 350, hex: "far")
        let inbound = Geo.bearing(far.point, Fixtures.hnd.point)
        far.trackDeg = inbound
        var outbound = far
        outbound.hex = "outbound"
        outbound.trackDeg = Geo.normalizeHeading(inbound + 180)
        near.trackDeg = nil
        var stale = near
        stale.positionTime = Fixtures.t0.addingTimeInterval(-1200)
        stale.hex = "old"
        let found = Matching.candidates(from: [far, near, stale, outbound], targetMinutes: nil, destination: Fixtures.hnd,
                                        now: Fixtures.t0, maxAge: 600, limit: 120)
        XCTAssertEqual(found.map(\.hex), ["near", "far"])
    }

    func testEmptyCallsignResponseFallsThroughToSecondFeed() async {
        struct FixtureHTTP: HTTPFetching {
            func get(_ url: URL, timeout: TimeInterval) async throws -> HTTPResult {
                let json = url.host == "api.adsb.lol"
                    ? #"{"ac":[{"hex":"abc123","flight":"BAW123","lat":51.2,"lon":0.6,"alt_baro":34000,"gs":460.0}]}"#
                    : #"{"ac":[]}"#
                return HTTPResult(status: 200, data: Data(json.utf8), retryAfter: nil)
            }
        }
        let client = ADSBClient(http: FixtureHTTP(), minInterval: 0)
        let hits = await client.aircraft(callsign: "BAW123")
        XCTAssertEqual(hits.map(\.hex), ["abc123"])
    }
}
