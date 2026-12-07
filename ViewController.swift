import UIKit
import WebKit
import CoreMotion

final class ViewController: UIViewController, WKScriptMessageHandler {
    private var webView: WKWebView!
    private let altimeter = CMAltimeter()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        // 1) JS -> Native：注册 bridge 名称
        let contentController = WKUserContentController()
        contentController.add(self, name: "nativeBridge")

        let config = WKWebViewConfiguration()
        config.userContentController = contentController

        webView = WKWebView(frame: view.bounds, configuration: config)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(webView)

        // 2) 加载随 App 打包的 H5 页面
        if let url = Bundle.main.url(forResource: "index", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.loadHTMLString("<h3 style='font-family:sans-serif'>index.html 未加入 Bundle</h3>",
                                   baseURL: nil)
        }
    }

    deinit {
        altimeter.stopRelativeAltitudeUpdates()
        altimeter.stopAbsoluteAltitudeUpdates()
    }

    // MARK: - JS 调 Native
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == "nativeBridge", let cmd = message.body as? String else { return }
        switch cmd {
        case "start": startSensors()
        case "stop":  stopSensors()
        default: break
        }
    }

    private func startSensors() {
        let relOK = CMAltimeter.isRelativeAltitudeAvailable()
        let absOK = CMAltimeter.isAbsoluteAltitudeAvailable()
        emit(["type": "status", "relative": relOK, "absolute": absOK])

        // 气压 + 相对高度
        if relOK {
            altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, error in
                guard let d = data, error == nil else { return }
                self?.emit([
                    "type": "relative",
                    "pressureKPa": d.pressure.doubleValue,          // kPa
                    "pressureHPa": d.pressure.doubleValue * 10,     // hPa（≈1013）
                    "relativeAltitude": d.relativeAltitude.doubleValue,
                    "timestamp": d.timestamp.timeIntervalSince1970
                ])
            }
        }

        // 绝对海拔（iPhone 12+）
        if absOK {
            altimeter.startAbsoluteAltitudeUpdates(to: .main) { [weak self] data, error in
                guard let d = data, error == nil else { return }
                self?.emit([
                    "type": "absolute",
                    "absoluteAltitude": d.altitude.doubleValue,
                    "accuracy": d.accuracy.doubleValue,
                    "timestamp": d.timestamp.timeIntervalSince1970
                ])
            }
        }
    }

    private func stopSensors() {
        altimeter.stopRelativeAltitudeUpdates()
        altimeter.stopAbsoluteAltitudeUpdates()
    }

    // MARK: - Native 调 JS
    private func emit(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__onSensor && window.__onSensor(\(json))",
                                   completionHandler: nil)
    }
}
