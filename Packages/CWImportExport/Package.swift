// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CWImportExport",
    products: [.library(name: "CWImportExport", targets: ["CWImportExport"])],
    targets: [
        .target(name: "CWImportExport"),
        .testTarget(name: "CWImportExportTests", dependencies: ["CWImportExport"])
    ]
)
