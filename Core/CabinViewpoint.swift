import Foundation

/// Right-hand window looking out across the aircraft's track. Distances are in metres.
struct CabinViewpoint: Sendable {
    let center: GeoPoint
    let distance: Double
    let heading: Double
    let pitch: Double

    init(position: GeoPoint, track: Double, heightMeters: Double) {
        let height = heightMeters.isFinite ? min(max(heightMeters, 0), 18_000) : 0
        heading = Geo.normalizeHeading((track.isFinite ? track : 0) + 90)
        pitch = 54 - 10 * height / (height + 4_000)
        let radians = pitch * .pi / 180

        // At taxi height, keep enough standoff to see the runway without displacing
        // the centre of the frame into the next neighbourhood. The lift fades in cruise.
        distance = hypot(height / cos(radians), 1_500)
        center = Geo.destination(from: position, bearing: heading, distanceKm: height * tan(radians) / 1_000)
    }
}
