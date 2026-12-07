import SwiftUI

struct ContentView: View {
    @StateObject private var store = SensorStore()
    @StateObject private var location = LocationProvider()
    @Environment(\.scenePhase) private var scenePhase
    @State private var unit: PressureUnit = .hPa

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    pressureCard
                    chartCard
                    altitudeRow
                    gpsCard
                    recordsCard
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("气压 / 海拔")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("重置基准") {
                        store.resetBaseline()
                    }
                    .disabled(store.relativeAltitude == nil)
                }
            }
        }
        .task {
            // 打开即开始采样，无需任何点击
            store.start()
            location.start()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                store.start()
                location.start()
            } else {
                store.pause()
                location.stop()
            }
        }
    }

    // MARK: - 气压主卡

    private var pressureCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("气压").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                trendBadge
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(pressureText)
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(unit.rawValue)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Picker("单位", selection: $unit) {
                ForEach(PressureUnit.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 6) {
                Circle()
                    .fill(store.status.isRunning ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(store.status.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if store.absoluteAvailable {
                    Text("含绝对海拔")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .cardStyle()
    }

    private var pressureText: String {
        guard let hPa = store.pressureHPa else { return "--" }
        return String(format: "%.\(unit.decimals)f", unit.convert(hPa))
    }

    @ViewBuilder
    private var trendBadge: some View {
        let value = store.trend
        if value > 0 {
            Label("上升", systemImage: "arrow.up.right")
                .font(.caption)
                .foregroundStyle(.red)
        } else if value < 0 {
            Label("下降", systemImage: "arrow.down.right")
                .font(.caption)
                .foregroundStyle(.green)
        } else {
            Label("平稳", systemImage: "arrow.right")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 趋势图

    @ViewBuilder
    private var chartCard: some View {
        if store.samples.count >= 2 {
            VStack(alignment: .leading, spacing: 8) {
                Text("气压趋势")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                PressureChartView(samples: Array(store.samples.suffix(120)), unit: unit)
            }
            .cardStyle()
        }
    }

    // MARK: - 高度

    private var altitudeRow: some View {
        HStack(spacing: 12) {
            metricCard(
                title: "相对高度",
                value: store.relativeToBaseline.map { String(format: "%.2f", $0) } ?? "--",
                unitText: "m",
                footnote: "以重置点为 0"
            )
            metricCard(
                title: "绝对海拔",
                value: store.absoluteAltitude.map { String(format: "%.1f", $0) } ?? "--",
                unitText: "m",
                footnote: store.absoluteAccuracy.map { String(format: "±%.1f m", $0) } ?? "需 iPhone 12+"
            )
        }
    }

    private func metricCard(title: String, value: String, unitText: String, footnote: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(unitText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(footnote)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - GPS

    private var gpsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("GPS")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(location.authText)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            addressBlock

            if let lat = location.latitude, let lon = location.longitude {
                Divider()
                gpsRow("纬度", String(format: "%.6f°", lat))
                gpsRow("经度", String(format: "%.6f°", lon))
                gpsRow("GPS 海拔", gpsAltitudeText)
                gpsRow("水平精度", location.horizontalAccuracy.map { String(format: "±%.1f m", $0) } ?? "--")
                gpsRow("速度", location.speed.map { String(format: "%.1f km/h", $0 * 3.6) } ?? "--")
                if let updated = location.lastUpdate {
                    Text("更新于 " + Self.timeFormatter.string(from: updated))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            } else {
                Text("等待定位…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private var gpsAltitudeText: String {
        guard let altitude = location.gpsAltitude else { return "--" }
        var text = String(format: "%.1f m", altitude)
        if let vertical = location.verticalAccuracy {
            text += String(format: "  ±%.1f", vertical)
        }
        return text
    }

    private func gpsRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.footnote)
                .monospacedDigit()
        }
    }

    // MARK: - 地理位置

    @ViewBuilder
    private var addressBlock: some View {
        if let place = location.placeName, !place.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(place)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = location.placeDetail, !detail.isEmpty, detail != place {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else if location.latitude != nil {
            Text(location.geocodeState.text)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: - 最近记录

    @ViewBuilder
    private var recordsCard: some View {
        if !store.samples.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("最近记录")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("共 \(store.samples.count) 条")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                ForEach(Array(store.samples.suffix(8).reversed())) { sample in
                    HStack {
                        Text(Self.timeFormatter.string(from: sample.time))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.2f hPa", sample.pressureHPa))
                            .font(.caption)
                            .monospacedDigit()
                        Text(String(format: "%+.2f m", sample.relativeAltitude))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 74, alignment: .trailing)
                    }
                }
            }
            .cardStyle()
        }
    }
}

// MARK: - 卡片样式

private struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

extension View {
    func cardStyle() -> some View {
        modifier(CardBackground())
    }
}

#Preview {
    ContentView()
}
