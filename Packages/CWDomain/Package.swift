// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CWDomain",
    products: [.library(name: "CWDomain", targets: ["CWDomain"])],
    targets: [
        .target(name: "CWDomain"),
        .testTarget(name: "CWDomainTests", dependencies: ["CWDomain"])
    ]
)
