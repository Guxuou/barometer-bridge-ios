import SwiftUI

@main
struct BarometerBridgeApp: App {
    var body: some Scene {
        WindowGroup {
            BridgeContainer()
        }
    }
}

// SwiftUI 入口包装 UIKit 页面
struct BridgeContainer: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ViewController {
        ViewController()
    }

    func updateUIViewController(_ uiViewController: ViewController, context: Context) {}
}
