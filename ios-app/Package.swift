// swift-tools-version: 6.0
import PackageDescription
import Foundation

let standalone = ProcessInfo.processInfo.environment["ASSIGNMENT_STANDALONE"] == "1"

// NSExtensionMain is supplied by Foundation. Retain Swift extension entry points
// even when the generated executable has no direct reference to their symbols.
let extensionLink: [LinkerSetting] = [.unsafeFlags(["-Xlinker","-all_load","-Xlinker","-headerpad","-Xlinker","0x1000"])]

let package = Package(
    name: "AssignmentSync",
    platforms: [.iOS(.v17)],
    products: [.library(name: "AssignmentSync", targets: ["AssignmentSync"]),
        .library(name:"NextDeadline",targets:["NextDeadline"]), .library(name:"ShareDeadline",targets:["ShareDeadline"])],
    targets: [.target(name:"SharedStorage"), .target(name:"NextDeadline", dependencies:["SharedStorage"], linkerSettings:extensionLink + [.unsafeFlags(["-Xlinker","-e","-Xlinker","_main"])]), .target(name:"ShareDeadline", dependencies:["SharedStorage"], linkerSettings:extensionLink), .target(name: "AssignmentSync", dependencies:["SharedStorage"], swiftSettings: standalone ? [] : [.define("PC_COMPANION")])]
)
