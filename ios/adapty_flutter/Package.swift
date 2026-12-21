// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "adapty_flutter",
    platforms: [
        .iOS("15.0"),
    ],
    products: [
        .library(name: "adapty-flutter", targets: ["adapty_flutter"]),
    ],
    // No dependency on the FlutterFramework package that Flutter 3.41+ generates: the plugin supports Flutter 3.32,
    // where ../FlutterFramework does not exist and SwiftPM would fail to resolve. Add .package(name: "FlutterFramework",
    // path: "../FlutterFramework") and its product once the floor in pubspec.yaml is 3.41 or higher
    // (test/tool/swiftpm_flutter_framework_test.dart).
    // Naming FlutterFramework here also silences flutter's example-build check (a substring match on this file), so
    // the warning no longer reminds anyone; the test does.
    dependencies: [
        // Pinned exactly to the iOS 4.8.0 stable release; the Flutter bridge (AdaptyPlugin) targets this
        // exact native version, so we must not resolve to newer 4.x releases it wasn't built against.
        .package(url: "https://github.com/adaptyteam/AdaptySDK-iOS.git", exact: "4.8.0"),
    ],
    targets: [
        .target(
            name: "adapty_flutter",
            dependencies: [
                .product(name: "Adapty", package: "AdaptySDK-iOS"),
                .product(name: "AdaptyUI", package: "AdaptySDK-iOS"),
                .product(name: "AdaptyPlugin", package: "AdaptySDK-iOS"),
            ],
            // Bridge sources are not Swift 6 strict-concurrency clean.
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
