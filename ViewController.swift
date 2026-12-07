import UIKit
import WebKit
import CoreMotion

final class ViewController: UIViewController, WKScriptMessageHandler {
    private var webView: WKWebView!
    private let altimeter = CMAltimeter()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let contentController = WKUserContentController()
        contentController.add(self, name: "nativeBridge")
        let config = WKWebViewConfiguration()
        config.userContentController = contentController

        webView = WKWebView(frame: view.bounds, configuration: config)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(webView)

        // H5 界面直接内嵌在代码里，不依赖 Bundle 资源
        webView.loadHTMLString(Self.pageHTML, baseURL: nil)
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

        if relOK {
            altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, error in
                guard let d = data, error == nil else { return }
                self?.emit([
                    "type": "relative",
                    "pressureKPa": d.pressure.doubleValue,
                    "pressureHPa": d.pressure.doubleValue * 10,
                    "relativeAltitude": d.relativeAltitude,
                    "timestamp": d.timestamp
                ])
            }
        }

        if absOK {
            altimeter.startAbsoluteAltitudeUpdates(to: .main) { [weak self] data, error in
                guard let d = data, error == nil else { return }
                self?.emit([
                    "type": "absolute",
                    "absoluteAltitude": d.altitude,
                    "accuracy": d.accuracy,
                    "timestamp": d.timestamp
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

    // MARK: - 内嵌 H5
    private static let pageHTML = """
    <!doctype html>
    <html lang="zh-CN">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
    <title>气压 / 海拔</title>
    <style>
      body { font-family: -apple-system, sans-serif; margin: 20px; background: #f5f5f7; color: #1c1c1e; }
      h3 { margin: 0 0 14px; }
      .row { background: #fff; border-radius: 10px; padding: 12px 14px; margin-bottom: 10px; }
      .k { color: #6e6e73; font-size: 13px; }
      .v { font-size: 24px; font-weight: 600; margin-top: 2px; }
      button { border: 0; border-radius: 8px; padding: 12px 20px; font-size: 16px;
               background: #007aff; color: #fff; margin: 6px 6px 6px 0; }
      button.gray { background: #8e8e93; }
      #status { font-size: 13px; color: #6e6e73; margin-top: 12px; }
    </style>
    </head>
    <body>
    <h3>气压 / 海拔（原生传感器）</h3>
    <div class="row"><div class="k">气压</div><div class="v"><span id="p">--</span> hPa</div></div>
    <div class="row"><div class="k">相对高度（相对开始采样时）</div><div class="v"><span id="r">--</span> m</div></div>
    <div class="row"><div class="k">绝对海拔</div><div class="v"><span id="a">--</span> m</div></div>
    <button onclick="call('start')">开始</button>
    <button class="gray" onclick="call('stop')">停止</button>
    <div id="status">点击「开始」后授权运动与方向访问</div>

    <script>
    function call(cmd) {
      var h = window.webkit && window.webkit.messageHandlers.nativeBridge;
      if (!h) { document.getElementById('status').textContent = '桥接不可用'; return; }
      h.postMessage(cmd);
    }
    window.__onSensor = function (d) {
      var set = function (id, v) { document.getElementById(id).textContent = Number(v).toFixed(2); };
      if (d.type === 'status') {
        document.getElementById('status').textContent =
          '气压/相对高度：' + (d.relative ? '可用' : '不可用') +
          '　绝对海拔：' + (d.absolute ? '可用' : '不可用');
      } else if (d.type === 'relative') {
        set('p', d.pressureHPa);
        set('r', d.relativeAltitude);
      } else if (d.type === 'absolute') {
        set('a', d.absoluteAltitude);
      }
    };
    </script>
    </body>
    </html>
    """
}
