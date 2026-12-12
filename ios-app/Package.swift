// swift-tools-version: 6.0
import PackageDescription
import Foundation

let standalone = ProcessInfo.processInfo.environment["ASSIGNMENT_STANDALONE"] == "1"

let package = Package(
    name: "AssignmentSync",
    platforms: [.iOS(.v17)],
    products: [.library(name: "AssignmentSync", targets: ["AssignmentSync"])],
    targets: [.target(name: "AssignmentSync", swiftSettings: standalone ? [] : [.define("PC_COMPANION")])]
)
