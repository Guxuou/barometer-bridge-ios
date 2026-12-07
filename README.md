# BarometerBridge

iPhone 气压 / 海拔离线采集 App。数据源：Core Motion `CMAltimeter`（本机气压传感器），无需网络。H5 页面随 App 打包，通过 WKWebView JSBridge 桥接。

## 文件

- `project.yml` — xcodegen 工程定义（CI 自动生成 `.xcodeproj`）
- `BarometerBridgeApp.swift` — SwiftUI 入口
- `ViewController.swift` — 传感器采样 + JSBridge
- `index.html` — H5 界面
- `.github/workflows/build.yml` — 云编译 unsigned IPA

## 云编译

push 到 `main` 或手动触发 workflow → Actions 生成 unsigned IPA → 下载 artifact → Windows 上用 Sideloadly 以免费 Apple ID 签名装机。

## 本地 Mac 编译

```bash
brew install xcodegen
xcodegen generate
open BarometerBridge.xcodeproj
```

Xcode 里配 Team 签名 → 数据线连真机 → `⌘R`。

## 单位

`CMAltitudeData.pressure` 为 kPa，H5 显示 hPa（×10）。`relativeAltitude` 为相对起采高度，`absoluteAltitude` 需 iPhone 12+。

> fine-grained token 验证 2026-12-07
