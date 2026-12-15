import SwiftUI

/// An offline view through a softly lit cabin window.
struct CabinWindowView: View {
    var cabin: CabinClass
    var state: AircraftState
    var position: GeoPoint
    var date: Date
    var fieldElevation: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var sky: Solar.Sky { Solar.sky(at: position, date: date) }
    private var animates: Bool {
        !reduceMotion && scenePhase == .active && !UserDefaults.standard.bool(forKey: "uitest")
            && (!state.onGround || (state.groundSpeedKt ?? 0) > 1)
    }

    var body: some View {
        let style = CabinWindowStyle(cabin)
        let currentSky = sky
        GeometryReader { geometry in
            let availableWidth = max(44, geometry.size.width - 22)
            let height = min(580, max(56, geometry.size.height - 42), availableWidth / style.aspect)
            let width = height * style.aspect
            VStack(spacing: 12) {
                window(style: style, sky: currentSky)
                    .frame(width: width, height: height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(spacing: 7) {
                    Image(systemName: currentSky.symbol)
                        .font(.system(size: 9, weight: .medium))
                    Text(currentSky.title)
                    Text("·").foregroundStyle(.white.opacity(0.25))
                    Text(cabin.title)
                    if let temp = state.outsideTempC {
                        Text("·").foregroundStyle(.white.opacity(0.25))
                        Text("\(temp)°C")
                    }
                    if let direction = state.windDirDeg, let speed = state.windSpeedKt {
                        Label("\(direction)° \(speed) kt", systemImage: "wind")
                    }
                }
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.74))
                .lineLimit(1)
                .minimumScaleFactor(0.76)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("舷窗")
        .accessibilityValue("\(cabin.title)，\(currentSky.title)，高度 \(Fmt.altitudeMeters(state.altitudeFt))")
        .accessibilityIdentifier("cabin-window-view")
    }

    private func window(style: CabinWindowStyle, sky: Solar.Sky) -> some View {
        ZStack {
            CabinAperture()
                .fill(style.ambient.opacity(sky == .night ? 0.14 : 0.20))
                .blur(radius: 30)
                .padding(-23)

            // The shell, bevel and rubber seal are separate surfaces; the glass is recessed.
            CabinAperture()
                .fill(LinearGradient(colors: style.shell, startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(0.55), radius: 18, x: 2, y: 13)
                .overlay {
                    CabinAperture()
                        .stroke(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.03), .black.opacity(0.32)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                }

            CabinAperture()
                .fill(LinearGradient(colors: [Color(rgb: 0x232B35), Color(rgb: 0x65717D), Color(rgb: 0x27313E)], startPoint: .top, endPoint: .bottom))
                .padding(10)

            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !animates)) { context in
                let seconds = animates ? context.date.timeIntervalSinceReferenceDate : 0
                CabinScenery(state: state, sky: sky, seconds: seconds, fieldElevation: fieldElevation)
            }
                .clipShape(CabinAperture())
                .overlay {
                    CabinAperture()
                        .stroke(.black.opacity(0.62), lineWidth: 5)
                        .clipShape(CabinAperture())
                }
                .overlay {
                    CabinAperture()
                        .stroke(LinearGradient(colors: [.black.opacity(0.75), .clear, .white.opacity(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
                }
                .padding(15)
        }
    }

}

/// Flatter sides and broad shoulders, as on an aircraft window rather than a capsule.
private struct CabinAperture: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: point(0.5, 0))
        path.addCurve(to: point(0.96, 0.18), control1: point(0.81, 0), control2: point(0.94, 0.045))
        path.addCurve(to: point(0.98, 0.76), control1: point(1.005, 0.34), control2: point(0.995, 0.61))
        path.addCurve(to: point(0.5, 1), control1: point(0.965, 0.935), control2: point(0.80, 1))
        path.addCurve(to: point(0.02, 0.76), control1: point(0.20, 1), control2: point(0.035, 0.935))
        path.addCurve(to: point(0.04, 0.18), control1: point(0.005, 0.61), control2: point(-0.005, 0.34))
        path.addCurve(to: point(0.5, 0), control1: point(0.06, 0.045), control2: point(0.19, 0))
        path.closeSubpath()
        return path
    }

}

private struct CabinWindowStyle {
    let aspect: CGFloat
    let shell: [Color]
    let ambient: Color

    init(_ cabin: CabinClass) {
        switch cabin {
        case .economy:
            aspect = 0.76
            shell = [Color(rgb: 0xB4BCC2), Color(rgb: 0x87929C), Color(rgb: 0x465563)]
            ambient = Color(rgb: 0x91B4D2)
        case .premium:
            aspect = 0.78
            shell = [Color(rgb: 0xC6CBCB), Color(rgb: 0xA0ABA9), Color(rgb: 0x566566)]
            ambient = Color(rgb: 0xB2D0CA)
        case .business:
            aspect = 0.80
            shell = [Color(rgb: 0xD6CCBA), Color(rgb: 0xB3A794), Color(rgb: 0x736E65)]
            ambient = Color(rgb: 0xDAC4A0)
        case .first:
            aspect = 0.82
            shell = [Color(rgb: 0xE6DDCB), Color(rgb: 0xC5B69D), Color(rgb: 0x897960)]
            ambient = Color(rgb: 0xF0D8A7)
        }
    }
}

private struct CabinScenery: View {
    let state: AircraftState
    let sky: Solar.Sky
    let seconds: TimeInterval
    let fieldElevation: Int

    var body: some View {
        Canvas(opaque: true) { context, size in
            draw(in: context, size: size)
        }
        .accessibilityHidden(true)
    }

    private var palette: [Color] {
        switch sky {
        case .day: return [Color(rgb: 0x2464A3), Color(rgb: 0x72AEDD), Color(rgb: 0xC2DDEA), Color(rgb: 0xEDF0E9)]
        case .sunrise: return [Color(rgb: 0x263F68), Color(rgb: 0x8095AF), Color(rgb: 0xF2C1A5), Color(rgb: 0xF4DAB5)]
        case .sunset: return [Color(rgb: 0x263451), Color(rgb: 0x7C7895), Color(rgb: 0xDB9B8E), Color(rgb: 0xEBC5A6)]
        case .night: return [Color(rgb: 0x071222), Color(rgb: 0x132840), Color(rgb: 0x34536D), Color(rgb: 0x526779)]
        }
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let w = size.width
        let h = size.height
        let relativeHeight = state.altitudeFt.map { Double($0) - Double(fieldElevation) }
        let feet = state.onGround ? 0.0 : max(0, relativeHeight ?? 24000)
        let altitude = CGFloat(min(feet / 40000, 1))
        let horizon = h * (0.54 - altitude * 0.10)
        let night = sky == .night

        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(stops: [
                .init(color: palette[0], location: 0),
                .init(color: palette[1], location: 0.40),
                .init(color: palette[2], location: 0.66),
                .init(color: palette[3], location: 1)
            ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))

        if night { drawStars(in: context, size: size) }

        // The horizon is a soft band of atmosphere instead of a sharp artificial outline.
        let glow: Color = night ? Color(rgb: 0xA5BBD0).opacity(0.12) : Color(rgb: 0xFFE6C4).opacity(sky == .day ? 0.20 : 0.50)
        context.fill(Path(ellipseIn: CGRect(x: -w * 0.6, y: horizon - h * 0.18, width: w * 2.2, height: h * 0.46)), with: .radialGradient(
            Gradient(colors: [glow, .clear]), center: CGPoint(x: w * 0.68, y: horizon), startRadius: 0, endRadius: w * 0.95))

        if sky == .sunrise || sky == .sunset {
            let sun = CGRect(x: w * 0.70, y: horizon - w * 0.035, width: w * 0.065, height: w * 0.065)
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 2))
                layer.fill(Path(ellipseIn: sun.insetBy(dx: -3, dy: -3)), with: .color(Color(rgb: 0xFFF1D1).opacity(0.28)))
            }
            context.fill(Path(ellipseIn: sun), with: .color(Color(rgb: 0xFFF1D1).opacity(0.72)))
        }

        var world = context
        world.translateBy(x: w * 0.5, y: h * 0.5)
        world.rotate(by: .degrees(-min(max(finite(state.rollDeg, fallback: 0), -4), 4)))
        world.translateBy(x: -w * 0.5, y: -h * 0.5)
        let cloudCover = min(1, max(0, (feet - 1200) / 4800))
        if cloudCover < 1 {
            var airport = world
            airport.opacity = 1 - cloudCover
            drawAirfield(in: airport, size: size, horizon: horizon, feet: feet)
        }
        if cloudCover > 0 {
            var clouds = world
            clouds.opacity = cloudCover
            drawCloudSea(in: clouds, size: size, horizon: horizon, altitude: altitude)
        }
        drawWing(in: context, size: size)
        drawGlass(in: context, size: size)
    }

    private func drawStars(in context: GraphicsContext, size: CGSize) {
        for index in 0..<35 {
            let x = size.width * CGFloat(noise(index, salt: 17))
            let y = size.height * CGFloat(noise(index, salt: 83)) * 0.44
            let radius: CGFloat = index.isMultiple(of: 9) ? 0.8 : 0.45
            let brightness = 0.16 + noise(index, salt: 51) * 0.32
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(brightness)))
        }
    }

    private func drawAirfield(in context: GraphicsContext, size: CGSize, horizon: CGFloat, feet: Double) {
        let w = size.width
        let h = size.height
        let night = sky == .night
        let distance = CGFloat(1 / (1 + feet / 950))
        let floor = CGRect(x: -w * 0.2, y: horizon, width: w * 1.4, height: h * 0.65)
        let apron = night ? [Color(rgb: 0x364961), Color(rgb: 0x182536), Color(rgb: 0x0B1421)]
                          : [Color(rgb: 0xB4C0BC), Color(rgb: 0x778480), Color(rgb: 0x616D74)]
        context.fill(Path(floor), with: .linearGradient(
            Gradient(colors: apron), startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: h)))

        // Terminal buildings only occupy the thin strip at the horizon.
        let facade = night ? Color(rgb: 0x223349) : Color(rgb: 0x84959F)
        for index in 0..<12 {
            let x = w * (CGFloat(index) * 0.13 - 0.26)
            let height = h * distance * CGFloat(0.012 + noise(index, salt: 84) * 0.022)
            let block = CGRect(x: x, y: horizon - height, width: w * 0.131, height: height)
            context.fill(Path(block), with: .color(facade.opacity(0.7)))
            let windows = CGRect(x: x + 1, y: block.minY + height * 0.3, width: w * 0.09, height: height * 0.2)
            context.fill(Path(windows), with: .color(night ? Color(rgb: 0xFFD799).opacity(0.7) : .white.opacity(0.49)))
        }
        let towerHeight = h * 0.082 * distance
        let tower = CGRect(x: w * 0.31, y: horizon - towerHeight, width: w * 0.018 * distance, height: towerHeight)
        context.fill(Path(tower), with: .color(facade))
        let top = CGRect(x: tower.midX - tower.width * 1.5, y: tower.minY, width: tower.width * 3, height: towerHeight * 0.23)
        context.fill(Path(top), with: .color(facade))
        context.fill(Path(top.insetBy(dx: 0, dy: top.height * 0.33)), with: .color(.white.opacity(0.7)))
        drawLight(in: context, at: CGPoint(x: tower.midX, y: tower.minY), color: Color(rgb: 0xFF5642), radius: distance)

        // Nearby taxiway lights move faster than the far row along the apron.
        for row in 0..<3 {
            let depth = CGFloat(row * row)
            let y = horizon + h * (0.023 + depth * 0.047) * distance
            let spacing = w * max(0.018, (0.055 + depth * 0.04) * distance)
            let shift = CGFloat(unit(seconds / (7 - Double(row)))) * spacing
            let hue = row == 0 ? Color(rgb: 0xFFDB94) : Color(rgb: 0x62BFFF)
            let paint = CGRect(x: -w * 0.2, y: y, width: w * 1.4, height: max(0.6, h * 0.006 * depth * distance))
            context.fill(Path(paint), with: .color(.white.opacity(night ? 0.08 : 0.23)))
            let count = min(80, Int(w * 1.4 / max(1, spacing)) + 1)
            for i in -1...count {
                let p = CGPoint(x: CGFloat(i) * spacing - w * 0.2 + shift, y: y)
                let radius = (0.68 + depth * 0.27) * distance
                drawLight(in: context, at: p, color: hue, radius: radius)
            }
        }
    }

    private func drawLight(in context: GraphicsContext, at center: CGPoint, color: Color, radius: CGFloat) {
        let r = max(0.32, radius)
        let point = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
        if sky != .day {
            let halo = Path(ellipseIn: point.insetBy(dx: -r * 6, dy: -r * 6))
            context.fill(halo, with: .radialGradient(Gradient(colors: [color.opacity(0.62), .clear]),
                                                    center: center, startRadius: 0, endRadius: r * 7))
        }
        context.fill(Path(ellipseIn: point), with: .color(color))
    }

    private func drawCloudSea(in context: GraphicsContext, size: CGSize, horizon: CGFloat, altitude: CGFloat) {
        let w = size.width
        let h = size.height
        let night = sky == .night
        // A changing ground speed must not alter the phase of every cloud at once.
        let drift = seconds / 88
        let lower = horizon + h * 0.10

        var base = Path()
        base.move(to: CGPoint(x: -w * 0.5, y: lower))
        for step in 0...50 {
            let x = CGFloat(step) / 50 * w * 2 - w * 0.5
            let wave = sin(Double(step) * 0.31) * 0.006 + sin(Double(step) * 0.77) * 0.003
            base.addLine(to: CGPoint(x: x, y: lower + h * CGFloat(wave)))
        }
        base.addLine(to: CGPoint(x: w * 1.5, y: h * 1.3))
        base.addLine(to: CGPoint(x: -w * 0.5, y: h * 1.3))
        base.closeSubpath()
        context.fill(base, with: .linearGradient(Gradient(colors: [
            (night ? Color(rgb: 0x7C94A7) : Color(rgb: 0xEDF0EB)).opacity(0.18),
            (night ? Color(rgb: 0x40536C) : Color(rgb: 0xD5E3E9)).opacity(0.82)
        ]), startPoint: CGPoint(x: 0, y: lower), endPoint: CGPoint(x: 0, y: h)))

        for band in 0..<3 {
            let depth = CGFloat(band) / 2
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 1.5 + depth * 3.0))
                for index in 0..<14 {
                    let n = index + band * 19
                    let x = CGFloat(unit(noise(n, salt: 23) - drift * (0.16 + Double(depth) * 0.18))) * w * 2.6 - w * 0.8
                    let y = horizon + h * (0.075 + depth * 0.22 + CGFloat(noise(n, salt: 61)) * 0.10)
                    let span = w * (0.28 + CGFloat(noise(n, salt: 42)) * 0.28) * (0.6 + depth * 0.55)
                    let thickness = h * (0.018 + depth * 0.035)
                    let cloudColor = night ? Color(rgb: 0xA9B8CA) : Color(rgb: 0xFFFDF3)
                    let shadeColor = night ? Color(rgb: 0x2B3F5A) : Color(rgb: 0x8FACBE)
                    let cloud = cloudPath(x: x, y: y, width: span, height: thickness)
                    layer.fill(cloud, with: .linearGradient(Gradient(colors: [cloudColor.opacity(night ? 0.26 : 0.74), shadeColor.opacity(night ? 0.07 : 0.18)]), startPoint: CGPoint(x: x, y: y - thickness), endPoint: CGPoint(x: x, y: y + thickness * 2)))
                }
            }
        }

        // A low-altitude haze keeps the clouds from looking like solid ground.
        context.fill(Path(CGRect(x: 0, y: h * 0.72, width: w, height: h * 0.28)), with: .linearGradient(Gradient(colors: [.clear, palette[3].opacity(0.08 + Double(1 - altitude) * 0.12)]), startPoint: CGPoint(x: 0, y: h * 0.72), endPoint: CGPoint(x: 0, y: h)))
    }

    private func cloudPath(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: x, y: y))
        path.addCurve(to: CGPoint(x: x + width * 0.22, y: y - height * 0.26), control1: CGPoint(x: x + width * 0.04, y: y - height * 0.4), control2: CGPoint(x: x + width * 0.15, y: y - height * 0.55))
        path.addCurve(to: CGPoint(x: x + width * 0.6, y: y - height * 0.6), control1: CGPoint(x: x + width * 0.3, y: y - height * 1.5), control2: CGPoint(x: x + width * 0.5, y: y - height * 1.1))
        path.addCurve(to: CGPoint(x: x + width, y: y + height * 0.25), control1: CGPoint(x: x + width * 0.84, y: y - height * 1.0), control2: CGPoint(x: x + width * 0.96, y: y - height * 0.15))
        path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x + width * 0.90, y: y + height * 1.3), control2: CGPoint(x: x + width * 0.12, y: y + height * 1.0))
        path.closeSubpath()
        return path
    }

    private func drawWing(in context: GraphicsContext, size: CGSize) {
        let w = size.width
        let h = size.height
        let night = sky == .night
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: w * x, y: h * y) }

        var wing = Path()
        wing.move(to: p(-0.12, 0.79))
        wing.addCurve(to: p(0.84, 0.60), control1: p(0.14, 0.79), control2: p(0.62, 0.645))
        wing.addQuadCurve(to: p(0.92, 0.596), control: p(0.90, 0.583))
        wing.addLine(to: p(0.89, 0.635))
        wing.addLine(to: p(0.27, 0.925))
        wing.addLine(to: p(-0.12, 1.00))
        wing.closeSubpath()
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.18), radius: 5, x: 0, y: 6))
            layer.fill(wing, with: .linearGradient(Gradient(colors: [night ? Color(rgb: 0xA4B2C3) : Color(rgb: 0xF4F4ED), night ? Color(rgb: 0x677A91) : Color(rgb: 0xBFCAD1), night ? Color(rgb: 0x30455E) : Color(rgb: 0x8298AB)]), startPoint: p(0.4, 0.63), endPoint: p(0.35, 1.0)))
        }

        var leadingEdge = Path()
        leadingEdge.move(to: p(-0.08, 0.795))
        leadingEdge.addCurve(to: p(0.88, 0.598), control1: p(0.19, 0.787), control2: p(0.67, 0.638))
        context.stroke(leadingEdge, with: .color(.white.opacity(night ? 0.35 : 0.75)), lineWidth: 0.8)

        var winglet = Path()
        winglet.move(to: p(0.84, 0.60))
        winglet.addQuadCurve(to: p(0.964, 0.492), control: p(0.93, 0.557))
        winglet.addQuadCurve(to: p(0.944, 0.579), control: p(0.974, 0.516))
        winglet.addLine(to: p(0.89, 0.635))
        winglet.closeSubpath()
        context.fill(winglet, with: .linearGradient(Gradient(colors: [Color(rgb: 0x4A6984), Color(rgb: 0x21374D)]), startPoint: p(0.96, 0.49), endPoint: p(0.85, 0.63)))
        context.stroke(winglet, with: .color(.white.opacity(0.18)), lineWidth: 0.5)
        drawLight(in: context, at: p(0.94, 0.58), color: Color(rgb: 0xFF654F), radius: w * 0.005)

        var panelLines = Path()
        panelLines.move(to: p(-0.02, 0.85))
        panelLines.addCurve(to: p(0.77, 0.656), control1: p(0.27, 0.81), control2: p(0.57, 0.72))
        panelLines.move(to: p(0.13, 0.802))
        panelLines.addLine(to: p(0.23, 0.929))
        panelLines.move(to: p(0.40, 0.725))
        panelLines.addLine(to: p(0.47, 0.83))
        panelLines.move(to: p(0.64, 0.657))
        panelLines.addLine(to: p(0.68, 0.731))
        context.stroke(panelLines, with: .color(Color(rgb: 0x24374A).opacity(night ? 0.19 : 0.22)), lineWidth: 0.55)
    }

    private func drawGlass(in context: GraphicsContext, size: CGSize) {
        let w = size.width
        let h = size.height
        var reflection = Path()
        reflection.move(to: CGPoint(x: w * 0.12, y: -h * 0.05))
        reflection.addCurve(to: CGPoint(x: w * 0.20, y: h * 0.53), control1: CGPoint(x: w * 0.04, y: h * 0.14), control2: CGPoint(x: w * 0.08, y: h * 0.38))
        reflection.addCurve(to: CGPoint(x: w * 0.30, y: h * 0.57), control1: CGPoint(x: w * 0.22, y: h * 0.48), control2: CGPoint(x: w * 0.25, y: h * 0.49))
        reflection.addCurve(to: CGPoint(x: w * 0.23, y: -h * 0.05), control1: CGPoint(x: w * 0.16, y: h * 0.32), control2: CGPoint(x: w * 0.14, y: h * 0.10))
        reflection.closeSubpath()
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 5))
            layer.fill(reflection, with: .linearGradient(Gradient(colors: [.white.opacity(sky == .night ? 0.055 : 0.11), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.55)))
        }
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [.black.opacity(0.04), .clear, .black.opacity(0.12)]), startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
    }

    private func finite(_ value: Double?, fallback: Double) -> Double {
        guard let value, value.isFinite else { return fallback }
        return value
    }

    private func noise(_ value: Int, salt: Int) -> Double {
        unit(sin(Double(value * 137 + salt * 293)) * 43758.5453)
    }

    private func unit(_ value: Double) -> Double {
        let remainder = value.truncatingRemainder(dividingBy: 1)
        return remainder < 0 ? remainder + 1 : remainder
    }
}
