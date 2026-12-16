import MapKit
import SwiftUI

/// A separate, noninteractive camera keeps the user's radar zoom and bearing intact.
struct CabinSatelliteView: UIViewRepresentable {
    let session: FocusSession
    let provider: MapProvider
    let clock: @Sendable () -> Date
    let fieldElevation: Int
    let reduceMotion: Bool
    @Binding var status: CabinImageryStatus

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = false
        map.showsScale = false
        map.isUserInteractionEnabled = false
        map.delegate = context.coordinator
        context.coordinator.attach(map)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.source = self
    }

    static func dismantleUIView(_ map: MKMapView, coordinator: Coordinator) {
        coordinator.stop()
        map.delegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        var source: CabinSatelliteView
        private weak var map: MKMapView?
        private var link: CADisplayLink?
        private var tiles: SatelliteTileOverlay?
        private var generation = 0
        private var consecutiveFailures = 0
        private var loadingSince: CFTimeInterval?
        private var coverage: [MKMapRect] = []
        private var coveredSince: CFTimeInterval?
        private var motion = FlightDisplayMotion()
        private var lastFrame: CFTimeInterval?
        private var bearing = 0.0
        private var height = 0.0
        private var lastCamera: MKMapCamera?

        init(_ source: CabinSatelliteView) { self.source = source }

        func attach(_ map: MKMapView) {
            self.map = map
            let link = CADisplayLink(target: self, selector: #selector(render(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        func stop() {
            generation += 1
            link?.invalidate()
            link = nil
            map = nil
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tile = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: tile) }
            return MKOverlayRenderer(overlay: overlay)
        }

        @objc private func render(_ link: CADisplayLink) {
            guard let map, map.window != nil, !map.bounds.isEmpty,
                  UIApplication.shared.applicationState == .active else {
                lastFrame = nil
                return
            }
            let time = link.timestamp
            if source.status != .ready, !coverage.isEmpty {
                checkCoverage(map, time: time)
            }
            if let loadingSince, time - loadingSince > 18, source.status == .loading {
                source.status = .unavailable
            }
            let elapsed = lastFrame.map { time - $0 } ?? 10
            if source.reduceMotion && elapsed < 1 { return }
            lastFrame = time
            let session = source.session
            let now = source.clock()
            var state = session.flight.state
            let location: GeoPoint
            if session.flight.isSimulated {
                state = SimFlight.state(route: session.route, landing: session.estimatedLanding, at: now,
                                        hex: state.hex, callsign: session.flight.callsign)
                location = state.point
            } else {
                location = session.position(at: now)
            }
            let track = state.trackDeg ?? Geo.bearing(location, session.route.destination.point)
            let altitude = state.altitudeFt.map { max(0, Double($0 - source.fieldElevation) * 0.3048) }
            let desiredHeight = state.onGround ? 0 : (altitude ?? 3000)
            if elapsed >= 2 || source.reduceMotion {
                motion.reset(to: location, at: time)
                bearing = track
                height = desiredHeight
                lastCamera = nil
            } else {
                let fraction = 1 - exp(-elapsed / 0.75)
                bearing += (Geo.normalizeHeading(track - bearing + 180) - 180) * fraction
                height += (desiredHeight - height) * fraction
            }
            let position = motion.advance(toward: location, at: time)
            let view = CabinViewpoint(position: position, track: bearing, heightMeters: height)
            let overlay = imagery(on: map, at: view.center)
            let center = ChinaRegion.displayPoint(view.center, gcjActive: overlay.usesGCJInChina)
            let coordinate = CLLocationCoordinate2D(latitude: center.lat, longitude: center.lon)
            guard CLLocationCoordinate2DIsValid(coordinate) else { return }
            if let previous = lastCamera,
               abs(previous.heading - view.heading) < 0.015,
               abs(previous.centerCoordinateDistance - view.distance) < view.distance * 0.0002 {
                let last = previous.centerCoordinate
                let displacement = Geo.distanceKm(GeoPoint(last.latitude, last.longitude), center) * 1000
                if displacement < view.distance * 0.00015 { return }
            }
            let camera = MKMapCamera(lookingAtCenter: coordinate, fromDistance: view.distance,
                                     pitch: view.pitch, heading: view.heading)
            map.setCamera(camera, animated: false)
            lastCamera = camera
        }

        /// A single decoded tile can cover just one corner. Check the moving window,
        /// then allow MapKit to present those tiles before removing the loading layer.
        private func checkCoverage(_ map: MKMapView, time: CFTimeInterval) {
            for x in [0.18, 0.5, 0.82] as [CGFloat] {
                for y in [0.12, 0.5, 0.88] as [CGFloat] {
                    let sample = CGPoint(x: x * map.bounds.width, y: y * map.bounds.height)
                    let point = MKMapPoint(map.convert(sample, toCoordinateFrom: map))
                    guard coverage.contains(where: { $0.contains(point) }) else {
                        coveredSince = nil
                        return
                    }
                }
            }
            if let coveredSince {
                if time - coveredSince > 0.4 {
                    source.status = .ready
                    coverage.removeAll()
                }
            } else {
                coveredSince = time
            }
        }

        private func imagery(on map: MKMapView, at point: GeoPoint) -> SatelliteTileOverlay {
            let zone: SatelliteTileOverlay.Zone = ChinaRegion.contains(point) ? .china : .world
            let provider: MapProvider = source.provider.usesTiles ? source.provider : .auto
            if let tiles, tiles.zone == zone, tiles.provider == provider { return tiles }
            generation += 1
            let token = generation
            consecutiveFailures = 0
            coverage.removeAll()
            coveredSince = nil
            loadingSince = CACurrentMediaTime()
            source.status = .loading
            if let tiles { map.removeOverlay(tiles) }
            let layer = SatelliteTileOverlay(provider: provider, zone: zone, imageryOnly: true) { [weak self] rect in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == token else { return }
                    if let rect {
                        self.consecutiveFailures = 0
                        guard self.source.status != .ready else { return }
                        self.coverage.append(rect)
                        if self.coverage.count > 128 { self.coverage.removeFirst() }
                    } else {
                        self.consecutiveFailures += 1
                        if self.consecutiveFailures == 4 && self.source.status != .ready {
                            self.source.status = .unavailable
                        }
                    }
                }
            }
            tiles = layer
            map.addOverlay(layer, level: .aboveLabels)
            return layer
        }
    }
}
