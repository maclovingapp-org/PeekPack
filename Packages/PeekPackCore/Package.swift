// swift-tools-version: 6.0
// PeekPackCore: everything PeekPack knows about files, with no interface code.
// Type detection, text decoding, syntax tokens, the data, table, archive, subtitle, log
// and notebook models, and the shared settings. The PeekPackKit framework renders it.
import PackageDescription

let package = Package(
    name: "PeekPackCore",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "PeekPackCore", targets: ["PeekPackCore"]),
    ],
    dependencies: [
        // Apple's Markdown parser (cmark-gfm underneath): tables, task lists, strikethrough. Apache 2.0.
        .package(url: "https://github.com/swiftlang/swift-markdown", exact: "0.7.3"),
        // cmark-gfm itself, which swift-markdown already brings: it measures nesting without recursion. BSD.
        .package(url: "https://github.com/swiftlang/swift-cmark.git", from: "0.7.0"),
        // YAML with document order kept (LibYAML underneath). MIT.
        .package(url: "https://github.com/jpsim/Yams", exact: "6.2.2"),
    ],
    targets: [
        // The system's libarchive (BSD), declared by our own minimal header.
        .systemLibrary(name: "CArchive"),
        .target(
            name: "PeekPackCore",
            dependencies: [
                "CArchive",
                .product(name: "Markdown", package: "swift-markdown"),
                .product(name: "cmark-gfm", package: "swift-cmark"),
                .product(name: "cmark-gfm-extensions", package: "swift-cmark"),
                .product(name: "Yams", package: "Yams"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PeekPackCoreTests",
            dependencies: ["PeekPackCore"]
        ),
    ]
)
