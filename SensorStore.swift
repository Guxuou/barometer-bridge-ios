import Foundation
import CoreMotion
import Combine

enum PressureUnit: String, CaseIterable, Identifiable {
    case hPa
    case kPa
    case mmHg

    var id: String { rawValue }

    var factor: Double {
        switch self {
        case .hPa: return 1.0
        case .kPa: return 0.1
        case .mmHg: return 0.750061683
        }
    }

    var decimals: Int {
        switch self {
        case .hPa: return 2
        case .kPa: return 3
        case .mmHg: return 2
        }
    }

    func convert(_ hPa: Double) -> Double { hPa * factor }
}

struct SensorSample: Identifiable {
    let id = UUID()
    let time: Date
    let pressureHPa: Double
    let relativeAltitude: Double
}

enum MotionStatus {
    case idle
    case running
    case unavailable
    case failed(String)

    var text: String {
        switch self {
        case .idle: return "未开始"
        case .running: return "采样中"
        case .unavailable: return "此设备不支持气压计"
        case .failed(let msg): return "采样失败：\(msg)"
        }
    }

    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }
}

/// 气压与高度数据源。进入页面即自动采样，无需手动操作。
final class SensorStore: ObservableObject {
    @Published private(set) var pressureHPa: Double?
    @Published private(set) var relativeAltitude: Double?
    @Published private(set) var absoluteAltitude: Double?
    @Published private(set) var absoluteAccuracy: Double?
    @Published private(set) var samples: [SensorSample] = []
    @Published private(set) var status: MotionStatus = .idle
    @Published private(set) var absoluteAvailable = false

    private let altimeter = CMAltimeter()
    private var running = false
    private var baseline: Double = 0
    private let maxSamples = 300

    /// 相对基准点的高度差（米）
    var relativeToBaseline: Double? {
        guard let rel = relativeAltitude else { return nil }
        return rel - baseline
    }

    /// 1 = 上升，-1 = 下降，0 = 平稳（比较最近若干次采样）
    var trend: Int {
        guard samples.count >= 4 else { return 0 }
        let window = Array(samples.suffix(6))
        guard let first = window.first, let last = window.last else { return 0 }
        let delta = last.pressureHPa - first.pressureHPa
        if delta > 0.03 { return 1 }
        if delta < -0.03 { return -1 }
        return 0
    }

    func start() {
        guard !running else { return }
        guard CMAltimeter.isRelativeAltitudeAvailable() else {
            status = .unavailable
            return
        }

        running = true
        status = .running
        absoluteAvailable = CMAltimeter.isAbsoluteAltitudeAvailable()

        altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, error in
            guard let self = self else { return }
            if error != nil {
                self.status = .failed(error?.localizedDescription ?? "未知错误")
                return
            }
            guard let data = data else { return }

            // pressure 单位是 kPa，×10 得到 hPa
            let hPa = data.pressure.doubleValue * 10.0
            let rel = data.relativeAltitude.doubleValue

            self.pressureHPa = hPa
            self.relativeAltitude = rel
            self.append(SensorSample(time: Date(), pressureHPa: hPa, relativeAltitude: rel))
        }

        if absoluteAvailable {
            altimeter.startAbsoluteAltitudeUpdates(to: .main) { [weak self] data, error in
                guard let self = self else { return }
                guard error == nil, let data = data else { return }
                self.absoluteAltitude = data.altitude
                self.absoluteAccuracy = data.accuracy
            }
        }
    }

    func pause() {
        guard running else { return }
        running = false
        altimeter.stopRelativeAltitudeUpdates()
        altimeter.stopAbsoluteAltitudeUpdates()
        status = .idle
    }

    func resetBaseline() {
        baseline = relativeAltitude ?? 0
    }

    private func append(_ sample: SensorSample) {
        samples.append(sample)
        if samples.count > maxSamples {
            samples.removeFirst(samples.count - maxSamples)
        }
    }

    func clearSamples() {
        samples.removeAll()
        baseline = 0
    }
}
