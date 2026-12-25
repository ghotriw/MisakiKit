// swift-tools-version: 6.2
import PackageDescription

// An app that links the core and the fallbacks together. Product conflicts are invisible inside MisakiKit itself.
let package = Package(
  name: "Consumer",
  platforms: [.macOS(.v15)],
  dependencies: [.package(name: "MisakiKit", path: "../..")],
  targets: [
    .executableTarget(name: "Consumer", dependencies: [
      .product(name: "MisakiKit", package: "MisakiKit"),
      .product(name: "MisakiCoreAIFallback", package: "MisakiKit"),
      .product(name: "MisakiMLXFallback", package: "MisakiKit"),
    ])
  ]
)
