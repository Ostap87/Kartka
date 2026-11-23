// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CWBarcode",
    products: [
        .library(name: "CWBarcode", targets: ["CWBarcode"]),
        .executable(name: "cwbarcode-dump", targets: ["cwbarcode-dump"])
    ],
    targets: [
        .target(name: "CWBarcode"),
        // Writes test barcodes as PBM images so CI can decode them with an
        // independent reader (zbar). Not linked into the app.
        .executableTarget(name: "cwbarcode-dump", dependencies: ["CWBarcode"]),
        .testTarget(name: "CWBarcodeTests", dependencies: ["CWBarcode"])
    ]
)
