#if STRATO_WIDGET_EXTENSION || (DEBUG && targetEnvironment(simulator))
import ActivityKit
import SwiftUI
import WidgetKit

// MARK: - Timeline

struct StratoEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot
    /// False when the widget cannot reach the data the app shares.
    var connected: Bool

    #if !STRATO_WIDGET_EXTENSION
    var galleryFamily: WidgetFamily = .systemSmall
    #endif
}

struct StratoProvider: TimelineProvider {
    static var sample: WidgetSnapshot {
        var s = WidgetSnapshot()
        let now = Date()
        s.flight = WidgetSnapshot.Flight(
            flightNumber: "NH920", airlineICAO: "ANA", originCode: "PVG", originCity: "上海浦东",
            destinationCode: "HND", destinationCity: "东京羽田", tagTitle: "深度工作", seat: "12A",
            startedAt: now.addingTimeInterval(-1500), plannedEnd: now.addingTimeInterval(2700),
            routeStart: now.addingTimeInterval(-4200), isPaused: false, pausedRemaining: nil,
            phaseTitle: "巡航中", altitudeFt: 38000, groundSpeedKt: 468, simulated: false
        )
        s.stats = WidgetSnapshot.Stats(
            todayMinutes: 95, weekMinutes: 540, totalMinutes: 3120, totalKm: 28400, sessions: 41, streak: 6,
            tierTitle: "金卡", week: [40, 95, 0, 120, 60, 130, 95], lastFlightNumber: "CA1831",
            lastRoute: "PEK → SHA", lastEndedAt: now.addingTimeInterval(-7200)
        )
        let airport = WidgetSnapshot.Place(code: "HND", city: "东京羽田", lat: 35.5523, lon: 139.7798)
        let origin = WidgetSnapshot.Place(code: "PVG", city: "上海浦东", lat: 31.1434, lon: 121.8052)
        s.airport = airport
        s.airportSince = now.addingTimeInterval(-7200)
        s.destinations = [
            WidgetSnapshot.Destination(place: .init(code: "NGO", city: "名古屋中部", lat: 34.8584, lon: 136.8054), minutes: 55),
            WidgetSnapshot.Destination(place: .init(code: "KIX", city: "大阪关西", lat: 34.4273, lon: 135.2440), minutes: 65),
            WidgetSnapshot.Destination(place: .init(code: "ITM", city: "大阪伊丹", lat: 34.7855, lon: 135.4382), minutes: 65)
        ]
        let path = Geo.arc(origin.point, airport.point, segments: 30)
        s.lastJourney = WidgetSnapshot.Journey(flightNumber: "NH920", origin: origin, destination: airport,
                                               endedAt: now.addingTimeInterval(-7200), focusMinutes: 95, distanceKm: 1730,
                                               completed: true, landed: true, simulated: false, path: path)
        s.routes = [path]
        return s
    }

    func placeholder(in context: Context) -> StratoEntry {
        StratoEntry(date: Date(), snapshot: Self.sample, connected: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (StratoEntry) -> Void) {
        if context.isPreview {
            completion(StratoEntry(date: Date(), snapshot: Self.sample, connected: true))
        } else {
            completion(StratoEntry(date: Date(), snapshot: SharedContainer.read(), connected: SharedContainer.isAvailable))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StratoEntry>) -> Void) {
        let now = Date()
        var snapshot = SharedContainer.read()
        if !Calendar.current.isDate(snapshot.updatedAt, inSameDayAs: now) { snapshot.stats.todayMinutes = 0 }
        let connected = SharedContainer.isAvailable
        var entries: [StratoEntry] = []
        if let flight = snapshot.flight, !flight.isPaused {
            if flight.plannedEnd > now {
                // The countdown and bar animate by themselves; one more entry clears the flight
                // shortly after it is due, in case the app is not running to do it.
                entries.append(StratoEntry(date: now, snapshot: snapshot, connected: connected))
                var after = snapshot
                after.flight = nil
                entries.append(StratoEntry(date: flight.plannedEnd.addingTimeInterval(120), snapshot: after, connected: connected))
            } else {
                snapshot.flight = nil
                entries.append(StratoEntry(date: now, snapshot: snapshot, connected: connected))
            }
        } else {
            entries.append(StratoEntry(date: now, snapshot: snapshot, connected: connected))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(1800))))
    }
}

// MARK: - Home Screen widgets

struct StratoHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StratoHomeWidget", provider: StratoProvider()) { entry in
            StratoLocationView(entry: entry)
        }
        .configurationDisplayName("我的机场与快速起飞")
        .description("从上次落地的机场继续，查看附近目的地和预计时间。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Live Activity

private typealias FlightState = StratoFlightAttributes.ContentState

private extension StratoFlightAttributes.ContentState {
    var routeTint: Color {
        if landed { return Color(rgb: 0x73E2BE) }
        if isPaused || signalLost == true { return Color(rgb: 0xFFBF82) }
        return WidgetDesign.sky
    }

    var routeSymbol: String {
        if landed { return "checkmark.circle.fill" }
        if isPaused { return "pause.fill" }
        return "airplane"
    }

    var timerTitle: String {
        if landed { return completionTitle ?? "已落地" }
        if isPaused { return "已暂停" }
        return followsLanding == false ? "专注剩余" : "距落地"
    }
}

private struct FlightTrackSegments: Shape {
    func path(in rect: CGRect) -> Path {
        let count = 20
        let gap: CGFloat = 2
        let width = (rect.width - gap * CGFloat(count - 1)) / CGFloat(count)
        var path = Path()
        guard width > 0, rect.height > 0 else { return path }
        let radius = min(width, rect.height) / 2
        for i in 0..<count {
            let x = rect.minX + CGFloat(i) * (width + gap)
            let segment = CGRect(x: x, y: rect.minY, width: width, height: rect.height)
            path.addRoundedRect(in: segment, cornerSize: CGSize(width: radius, height: radius))
        }
        return path
    }
}

/// Keep the system's date-driven fill running between updates, including on the Lock Screen.
private struct FlightTrack: View {
    let state: FlightState

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: state.isPaused ? "pause.fill" : "airplane.departure")
                .foregroundStyle(state.routeTint)
                .accessibilityHidden(true)
            Group {
                if state.landed || state.isPaused {
                    ProgressView(value: state.fraction(at: Date()))
                } else {
                    let end = max(state.plannedEnd, state.routeStart.addingTimeInterval(1))
                    ProgressView(timerInterval: state.routeStart...end, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                }
            }
            .progressViewStyle(.linear)
            .tint(state.routeTint)
            .frame(height: 5)
            .background(Color.white.opacity(0.13))
            .clipShape(FlightTrackSegments())
            .accessibilityLabel(state.followsLanding == false ? "专注进度" : "航程进度")
            Image(systemName: state.landed ? "checkmark.circle.fill" : "airplane.arrival")
                .foregroundStyle(state.landed ? state.routeTint : .white.opacity(0.75))
                .accessibilityHidden(true)
        }
        .font(.system(size: 13, weight: .semibold))
        .frame(height: 16)
    }
}

private struct FlightTime: View {
    let state: FlightState

    var body: some View {
        Group {
            if state.landed || state.isPaused {
                Text(state.timerTitle)
            } else {
                let now = Date()
                Text(timerInterval: now...max(now.addingTimeInterval(1), state.plannedEnd), countsDown: true)
                    .monospacedDigit()
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .multilineTextAlignment(.center)
    }
}

private struct FlightAirport: View {
    let code: String
    let city: String
    var arriving = false
    var size: CGFloat = 26

    var body: some View {
        VStack(alignment: arriving ? .trailing : .leading, spacing: 1) {
            Text(code).font(.system(size: size, weight: .semibold))
            Text(city).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.76))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: arriving ? .trailing : .leading)
    }
}

private struct FlightDetails: View {
    let state: FlightState

    var body: some View {
        HStack(spacing: 7) {
            if !state.landed {
                Text("FL\(state.altitudeFt / 100)")
                Text("\(state.groundSpeedKt) kt")
                if let km = state.remainingKm, km.isFinite {
                    Text("余 \(WidgetDesign.number(km)) km")
                }
            } else {
                Label("行程结束", systemImage: "flag.checkered").foregroundStyle(state.routeTint)
            }
            Spacer(minLength: 0)
            if state.landed || state.focusPaused == true || state.isPaused {
                let minutes = Int(max(0, state.focusSeconds ?? 0) / 60)
                Text(state.landed ? "专注 \(minutes) 分钟" : "专注暂停 · \(minutes) 分")
            } else if let start = state.focusStartedAt {
                HStack(spacing: 4) {
                    Text("已专注").fixedSize(horizontal: true, vertical: false)
                    Text(timerInterval: start...max(start.addingTimeInterval(1), state.plannedEnd), countsDown: false)
                        .frame(width: 55, alignment: .trailing).multilineTextAlignment(.trailing)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .font(.system(size: 11, weight: .medium).monospacedDigit())
        .foregroundStyle(.white.opacity(0.8))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

private struct FlightHeader: View {
    let attributes: StratoFlightAttributes
    let state: FlightState

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: state.routeSymbol)
                .accessibilityHidden(true)
            Text(attributes.flightNumber).fontWeight(.bold)
            if attributes.simulated {
                Text("模拟").foregroundStyle(.white.opacity(0.74))
            }
            if state.signalLost == true && !state.landed {
                Text("信号中断 · 推算中")
            } else if !state.landed {
                Text(state.phaseTitle).foregroundStyle(.white.opacity(0.82))
            }
            Spacer(minLength: 0)
            Text(attributes.tagTitle).foregroundStyle(.white.opacity(0.8)).layoutPriority(-1)
            Text(attributes.seat).fontWeight(.semibold).foregroundStyle(.white)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(state.routeTint)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

private struct LockScreenFlight: View {
    let attributes: StratoFlightAttributes
    let state: FlightState

    var body: some View {
        VStack(spacing: 8) {
            FlightHeader(attributes: attributes, state: state)
            HStack(spacing: 6) {
                FlightAirport(code: attributes.originCode, city: attributes.originCity)
                VStack(spacing: 1) {
                    FlightTime(state: state)
                        .font(.system(size: 25, weight: .semibold, design: .rounded))
                    if state.isPaused && !state.landed, let remaining = state.pausedRemaining {
                        Text("剩余 \(Int(ceil(max(0, remaining) / 60))) 分钟")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(state.routeTint)
                    } else if !state.landed {
                        Text(state.timerTitle)
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(state.routeTint)
                    }
                }
                .frame(maxWidth: 121)
                .layoutPriority(1)
                FlightAirport(code: attributes.destinationCode, city: attributes.destinationCity, arriving: true)
            }
            FlightTrack(state: state)
            FlightDetails(state: state)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 17)
        .padding(.vertical, 13)
    }
}

struct StratoLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StratoFlightAttributes.self) { context in
            LockScreenFlight(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(WidgetDesign.night)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let attrs = context.attributes
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    FlightAirport(code: attrs.originCode, city: attrs.originCity, size: 21)
                        .frame(maxWidth: 85)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    FlightAirport(code: attrs.destinationCode, city: attrs.destinationCity, arriving: true, size: 21)
                        .frame(maxWidth: 85)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 1) {
                        FlightTime(state: state)
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                        if !state.landed && !state.isPaused {
                            Text(state.timerTitle).font(.system(size: 10)).foregroundStyle(state.routeTint)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 7) {
                        FlightTrack(state: state)
                        FlightHeader(attributes: attrs, state: state)
                        FlightDetails(state: state)
                    }
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Image(systemName: state.routeSymbol).foregroundStyle(state.routeTint)
                    Text(attrs.destinationCode).font(.system(size: 12, weight: .semibold))
                }.lineLimit(1)
            } compactTrailing: {
                FlightTime(state: state)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .frame(maxWidth: 64)
            } minimal: {
                Image(systemName: state.routeSymbol).foregroundStyle(state.routeTint)
            }
            .keylineTint(state.routeTint)
        }
    }
}

#if STRATO_WIDGET_EXTENSION
@main
struct StratoWidgets: WidgetBundle {
    var body: some Widget {
        StratoHomeWidget()
        StratoJourneyWidget()
        StratoEarthWidget()
        StratoFocusWidget()
        StratoLiveActivity()
    }
}
#else
/// Simulator-only UI test host for the actual widget views, with representative system margins.
struct StratoWidgetGallery: View {
    private let page = UserDefaults.standard.string(forKey: "widgetPage") ?? "small"
    private let now = Date()

    var body: some View {
        VStack(spacing: 14) {
            Text(page == "live" ? "实时活动" : page == "medium" ? "中号小组件" : "小号小组件")
                .font(.headline)
                .accessibilityIdentifier("gallery-\(page)")
            switch page {
            case "live":
                activity(progress: 0.25)
                activity(progress: 0.5, paused: true, width: 320)
                activity(progress: 0.75, signalLost: true)
                activity(progress: 1)
            case "medium":
                widgets(.systemMedium)
            default:
                widgets(.systemSmall)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.backdrop.ignoresSafeArea())
    }

    private func widgets(_ family: WidgetFamily) -> some View {
        let small = family == .systemSmall
        let entry = StratoEntry(date: now, snapshot: StratoProvider.sample, connected: true, galleryFamily: family)
        let width: CGFloat = small ? 158 : 338
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: 16), count: small ? 2 : 1), spacing: 16) {
            StratoLocationView(entry: entry).frame(width: width, height: 158)
            StratoJourneyView(entry: entry).frame(width: width, height: 158)
            StratoEarthView(entry: entry).frame(width: width, height: 158)
            StratoFocusSummaryView(entry: entry).frame(width: width, height: 158)
        }
    }

    private func activity(progress: Double, paused: Bool = false, signalLost: Bool = false, width: CGFloat = 365) -> some View {
        let flight = StratoFlightAttributes(flightNumber: "NH920", airlineICAO: "ANA",
            originCode: "PVG", originCity: "上海浦东", destinationCode: "HND", destinationCity: "东京羽田",
            tagTitle: "深度工作", seat: "12A", simulated: false)
        let duration: TimeInterval = 7200
        let remaining = (1 - progress) * duration
        let elapsed = progress * duration
        let state = FlightState(plannedEnd: now.addingTimeInterval(remaining),
            routeStart: now.addingTimeInterval(-elapsed), isPaused: paused,
            pausedRemaining: paused ? remaining : nil, phaseTitle: "巡航中", altitudeFt: 38000,
            groundSpeedKt: 468, landed: progress == 1, remainingKm: 1730 * (1 - progress),
            focusStartedAt: now.addingTimeInterval(-elapsed), focusSeconds: elapsed,
            focusPaused: paused || signalLost, signalLost: signalLost, followsLanding: !paused)
        return LockScreenFlight(attributes: flight, state: state)
            .frame(width: width)
            .background(WidgetDesign.night, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
    }
}
#endif
#endif
