import SwiftUI
import Charts

struct PressureChartView: View {
    let samples: [SensorSample]
    let unit: PressureUnit

    var body: some View {
        Chart(samples) { sample in
            LineMark(
                x: .value("时间", sample.time),
                y: .value("气压", unit.convert(sample.pressureHPa))
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(Color.accentColor)
            .lineStyle(StrokeStyle(lineWidth: 2))
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(String(format: "%.\(unit.decimals)f", v))
                            .font(.caption2)
                    }
                }
            }
        }
        .chartYScale(domain: yDomain)
        .frame(height: 132)
    }

    private var yDomain: ClosedRange<Double> {
        let values = samples.map { unit.convert($0.pressureHPa) }
        guard let minValue = values.min(), let maxValue = values.max() else {
            return 0...1
        }
        let span = max(maxValue - minValue, 0.05)
        return (minValue - span * 0.15)...(maxValue + span * 0.15)
    }
}
