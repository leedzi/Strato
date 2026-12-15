import MapKit
import SwiftUI
import UIKit

// MARK: - Artwork

@MainActor
enum PlaneArt {
    /// A top-down airliner pointing up (north), drawn in a 100×100 box.
    static func path(in size: CGFloat) -> UIBezierPath {
        let k = size / 100
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * k, y: y * k) }
        let path = UIBezierPath()
        path.move(to: p(50, 3))
        path.addCurve(to: p(55, 14), controlPoint1: p(53, 5), controlPoint2: p(55, 9))
        path.addLine(to: p(55, 38))
        path.addLine(to: p(97, 60))
        path.addLine(to: p(97, 66))
        path.addLine(to: p(55, 56))
        path.addLine(to: p(54.5, 80))
        path.addLine(to: p(70, 91))
        path.addLine(to: p(70, 95))
        path.addLine(to: p(52, 90))
        path.addLine(to: p(50, 97))
        path.addLine(to: p(48, 90))
        path.addLine(to: p(30, 95))
        path.addLine(to: p(30, 91))
        path.addLine(to: p(45.5, 80))
        path.addLine(to: p(45, 56))
        path.addLine(to: p(3, 66))
        path.addLine(to: p(3, 60))
        path.addLine(to: p(45, 38))
        path.addLine(to: p(45, 14))
        path.addCurve(to: p(50, 3), controlPoint1: p(45, 9), controlPoint2: p(47, 5))
        path.close()
        return path
    }

    private static var cache: [String: UIImage] = [:]

    static func image(size: CGFloat, fill: UIColor, glow: Bool) -> UIImage {
        let key = "\(Int(size))-\(fill.description)-\(glow)"
        if let hit = cache[key] { return hit }
        let pad: CGFloat = glow ? 8 : 3
        let canvas = CGSize(width: size + pad * 2, height: size + pad * 2)
        let image = UIGraphicsImageRenderer(size: canvas).image { ctx in
            let c = ctx.cgContext
            c.translateBy(x: pad, y: pad)
            let shape = path(in: size)
            c.setShadow(offset: .zero, blur: glow ? 7 : 2.5, color: (glow ? fill.withAlphaComponent(0.9) : UIColor.black.withAlphaComponent(0.7)).cgColor)
            fill.setFill()
            shape.fill()
            c.setShadow(offset: .zero, blur: 0, color: nil)
            UIColor.black.withAlphaComponent(0.55).setStroke()
            shape.lineWidth = max(0.8, size / 30)
            shape.stroke()
        }
        cache[key] = image
        return image
    }
}

// MARK: - Annotations

final class PlaneAnnotation: NSObject, MKAnnotation {
    @objc dynamic var coordinate: CLLocationCoordinate2D
    var flight: LiveFlight
    var isFocus = false

    init(flight: LiveFlight, coordinate: CLLocationCoordinate2D) {
        self.flight = flight
        self.coordinate = coordinate
    }
}

final class AirportAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let code: String
    let isDestination: Bool

    init(coordinate: CLLocationCoordinate2D, code: String, isDestination: Bool) {
        self.coordinate = coordinate
        self.code = code
        self.isDestination = isDestination
    }
}

final class PlaneView: MKAnnotationView {
    static let reuseID = "plane"
    private let icon = UIImageView()
    private let label = UILabel()
    private var styleKey = ""

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        backgroundColor = .clear
        collisionMode = .circle
        displayPriority = .required
        icon.contentMode = .center
        addSubview(icon)
        label.font = .monospacedSystemFont(ofSize: 10.5, weight: .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.backgroundColor = UIColor.black.withAlphaComponent(0.72)
        label.layer.cornerRadius = 6
        label.layer.masksToBounds = true
        addSubview(label)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { return nil }

    func apply(_ a: PlaneAnnotation, mapHeading: Double) {
        let wide = AircraftTypes.isWidebody(code: a.flight.state.typeCode, category: a.flight.state.category)
        let size: CGFloat = a.isFocus ? 34 : (wide ? 24 : 20)
        let key = "\(a.isFocus)-\(wide)"
        if key != styleKey {
            styleKey = key
            let color = a.isFocus ? UIColor(red: 0.36, green: 0.78, blue: 1, alpha: 1) : UIColor(red: 1, green: 0.82, blue: 0.25, alpha: 1)
            icon.image = PlaneArt.image(size: size, fill: color, glow: a.isFocus)
            icon.bounds = CGRect(origin: .zero, size: icon.image?.size ?? .zero)
            icon.center = CGPoint(x: bounds.midX, y: bounds.midY)
            zPriority = a.isFocus ? .max : .defaultUnselected
        }
        let degrees = (a.flight.state.trackDeg ?? 0) - mapHeading
        icon.transform = CGAffineTransform(rotationAngle: CGFloat(degrees * .pi / 180))
        label.isHidden = !a.isFocus
        if a.isFocus {
            label.text = a.flight.displayNumber
            let width = max(46, label.intrinsicContentSize.width + 12)
            label.frame = CGRect(x: bounds.midX - width / 2, y: bounds.maxY + 2, width: width, height: 17)
        }
        accessibilityLabel = a.flight.displayNumber
        accessibilityIdentifier = "plane-\(a.flight.callsign)"
    }
}

final class AirportView: MKAnnotationView {
    static let reuseID = "airport"
    private let dot = UIView()
    private let label = UILabel()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 14, height: 14)
        isUserInteractionEnabled = false
        displayPriority = .required
        dot.frame = bounds
        dot.layer.cornerRadius = 7
        dot.layer.borderWidth = 2.5
        dot.layer.borderColor = UIColor.white.cgColor
        addSubview(dot)
        label.font = .monospacedSystemFont(ofSize: 11, weight: .heavy)
        label.textColor = .white
        label.textAlignment = .center
        label.backgroundColor = UIColor.black.withAlphaComponent(0.72)
        label.layer.cornerRadius = 6
        label.layer.masksToBounds = true
        addSubview(label)
    }

    required init?(coder: NSCoder) { return nil }

    func apply(_ a: AirportAnnotation) {
        dot.backgroundColor = a.isDestination ? UIColor(red: 0.31, green: 0.89, blue: 0.69, alpha: 1) : UIColor(white: 0.75, alpha: 1)
        label.text = a.code
        let width = label.intrinsicContentSize.width + 12
        label.frame = CGRect(x: bounds.midX - width / 2, y: -21, width: width, height: 17)
    }
}


// MARK: - Map view

/// Kept by the flight screen while the map is replaced by the cabin view.
/// It deliberately stores no live MapKit view or renderer.
@MainActor
final class FlightMapViewport {
    var camera: MKMapCamera?
}

struct FlightMapView: UIViewRepresentable {
    var provider: MapProvider
    /// Where the map opens.
    var initialCenter: GeoPoint
    var initialRadiusKm: Double = 420
    var flights: [LiveFlight]
    var focusID: String?
    /// Route drawn for the focused flight.
    var route: FlightRoute?
    /// The path actually flown while on board; empty to draw a great circle from the origin instead.
    var trail: [GeoPoint] = []
    var command: MapCommand?
    var follow = false
    var viewport: FlightMapViewport?
    var simulatedLanding: Date?
    /// Extra space the UI covers at the bottom, so "centre" means the centre of what is visible.
    var bottomInset: CGFloat = 0
    var clock: @Sendable () -> Date = { Date() }
    var onSelect: (String?) -> Void = { _ in }
    var onRegionChange: (GeoPoint, Double, Bool) -> Void = { _, _, _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.overrideUserInterfaceStyle = .dark
        map.showsCompass = false
        map.showsScale = false
        map.isPitchEnabled = true
        map.pointOfInterestFilter = .excludingAll
        map.register(PlaneView.self, forAnnotationViewWithReuseIdentifier: PlaneView.reuseID)
        map.register(AirportView.self, forAnnotationViewWithReuseIdentifier: AirportView.reuseID)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.backgroundTapped(_:)))
        tap.delegate = context.coordinator
        map.addGestureRecognizer(tap)
        if follow {
            // On return the aircraft can be far from its previous fix. Reuse only the user's
            // zoom and orientation, opening at the current position without a fly-over.
            context.coordinator.prepareFlightCamera(map)
        } else {
            let span = min(max(initialRadiusKm, 40), 3000) * 2000
            map.setRegion(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: initialCenter.lat, longitude: initialCenter.lon),
                latitudinalMeters: span, longitudinalMeters: span
            ), animated: false)
        }
        context.coordinator.attach(map)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.sync(map)
    }

    static func dismantleUIView(_ map: MKMapView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var parent: FlightMapView
        private weak var map: MKMapView?
        private var timer: Timer?
        private var displayLink: CADisplayLink?
        private var focusMotion = FlightDisplayMotion()
        private var cameraMotion = FlightDisplayMotion()
        private var motionFocusID: String?
        private var automaticCameraChange = false
        private var cameraCommandUntil: CFTimeInterval = 0
        private var followResumesAt: CFTimeInterval = 0
        private var wasVisible = false
        private var initialCamera: MKMapCamera?
        private var planes: [String: PlaneAnnotation] = [:]
        private var airports: [AirportAnnotation] = []
        private var appliedProvider: MapProvider?
        private var appliedZone: SatelliteTileOverlay.Zone?
        private var tiles: SatelliteTileOverlay?
        private var labels: LabelTileOverlay?
        private var routeOverlays: [MKOverlay] = []
        // Overlays are told apart by identity: MKPolyline is created through a factory, so
        // subclassing it to tag the two lines is not reliable.
        private var flownOverlay: MKPolyline?
        private var aheadOverlay: MKPolyline?
        private var routeKey = ""
        private var lastCommandID = -1
        private var userIsMoving = false
        private var gcj = false

        init(_ parent: FlightMapView) {
            self.parent = parent
            // The screen is already centred on the current flight. In particular, don't replay
            // a radar fit/zoom or the boarding command as the new view lays out.
            self.lastCommandID = parent.follow ? (parent.command?.id ?? -1) : -1
        }

        func prepareFlightCamera(_ map: MKMapView) {
            let saved = parent.viewport?.camera
            let center = parent.initialCenter
            let camera = MKMapCamera(lookingAtCenter: .init(latitude: center.lat, longitude: center.lon),
                                     fromDistance: saved?.centerCoordinateDistance ?? FlightDisplayMotion.defaultCameraDistance,
                                     pitch: saved?.pitch ?? 32, heading: saved?.heading ?? 0)
            initialCamera = camera
            map.setCamera(camera, animated: false)
        }

        func attach(_ map: MKMapView) {
            self.map = map
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            let target = DisplayLinkTarget(owner: self)
            let link = CADisplayLink(target: target, selector: #selector(DisplayLinkTarget.frame(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            link.add(to: .main, forMode: .common)
            link.isPaused = parent.focusID == nil
            displayLink = link
        }

        func detach() {
            saveViewport()
            timer?.invalidate()
            timer = nil
            displayLink?.invalidate()
            displayLink = nil
            map?.delegate = nil
        }

        @MainActor
        private final class DisplayLinkTarget: NSObject {
            weak var owner: Coordinator?
            init(owner: Coordinator) { self.owner = owner }
            @objc func frame(_ link: CADisplayLink) { owner?.renderFrame(at: link.timestamp) }
        }

        private func saveViewport() {
            guard initialCamera == nil, parent.viewport != nil, let map, !map.bounds.isEmpty,
                  map.camera.centerCoordinateDistance > 0 else { return }
            parent.viewport?.camera = map.camera.copy() as? MKMapCamera
        }

        private func display(_ p: GeoPoint) -> CLLocationCoordinate2D {
            let d = ChinaRegion.displayPoint(p, gcjActive: gcj)
            return CLLocationCoordinate2D(latitude: d.lat, longitude: d.lon)
        }

        private func livePoint(_ flight: LiveFlight) -> GeoPoint {
            let now = parent.clock()
            if flight.isSimulated, let landing = parent.simulatedLanding, let route = flight.route {
                return SimFlight.state(route: route, landing: landing, at: now,
                                       hex: flight.state.hex, callsign: flight.callsign).point
            }
            let age = now.timeIntervalSince(flight.state.positionTime)
            // Projection is only trusted for a short while; beyond that, hold the last known position.
            guard age > 0, age < 240 || flight.id == parent.focusID else { return flight.state.point }
            return FlightMath.projected(state: flight.state, route: flight.route, after: age)
        }

        // MARK: Sync from SwiftUI

        func sync(_ map: MKMapView) {
            applyProvider(map)
            map.layoutMargins = UIEdgeInsets(top: 0, left: 0, bottom: parent.bottomInset, right: 0)
            syncPlanes(map)
            displayLink?.isPaused = parent.focusID == nil
            if parent.focusID == nil { motionFocusID = nil }
            syncRoute(map, force: false)
            applyCommand(map)
        }

        /// Which imagery the current view calls for: Gaode while looking at mainland China, global otherwise.
        private func desiredZone(_ map: MKMapView) -> SatelliteTileOverlay.Zone {
            let c = map.centerCoordinate
            guard CLLocationCoordinate2DIsValid(c) else { return .world }
            let spanKm = map.region.span.latitudeDelta * 111
            return ChinaRegion.contains(GeoPoint(c.latitude, c.longitude)) && spanKm < 5200 ? .china : .world
        }

        private func applyProvider(_ map: MKMapView) {
            let zone: SatelliteTileOverlay.Zone = parent.provider.usesTiles ? desiredZone(map) : .world
            guard appliedProvider != parent.provider || appliedZone != zone else { return }
            let providerChanged = appliedProvider != parent.provider
            appliedProvider = parent.provider
            appliedZone = zone
            if let tiles { map.removeOverlay(tiles) }
            if let labels { map.removeOverlay(labels) }
            tiles = nil
            labels = nil
            let wasGCJ = gcj
            gcj = false
            if providerChanged {
                if parent.provider == .apple3D {
                    map.preferredConfiguration = MKHybridMapConfiguration(elevationStyle: .realistic)
                } else {
                    let config = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
                    config.pointOfInterestFilter = .excludingAll
                    map.preferredConfiguration = config
                }
            }
            if parent.provider.usesTiles {
                // Imagery goes underneath everything else that is drawn on the map.
                let overlay = SatelliteTileOverlay(provider: parent.provider, zone: zone)
                map.insertOverlay(overlay, at: 0, level: .aboveLabels)
                tiles = overlay
                gcj = overlay.usesGCJInChina
                if overlay.primary == .gaode {
                    let l = LabelTileOverlay()
                    map.insertOverlay(l, at: 1, level: .aboveLabels)
                    labels = l
                }
            }
            if gcj != wasGCJ {
                // Everything already placed was positioned for the other coordinate system.
                for a in planes.values { a.coordinate = display(livePoint(a.flight)) }
                map.removeAnnotations(airports)
                airports = []
                routeKey = ""
            }
        }

        private func syncPlanes(_ map: MKMapView) {
            var wanted: [String: LiveFlight] = [:]
            for f in parent.flights { wanted[f.id] = f }
            for (id, a) in planes where wanted[id] == nil {
                map.removeAnnotation(a)
                planes[id] = nil
            }
            let heading = map.camera.heading
            for (id, f) in wanted {
                let focus = id == parent.focusID
                if let a = planes[id] {
                    let changed = a.flight.state.positionTime != f.state.positionTime || a.isFocus != focus || a.flight.route != f.route
                    a.flight = f
                    a.isFocus = focus
                    if changed, let view = map.view(for: a) as? PlaneView { view.apply(a, mapHeading: heading) }
                } else {
                    let a = PlaneAnnotation(flight: f, coordinate: display(livePoint(f)))
                    a.isFocus = focus
                    planes[id] = a
                    map.addAnnotation(a)
                }
            }
        }

        private func syncRoute(_ map: MKMapView, force: Bool) {
            guard let id = parent.focusID, let plane = planes[id], let route = parent.route else {
                if !routeKey.isEmpty || !routeOverlays.isEmpty {
                    map.removeOverlays(routeOverlays)
                    map.removeAnnotations(airports)
                    routeOverlays = []
                    airports = []
                    routeKey = ""
                }
                return
            }
            let here = (motionFocusID == id ? focusMotion.point : nil) ?? livePoint(plane.flight)
            // Rebuild when the subject changes or the aircraft has moved enough to see.
            let key = "\(id)-\(route.origin.code)-\(route.destination.code)-\(parent.trail.count)-\(Int(here.lat * 20))-\(Int(here.lon * 20))-\(gcj)"
            guard force || key != routeKey else { return }
            let subjectChanged = !routeKey.hasPrefix("\(id)-\(route.origin.code)-\(route.destination.code)-")
            routeKey = key
            map.removeOverlays(routeOverlays)
            routeOverlays = []

            var flown: [CLLocationCoordinate2D]
            if parent.trail.count > 1 {
                // What happened before boarding is unknown: draw it as a great circle up to the first fix.
                flown = Geo.arc(route.origin.point, parent.trail[0], segments: 24).map(display) + parent.trail.map(display)
                flown.append(display(here))
            } else {
                flown = Geo.arc(route.origin.point, here, segments: 32).map(display)
            }
            let flownLine = MKPolyline(coordinates: flown, count: flown.count)
            let ahead = [display(here), display(route.destination.point)]
            let aheadLine = MKGeodesicPolyline(coordinates: ahead, count: 2)
            flownOverlay = flownLine
            aheadOverlay = aheadLine
            map.addOverlay(aheadLine, level: .aboveLabels)
            map.addOverlay(flownLine, level: .aboveLabels)
            routeOverlays = [aheadLine, flownLine]

            if subjectChanged || airports.isEmpty {
                map.removeAnnotations(airports)
                airports = [
                    AirportAnnotation(coordinate: display(route.origin.point), code: route.origin.code, isDestination: false),
                    AirportAnnotation(coordinate: display(route.destination.point), code: route.destination.code, isDestination: true)
                ]
                map.addAnnotations(airports)
            }
        }

        private func applyCommand(_ map: MKMapView) {
            guard let command = parent.command, command.id != lastCommandID else { return }
            lastCommandID = command.id
            initialCamera = nil
            cameraCommandUntil = CACurrentMediaTime() + (map.window == nil ? 0 : 0.8)
            switch command.kind {
            case .center(let point, let distance):
                let zoom = parent.follow ? min(distance, FlightDisplayMotion.defaultCameraDistance) : distance
                let camera = MKMapCamera(lookingAtCenter: display(point), fromDistance: zoom,
                                         pitch: parent.follow ? 32 : 0, heading: 0)
                map.setCamera(camera, animated: map.window != nil)
            case .fit(let points):
                guard let rect = Self.mapRect(around: points.map { ChinaRegion.displayPoint($0, gcjActive: gcj) }) else { return }
                let padding = UIEdgeInsets(top: 150, left: 50, bottom: 60, right: 50)
                map.setVisibleMapRect(rect, edgePadding: padding, animated: map.window != nil)
            }
        }

        /// Bounding map rect of some points, taking the short way round across the date line.
        static func mapRect(around points: [GeoPoint]) -> MKMapRect? {
            guard !points.isEmpty else { return nil }
            var lons = points.map { $0.lon }
            if (lons.max() ?? 0) - (lons.min() ?? 0) > 180 {
                lons = lons.map { $0 < 0 ? $0 + 360 : $0 }
            }
            let world = MKMapSize.world.width
            let xs = lons.map { ($0 + 180) / 360 * world }
            let ys = points.map { MKMapPoint(CLLocationCoordinate2D(latitude: $0.lat, longitude: 0)).y }
            guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return nil }
            let rect = MKMapRect(x: minX, y: minY, width: max(maxX - minX, world / 4000), height: max(maxY - minY, world / 4000))
            return rect.insetBy(dx: -rect.size.width * 0.08, dy: -rect.size.height * 0.08)
        }

        // MARK: Display motion

        /// Live positions are projected every frame. Feed corrections ease into that moving target,
        /// rather than letting the plane drift across the screen and recentering in visible jumps.
        private func renderFrame(at timestamp: CFTimeInterval) {
            guard let map, map.window != nil, UIApplication.shared.applicationState == .active else {
                wasVisible = false
                return
            }
            guard let id = parent.focusID, let plane = planes[id], !map.bounds.isEmpty else { return }
            // MapKit can adjust a camera applied to the zero-sized view in makeUIView.
            if let initialCamera {
                self.initialCamera = nil
                automaticCameraChange = true
                map.setCamera(initialCamera, animated: false)
                automaticCameraChange = false
            }
            let target = livePoint(plane.flight)
            let firstFrame = motionFocusID != id || !wasVisible
            if firstFrame {
                motionFocusID = id
                focusMotion.reset(to: target, at: timestamp)
            }
            wasVisible = true
            let point = focusMotion.advance(toward: target, at: timestamp)
            let coordinate = display(point)
            if coordinate.latitude != plane.coordinate.latitude || coordinate.longitude != plane.coordinate.longitude {
                plane.coordinate = coordinate
            }

            guard parent.follow else { return }
            if gestureInProgress(map) { followResumesAt = timestamp + 4 }
            guard !userIsMoving, timestamp >= followResumesAt, timestamp >= cameraCommandUntil else {
                let current = map.camera.centerCoordinate
                cameraMotion.reset(to: GeoPoint(current.latitude, current.longitude), at: timestamp)
                return
            }
            let visible = map.bounds.inset(by: map.layoutMargins)
            guard visible.width > 0, visible.height > 0 else { return }
            // Translate the map so the aircraft lies under the visible area's midpoint.
            // Convert the anchor, not the aircraft: after panning the plane may be off screen.
            let anchor = map.convert(CGPoint(x: visible.midX, y: visible.midY), toCoordinateFrom: map)
            let camera = map.camera
            guard CLLocationCoordinate2DIsValid(anchor), camera.centerCoordinateDistance > 0 else { return }
            let anchorPoint = MKMapPoint(anchor)
            let cameraPoint = MKMapPoint(camera.centerCoordinate)
            let subject = MKMapPoint(coordinate)
            let world = MKMapSize.world
            let x = (subject.x + cameraPoint.x - anchorPoint.x).truncatingRemainder(dividingBy: world.width)
            let y = min(max(subject.y + cameraPoint.y - anchorPoint.y, 0), world.height)
            let center = MKMapPoint(x: x < 0 ? x + world.width : x, y: y).coordinate
            guard CLLocationCoordinate2DIsValid(center) else { return }
            let goal = GeoPoint(center.latitude, center.longitude)
            if firstFrame { cameraMotion.reset(to: goal, at: timestamp) }
            let next = cameraMotion.advance(toward: goal, at: timestamp, response: 0.3)
            // Accumulate subpixel motion at wide zooms without slowing the close-up follow.
            let nextCenter = CLLocationCoordinate2D(latitude: next.lat, longitude: next.lon)
            let from = map.convert(camera.centerCoordinate, toPointTo: map)
            let to = map.convert(nextCenter, toPointTo: map)
            let delta = hypot(to.x - from.x, to.y - from.y)
            if delta.isFinite && delta < 0.2 { return }
            let nextCamera = MKMapCamera(lookingAtCenter: nextCenter,
                                         fromDistance: camera.centerCoordinateDistance,
                                         pitch: camera.pitch, heading: camera.heading)
            automaticCameraChange = true
            map.setCamera(nextCamera, animated: false)
            automaticCameraChange = false
        }

        // MARK: Once a second

        private func tick() {
            guard let map, map.window != nil, UIApplication.shared.applicationState == .active else { return }
            let heading = map.camera.heading
            UIView.animate(withDuration: 1, delay: 0, options: [.curveLinear, .allowUserInteraction, .beginFromCurrentState]) {
                for a in self.planes.values where !a.isFocus && !a.flight.state.onGround {
                    a.coordinate = self.display(self.livePoint(a.flight))
                }
            }
            for a in planes.values where a.isFocus {
                (map.view(for: a) as? PlaneView)?.apply(a, mapHeading: heading)
            }
            syncRoute(map, force: false)
            saveViewport()
        }

        // MARK: Delegate

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tile = overlay as? MKTileOverlay {
                let r = MKTileOverlayRenderer(tileOverlay: tile)
                if tile is LabelTileOverlay { r.alpha = 0.85 }
                return r
            }
            if let line = overlay as? MKPolyline, line === flownOverlay {
                let r = MKPolylineRenderer(polyline: line)
                r.strokeColor = UIColor(red: 0.36, green: 0.78, blue: 1, alpha: 0.95)
                r.lineWidth = 3
                r.lineCap = .round
                r.lineJoin = .round
                return r
            }
            if let line = overlay as? MKPolyline {
                let r = MKPolylineRenderer(polyline: line)
                r.strokeColor = UIColor.white.withAlphaComponent(0.8)
                r.lineWidth = 2
                r.lineDashPattern = [2, 7]
                r.lineCap = .round
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let a = annotation as? PlaneAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: PlaneView.reuseID, for: a)
                (view as? PlaneView)?.apply(a, mapHeading: mapView.camera.heading)
                return view
            }
            if let a = annotation as? AirportAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: AirportView.reuseID, for: a)
                (view as? AirportView)?.apply(a)
                return view
            }
            return nil
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard let a = view.annotation as? PlaneAnnotation else { return }
            mapView.deselectAnnotation(a, animated: false)
            parent.onSelect(a.flight.id)
        }

        private func gestureInProgress(_ map: MKMapView) -> Bool {
            let recognizers = (map.gestureRecognizers ?? []) + (map.subviews.first?.gestureRecognizers ?? [])
            return recognizers.contains { $0.state == .began || $0.state == .changed }
        }

        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            guard !automaticCameraChange else { return }
            if gestureInProgress(mapView) {
                userIsMoving = true
                followResumesAt = CACurrentMediaTime() + 4
            }
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            guard !automaticCameraChange else { return }
            let byUser = userIsMoving
            userIsMoving = false
            // MapKit may deliver a follow update after setCamera returns. The normal
            // sync and timer already refresh the provider, route and saved viewport.
            if parent.follow && !byUser && !animated { return }
            if byUser { followResumesAt = CACurrentMediaTime() + 4 }
            saveViewport()
            applyProvider(mapView)
            syncRoute(mapView, force: false)
            let heading = mapView.camera.heading
            for a in planes.values {
                (mapView.view(for: a) as? PlaneView)?.apply(a, mapHeading: heading)
            }
            let region = mapView.region
            let c = region.center
            guard CLLocationCoordinate2DIsValid(c) else { return }
            let latKm = region.span.latitudeDelta * 111.0 / 2
            let lonKm = region.span.longitudeDelta * 111.0 * cos(c.latitude * .pi / 180) / 2
            parent.onRegionChange(GeoPoint(c.latitude, c.longitude), max(latKm, lonKm), byUser)
        }

        @objc func backgroundTapped(_ recognizer: UITapGestureRecognizer) {
            guard let map else { return }
            var hit = map.hitTest(recognizer.location(in: map), with: nil)
            while let view = hit {
                if view is MKAnnotationView { return }
                hit = view.superview
            }
            parent.onSelect(nil)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
