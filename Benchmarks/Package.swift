// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "FolioBenchmarks",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        .package(path: ".."),
        .package(url: "https://github.com/tree-sitter/swift-tree-sitter", from: "0.10.0")
    ],
    targets: [
        .target(
            name: "FolioBenchSupport",
            dependencies: [
                .product(name: "FolioReview", package: "FolioReview"),
                .product(name: "FolioModel", package: "FolioReview")
            ]
        ),
        .executableTarget(
            name: "FolioBench",
            dependencies: [
                "FolioBenchSupport",
                .product(name: "FolioReview", package: "FolioReview"),
                .product(name: "FolioModel", package: "FolioReview"),
                .product(name: "FolioHighlight", package: "FolioReview"),
                .product(name: "SwiftTreeSitter", package: "swift-tree-sitter")
            ]
        ),
        .executableTarget(
            name: "FolioSnapshot",
            dependencies: [
                "FolioBenchSupport",
                .product(name: "FolioReview", package: "FolioReview"),
                .product(name: "FolioModel", package: "FolioReview")
            ]
        )
    ]
)
