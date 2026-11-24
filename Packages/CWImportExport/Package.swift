// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CWImportExport",
    products: [.library(name: "CWImportExport", targets: ["CWImportExport"])],
    dependencies: [.package(path: "../CWDomain")],
    targets: [
        .target(name: "CWImportExport", dependencies: [.product(name: "CWDomain", package: "CWDomain")]),
        .testTarget(name: "CWImportExportTests",
                    dependencies: ["CWImportExport", .product(name: "CWDomain", package: "CWDomain")])
    ]
)
