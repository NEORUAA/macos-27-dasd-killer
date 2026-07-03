// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DasdWatchdogMenuBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "DasdWatchdogMenuBar", targets: ["DasdWatchdogMenuBar"])
    ],
    targets: [
        .executableTarget(
            name: "DasdWatchdogMenuBar",
            path: "Sources"
        )
    ]
)
