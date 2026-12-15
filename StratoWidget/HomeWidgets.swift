#if STRATO_WIDGET_EXTENSION || (DEBUG && targetEnvironment(simulator))
import SwiftUI
import WidgetKit

private extension View {
    @ViewBuilder
    func widgetSurface(_ color: Color, url: URL) -> some View {
        #if STRATO_WIDGET_EXTENSION
        self.containerBackground(for: .widget) { color }.widgetURL(url)
        #else
        self.padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
        #endif
    }
}

private extension StratoEntry {
    func displayFamily(_ system: WidgetFamily) -> WidgetFamily {
        #if STRATO_WIDGET_EXTENSION
        return system
        #else
        return galleryFamily
        #endif
    }
}

/// A small print-inspired system: airport codes, a single accent, and generous whitespace.
enum WidgetDesign {
    static let paper = Color(rgb: 0xFCF9F1)
    static let ink = Color(rgb: 0x152E42)
    static let muted = Color(rgb: 0x536579)
    static let accent = Color(rgb: 0xAD4324)
    static let night = Color(rgb: 0x0B3454)
    static let sky = Color(rgb: 0x8EE6FF)

    static func takeoff(origin: String?, destination: String? = nil) -> URL {
        var components = URLComponents()
        components.scheme = "strato"
        components.host = "takeoff"
        components.queryItems = [
            origin.map { URLQueryItem(name: "origin", value: $0) },
            destination.map { URLQueryItem(name: "destination", value: $0) }
        ].compactMap { $0 }
        return components.url ?? URL(string: "strato://takeoff")!
    }

    static func number(_ km: Double) -> String { Int(max(0, km).rounded()).formatted() }
    static func duration(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) 分钟" }
        let hours = minutes / 60, remainder = minutes % 60
        return remainder == 0 ? "\(hours) 小时" : "\(hours) 小时 \(remainder) 分"
    }
}

private struct WidgetEyebrow: View {
    var title: String
    var symbol: String = "airplane"
    var tint: Color = WidgetDesign.accent

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).foregroundStyle(tint)
            Text(title).font(.system(size: 10, weight: .medium)).lineLimit(1)
        }
    }
}

private struct TicketRule: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

private struct AirportCode: View {
    var code: String
    var size: CGFloat = 42
    var body: some View {
        Text(code).font(.system(size: size, weight: .semibold))
            .lineLimit(1).minimumScaleFactor(0.65)
    }
}

/// Home screen shortcuts deliberately show the next departure rather than duplicating a Live Activity.
struct StratoLocationView: View {
    @Environment(\.widgetFamily) private var systemFamily
    private var family: WidgetFamily { entry.displayFamily(systemFamily) }
    var entry: StratoEntry

    var body: some View {
        Group {
            switch family {
            case .systemMedium: medium.foregroundStyle(WidgetDesign.ink)
            case .accessoryCircular: accessoryCircular
            case .accessoryRectangular: accessoryRectangular
            case .accessoryInline:
                Label(entry.snapshot.airport.map { "从\($0.city)起飞 · \($0.code)" } ?? "Strato · 开启第一程", systemImage: "airplane.departure")
            default: small.foregroundStyle(WidgetDesign.ink)
            }
        }
        .widgetSurface(WidgetDesign.paper, url: WidgetDesign.takeoff(origin: entry.snapshot.airport?.code))
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 3) {
            WidgetEyebrow(title: "出发机场")
            Spacer(minLength: 2)
            AirportCode(code: entry.snapshot.airport?.code ?? "选机场", size: entry.snapshot.airport == nil ? 31 : 45)
            Text(entry.snapshot.airport?.city ?? "开启第一程")
                .font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 3)
            TicketRule().stroke(WidgetDesign.ink.opacity(0.2), style: StrokeStyle(lineWidth: 0.7, dash: [3, 3])).frame(height: 1)
            HStack {
                Text(entry.connected ? "快速起飞" : "打开 Strato 同步")
                    .font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 2)
                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(WidgetDesign.accent).padding(.top, 6)
        }
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 17) {
            VStack(alignment: .leading, spacing: 3) {
                WidgetEyebrow(title: "出发机场")
                Spacer(minLength: 2)
                AirportCode(code: entry.snapshot.airport?.code ?? "选机场", size: entry.snapshot.airport == nil ? 31 : 45)
                Text(entry.snapshot.airport?.city ?? "开启第一程")
                    .font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 3)
                Link(destination: WidgetDesign.takeoff(origin: entry.snapshot.airport?.code)) {
                    HStack(spacing: 5) {
                        Text("快速起飞")
                        Image(systemName: "arrow.up.right")
                    }.font(.system(size: 11, weight: .semibold)).foregroundStyle(WidgetDesign.accent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle().fill(WidgetDesign.ink.opacity(0.13)).frame(width: 0.5)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("下一站")
                    Spacer(minLength: 0)
                    Text("预计")
                }.font(.system(size: 9, weight: .medium)).foregroundStyle(WidgetDesign.muted)
                if let destinations = entry.snapshot.destinations, !destinations.isEmpty {
                    ForEach(destinations.prefix(3)) { destination in
                        Link(destination: WidgetDesign.takeoff(origin: entry.snapshot.airport?.code, destination: destination.place.code)) {
                            HStack(alignment: .center, spacing: 6) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(destination.place.code).font(.system(size: 13, weight: .semibold))
                                    Text(destination.place.city).font(.system(size: 9)).foregroundStyle(WidgetDesign.muted).lineLimit(1)
                                }
                                Spacer(minLength: 2)
                                Text(FlightMath.shortDuration(minutes: destination.minutes))
                                    .font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(WidgetDesign.accent)
                            }
                        }
                    }
                } else {
                    Spacer(minLength: 0)
                    Text(entry.connected ? "打开应用\n选择目的地" : "打开 Strato\n同步机场")
                        .font(.system(size: 12)).foregroundStyle(WidgetDesign.muted)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var accessoryCircular: some View {
        VStack(spacing: 2) {
            Image(systemName: "airplane.departure").font(.system(size: 13))
            Text(entry.snapshot.airport?.code ?? "起飞").font(.system(size: 16, weight: .bold))
        }.widgetAccentable()
    }

    private var accessoryRectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(entry.snapshot.airport?.code ?? "STRATO", systemImage: "airplane.departure").font(.headline)
            Text(entry.snapshot.airport?.city ?? "开启第一段旅程").font(.caption).lineLimit(1)
            Text("今日专注 \(entry.snapshot.stats.todayMinutes) 分钟").font(.caption2).lineLimit(1)
        }
    }
}

struct StratoJourneyView: View {
    @Environment(\.widgetFamily) private var systemFamily
    private var family: WidgetFamily { entry.displayFamily(systemFamily) }
    var entry: StratoEntry

    var body: some View {
        Group {
            if let journey = entry.snapshot.lastJourney {
                if family == .systemSmall { compact(journey) } else { expanded(journey) }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    WidgetEyebrow(title: "上一段旅程", symbol: "ticket")
                    Spacer(minLength: 0)
                    Text("旅程，待续").font(.system(size: 23, weight: .semibold))
                    Text("第一张登机牌会留在这里").font(.system(size: 11)).foregroundStyle(WidgetDesign.muted)
                    Spacer(minLength: 0)
                }
            }
        }
        .foregroundStyle(WidgetDesign.ink)
        .widgetSurface(WidgetDesign.paper, url: URL(string: "strato://logbook")!)
    }

    private func compact(_ journey: WidgetSnapshot.Journey) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                WidgetEyebrow(title: "上一程", symbol: "ticket")
                Spacer(minLength: 0)
                Text(journey.endedAt, format: .dateTime.month().day()).font(.system(size: 9)).foregroundStyle(WidgetDesign.muted)
            }
            Spacer(minLength: 2)
            HStack(spacing: 5) {
                AirportCode(code: journey.origin.code, size: 25)
                Image(systemName: "arrow.right").font(.system(size: 10)).foregroundStyle(WidgetDesign.accent)
                AirportCode(code: journey.destination.code, size: 25)
            }
            Text("\(journey.origin.city) — \(journey.destination.city)")
                .font(.system(size: 9)).foregroundStyle(WidgetDesign.muted).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 3)
            TicketRule().stroke(WidgetDesign.ink.opacity(0.2), style: StrokeStyle(lineWidth: 0.7, dash: [3, 3])).frame(height: 1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(journey.focusMinutes)").font(.system(size: 24, weight: .semibold).monospacedDigit())
                Text("分钟").font(.system(size: 10))
                Spacer(minLength: 0)
                Image(systemName: journey.landed ? "checkmark" : "ticket").font(.system(size: 11, weight: .semibold)).foregroundStyle(WidgetDesign.accent)
            }.padding(.top, 3)
        }
    }

    private func expanded(_ journey: WidgetSnapshot.Journey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                WidgetEyebrow(title: journey.flightNumber, symbol: "ticket")
                Spacer(minLength: 0)
                Text(journey.endedAt, format: .dateTime.month().day()).font(.system(size: 10)).foregroundStyle(WidgetDesign.muted)
            }
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 7) {
                routeAirport(journey.origin, alignment: .leading)
                VStack(spacing: 3) {
                    Image(systemName: "airplane").font(.system(size: 16, weight: .medium)).foregroundStyle(WidgetDesign.accent)
                    Rectangle().fill(WidgetDesign.ink.opacity(0.18)).frame(height: 0.7)
                }.frame(width: 52)
                routeAirport(journey.destination, alignment: .trailing)
            }
            Spacer(minLength: 0)
            TicketRule().stroke(WidgetDesign.ink.opacity(0.2), style: StrokeStyle(lineWidth: 0.7, dash: [3, 3])).frame(height: 1)
            HStack(spacing: 6) {
                Text("专注 \(journey.focusMinutes) 分钟").font(.system(size: 11, weight: .medium))
                Text("·").foregroundStyle(WidgetDesign.muted)
                Text("\(WidgetDesign.number(journey.distanceKm)) km").font(.system(size: 10).monospacedDigit()).foregroundStyle(WidgetDesign.muted)
                Spacer(minLength: 0)
                Text(journey.landed ? "已抵达" : journey.completed ? "已完成" : "已保存")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(WidgetDesign.accent)
            }.lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func routeAirport(_ airport: WidgetSnapshot.Place, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 1) {
            AirportCode(code: airport.code, size: 34)
            Text(airport.city).font(.system(size: 10)).foregroundStyle(WidgetDesign.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
    }
}

struct StratoEarthView: View {
    @Environment(\.widgetFamily) private var systemFamily
    private var family: WidgetFamily { entry.displayFamily(systemFamily) }
    var entry: StratoEntry
    private var laps: Double { max(0, entry.snapshot.stats.totalKm) / 40_075 }

    var body: some View {
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 3) {
                    WidgetEyebrow(title: "飞过的世界", symbol: "globe.asia.australia", tint: WidgetDesign.sky)
                    HStack(alignment: .bottom, spacing: 0) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(laps, format: .number.precision(.fractionLength(2)))
                                .font(.system(size: 30, weight: .medium).monospacedDigit()).minimumScaleFactor(0.7).lineLimit(1)
                            Text("圈").font(.system(size: 11)).foregroundStyle(.white.opacity(0.8))
                        }
                        globe.frame(maxWidth: .infinity, maxHeight: .infinity)
                    }.frame(maxHeight: .infinity)
                    Text("\(WidgetDesign.number(entry.snapshot.stats.totalKm)) 公里")
                        .font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(WidgetDesign.sky)
                }
            } else {
                HStack(spacing: 18) {
                    globe.frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(alignment: .leading, spacing: 3) {
                        WidgetEyebrow(title: "飞过的世界", symbol: "globe.asia.australia", tint: WidgetDesign.sky)
                        Spacer(minLength: 0)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(laps, format: .number.precision(.fractionLength(2)))
                                .font(.system(size: 36, weight: .medium).monospacedDigit())
                            Text("圈").font(.system(size: 12))
                        }.lineLimit(1).minimumScaleFactor(0.7)
                        Text("\(WidgetDesign.number(entry.snapshot.stats.totalKm)) 公里")
                            .font(.system(size: 12).monospacedDigit()).foregroundStyle(WidgetDesign.sky)
                        Spacer(minLength: 0)
                        Text("\(entry.snapshot.stats.sessions) 段旅程 · \(entry.snapshot.stats.tierTitle)")
                            .font(.system(size: 10)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .foregroundStyle(.white)
        .widgetSurface(WidgetDesign.night, url: URL(string: "strato://stats")!)
    }

    private var globe: some View {
        RouteAtlasGlobeView(
            routes: entry.snapshot.routes ?? [],
            places: entry.snapshot.airport.map { [RouteAtlasView.Place(point: $0.point, code: $0.code, highlighted: true)] } ?? [],
            center: entry.snapshot.airport?.point ?? GeoPoint(20, 110),
            showsLabels: false, showsGrid: false, routeColor: WidgetDesign.sky, background: .clear
        )
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("累计绕地球 \(String(format: "%.2f", laps)) 圈")
    }
}

struct StratoFocusSummaryView: View {
    @Environment(\.widgetFamily) private var systemFamily
    private var family: WidgetFamily { entry.displayFamily(systemFamily) }
    var entry: StratoEntry

    var body: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                WidgetEyebrow(title: "今日专注", symbol: "sun.max", tint: WidgetDesign.sky)
                Spacer(minLength: 2)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(entry.snapshot.stats.todayMinutes)").font(.system(size: 40, weight: .medium).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text("分").font(.system(size: 12)).foregroundStyle(WidgetDesign.sky)
                }
                Text("连续 \(entry.snapshot.stats.streak) 天").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 3)
                if family == .systemSmall {
                    WidgetWeekBars(values: entry.snapshot.stats.week).frame(height: 22)
                } else {
                    Text("累计 \(WidgetDesign.duration(entry.snapshot.stats.totalMinutes))")
                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if family != .systemSmall {
                VStack(alignment: .leading, spacing: 8) {
                    Text("最近七天").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                    WidgetWeekBars(values: entry.snapshot.stats.week).frame(height: 58)
                    Text(WidgetDesign.duration(entry.snapshot.stats.weekMinutes))
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(WidgetDesign.sky).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
        .widgetSurface(WidgetDesign.night, url: URL(string: "strato://stats")!)
    }
}

private struct WidgetWeekBars: View {
    var values: [Int]
    var body: some View {
        GeometryReader { geometry in
            let peak = max(1, values.max() ?? 0)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(index == values.count - 1 ? WidgetDesign.sky : WidgetDesign.sky.opacity(0.27))
                        .frame(maxWidth: .infinity)
                        .frame(height: max(2, geometry.size.height * CGFloat(value) / CGFloat(peak)))
                }
            }.frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityLabel(values.map { "\($0) 分钟" }.joined(separator: "，"))
    }
}

struct StratoJourneyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StratoJourneyWidget", provider: StratoProvider()) { StratoJourneyView(entry: $0) }
            .configurationDisplayName("航程回顾")
            .description("上一段航程的登机牌、专注时间与陪飞里程。")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct StratoEarthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StratoEarthWidget", provider: StratoProvider()) { StratoEarthView(entry: $0) }
            .configurationDisplayName("绕地球里程")
            .description("累计航迹、绕地球圈数与陪飞里程。")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct StratoFocusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StratoFocusWidget", provider: StratoProvider()) { StratoFocusSummaryView(entry: $0) }
            .configurationDisplayName("专注回顾")
            .description("今日专注、连续天数与最近七天的趋势。")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
#endif
