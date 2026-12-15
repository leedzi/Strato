import Foundation

/// Smooths newly received position corrections without tying movement to the feed's poll interval.
/// Exponential interpolation has the same response at 30 Hz and 60 Hz and takes the short route
/// across the date line. The model's authoritative position and landing calculations are unchanged.
struct FlightDisplayMotion {
    static let defaultCameraDistance: Double = 80_000

    private(set) var point: GeoPoint?
    private var lastTime: TimeInterval?

    mutating func reset(to point: GeoPoint, at time: TimeInterval) {
        self.point = point
        lastTime = time
    }

    mutating func advance(toward target: GeoPoint, at time: TimeInterval, response: TimeInterval = 0.65) -> GeoPoint {
        guard let previous = point, let previousTime = lastTime else {
            reset(to: target, at: time)
            return target
        }
        guard time > previousTime else { return previous }
        let elapsed = time - previousTime
        // A resumed app must not animate through minutes of unrendered flight.
        guard elapsed < 2 else {
            reset(to: target, at: time)
            return target
        }
        let fraction = response > 0 ? 1 - exp(-elapsed / response) : 1
        let next = Geo.interpolate(previous, target, fraction)
        point = next
        lastTime = time
        return next
    }
}
