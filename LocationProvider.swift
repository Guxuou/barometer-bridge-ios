import Foundation
import CoreLocation
import Combine

enum GeocodeState {
    case idle
    case loading
    case done
    case failed

    var text: String {
        switch self {
        case .idle: return "地址待解析"
        case .loading: return "正在解析地址…"
        case .done: return ""
        case .failed: return "地址需联网解析"
        }
    }
}

/// GPS 数据源：经纬度、GPS 海拔、精度、速度，以及反向地理编码得到的中文地址。
final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var latitude: Double?
    @Published private(set) var longitude: Double?
    @Published private(set) var gpsAltitude: Double?
    @Published private(set) var verticalAccuracy: Double?
    @Published private(set) var horizontalAccuracy: Double?
    @Published private(set) var speed: Double?
    @Published private(set) var lastUpdate: Date?
    @Published private(set) var authStatus: CLAuthorizationStatus = .notDetermined

    /// 格式化后的地址，如「广东省 深圳市 南山区 科技南路」
    @Published private(set) var placeName: String?
    /// 兴趣点或门牌级名称
    @Published private(set) var placeDetail: String?
    @Published private(set) var geocodeState: GeocodeState = .idle

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var lastGeocodedLocation: CLLocation?
    private var lastGeocodeTime: Date?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        authStatus = manager.authorizationStatus
    }

    var authText: String {
        switch authStatus {
        case .notDetermined: return "等待授权"
        case .restricted: return "定位受限"
        case .denied: return "定位被拒绝，请到设置中开启"
        case .authorizedWhenInUse: return "使用期间定位"
        case .authorizedAlways: return "始终允许定位"
        @unknown default: return "未知状态"
        }
    }

    func start() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        default:
            break
        }
    }

    func stop() {
        manager.stopUpdatingLocation()
        geocoder.cancelGeocode()
    }

    // MARK: - 反向地理编码

    /// 位移超过 100 m 或距上次解析超过 2 分钟才重新请求，避免触发系统限流
    private func needsGeocode(_ location: CLLocation) -> Bool {
        guard let lastLocation = lastGeocodedLocation, let lastTime = lastGeocodeTime else {
            return true
        }
        if location.distance(from: lastLocation) > 100 { return true }
        return Date().timeIntervalSince(lastTime) > 120
    }

    private func reverseGeocode(_ location: CLLocation) {
        guard !geocoder.isGeocoding else { return }
        lastGeocodedLocation = location
        lastGeocodeTime = Date()
        geocodeState = .loading

        geocoder.reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "zh_CN")) { [weak self] placemarks, error in
            guard let self = self else { return }

            if error != nil {
                // 最常见原因是无网络（kCLErrorNetwork），保留经纬度展示
                self.geocodeState = .failed
                return
            }

            guard let placemark = placemarks?.first else {
                self.geocodeState = .failed
                return
            }

            self.placeName = self.buildAddress(from: placemark)
            self.placeDetail = placemark.name
            self.geocodeState = .done
        }
    }

    private func buildAddress(from placemark: CLPlacemark) -> String {
        let candidates = [
            placemark.administrativeArea,
            placemark.locality,
            placemark.subLocality,
            placemark.thoroughfare,
            placemark.subThoroughfare
        ]

        var parts: [String] = []
        for candidate in candidates {
            guard let text = candidate, !text.isEmpty else { continue }
            if parts.last != text {
                parts.append(text)
            }
        }
        return parts.joined(separator: " ")
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authStatus = manager.authorizationStatus
        if manager.authorizationStatus == .authorizedWhenInUse ||
            manager.authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        latitude = loc.coordinate.latitude
        longitude = loc.coordinate.longitude
        gpsAltitude = loc.altitude
        verticalAccuracy = loc.verticalAccuracy >= 0 ? loc.verticalAccuracy : nil
        horizontalAccuracy = loc.horizontalAccuracy >= 0 ? loc.horizontalAccuracy : nil
        speed = loc.speed >= 0 ? loc.speed : nil
        lastUpdate = loc.timestamp

        if needsGeocode(loc) {
            reverseGeocode(loc)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // 瞬时定位失败（如室内）不打断界面展示，保留上一次有效值
    }
}
