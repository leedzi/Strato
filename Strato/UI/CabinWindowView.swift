import SwiftUI

enum CabinImageryStatus: String {
    case loading = "正在加载卫星地景"
    case ready = "卫星地景"
    case unavailable = "卫星地景暂不可用"
}

struct CabinWindowView: View {
    let session: FocusSession
    let provider: MapProvider
    let clock: @Sendable () -> Date
    let fieldElevation: Int
    @State private var status = CabinImageryStatus.loading
    @State private var retry = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var trim: (tint: Color, aspect: CGFloat) {
        switch session.cabin {
        case .economy: return (Color(rgb: 0xA9C0D6), 0.81)
        case .premium: return (Color(rgb: 0xAED9D3), 0.83)
        case .business: return (Color(rgb: 0xD5C8B5), 0.85)
        case .first: return (Color(rgb: 0xF0D3A5), 0.87)
        }
    }

    var body: some View {
        let state = session.flight.state
        VStack(spacing: 10) {
            GeometryReader { geometry in
                let width = min(geometry.size.width - 12, geometry.size.height * trim.aspect, 480)
                let size = max(1, width)
                let rim = RoundedRectangle(cornerRadius: size * 0.38, style: .continuous)
                ZStack {
                    CabinSatelliteView(session: session, provider: provider, clock: clock,
                                       fieldElevation: fieldElevation, reduceMotion: reduceMotion,
                                       status: $status)
                        .id(retry)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    if status != .ready {
                        Color(rgb: 0x142535)
                        if status == .loading {
                            ProgressView(status.rawValue).tint(.white)
                        } else {
                            VStack(spacing: 14) {
                                Text(status.rawValue)
                                Button {
                                    status = .loading
                                    retry += 1
                                } label: {
                                    Label("重试", systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("cabin-retry")
                            }
                        }
                    }
                }
                .font(.subheadline)
                .clipShape(rim)
                .overlay {
                    rim.strokeBorder(.black.opacity(0.52), lineWidth: 4)
                        .blur(radius: 3).clipShape(rim).allowsHitTesting(false)
                }
                .padding(4)
                .background(.black, in: rim)
                .overlay {
                    rim.strokeBorder(LinearGradient(colors: [trim.tint.opacity(0.95), trim.tint.opacity(0.15),
                                                             trim.tint.opacity(0.62)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
                        .allowsHitTesting(false)
                }
                .frame(width: size, height: size / trim.aspect)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 8) {
                Text(session.cabin.title)
                Text("·")
                Text("右舷")
                Text("·")
                Text(Fmt.altitudeMeters(state.altitudeFt))
                if let temperature = state.outsideTempC {
                    Text("·")
                    Text("\(temperature)°C")
                }
            }
            .font(.caption.monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(.white.opacity(0.8))
            .accessibilityElement(children: .combine)
            .accessibilityValue(status.rawValue)
            .accessibilityIdentifier("cabin-window-view")
        }
    }
}
