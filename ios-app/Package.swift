// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AssignmentSync",
    platforms: [.iOS(.v17)],
    products: [.library(name: "AssignmentSync", targets: ["AssignmentSync"])],
    targets: [.target(name: "AssignmentSync")]
)
