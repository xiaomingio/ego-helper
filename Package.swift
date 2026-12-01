// swift-tools-version: 6.0
// 文件说明: 定义原生 macOS 应用的 Swift Package 构建入口。
import PackageDescription

let package = Package(
    name: "EgoSpaceSwitcher",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "EgoSpaceSwitcher"),
        .testTarget(name: "EgoSpaceSwitcherTests", dependencies: ["EgoSpaceSwitcher"])
    ],
    swiftLanguageModes: [.v5]
)
