// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
  name: "MisakiKit",
  platforms: [
    .iOS(.v18), .macOS(.v15)
  ],
  products: [
    .library(
      name: "MisakiKit",
      type: .dynamic,
      targets: ["MisakiKit"]
    ),
    // Fork: BART fallback on Core AI (iOS/macOS 27). Separate so that MisakiKit itself keeps its platforms.
    .library(
      name: "MisakiCoreAIFallback",
      targets: ["MisakiCoreAIFallback"]
    ),
    .library(name: "MisakiMLXFallback", targets: ["MisakiMLXFallback"]),
  ],
  traits: [
    .trait(name: "EnableMLX", description: "Enable the MLX BART pronunciation fallback.")
  ],
  dependencies: [
    .package(url: "https://github.com/ml-explore/mlx-swift", exact: "0.30.2")
  ],
  targets: [
    .executableTarget(
      name: "POSBenchmark",
      dependencies: ["MisakiKit"],
      path: "Benchmarks/POS/Runner"
    ),
    .target(
      name: "MisakiMLXFallback",
      dependencies: [
        "MisakiKit",
        .product(name: "MLX", package: "mlx-swift", condition: .when(traits: ["EnableMLX"])),
        .product(name: "MLXNN", package: "mlx-swift", condition: .when(traits: ["EnableMLX"])),
      ],
      resources: [.copy("Resources")]
    ),
    .target(
      name: "MisakiKit",
      resources: [
        .copy("Resources")
      ]
    ),
    .target(
      name: "MisakiCoreAIFallback",
      dependencies: ["MisakiKit"]
    ),
    .testTarget(
      name: "MisakiKitTests",
      dependencies: ["MisakiKit"],
      resources: [.copy("Fixtures")]
    ),
    .testTarget(
      name: "MisakiCoreAIFallbackTests",
      dependencies: [
        "MisakiCoreAIFallback", "MisakiKit",
        .product(name: "MLX", package: "mlx-swift", condition: .when(traits: ["EnableMLX"])),
        .target(name: "MisakiMLXFallback", condition: .when(traits: ["EnableMLX"])),
      ],
      resources: [.copy("Fixtures")]
    ),
  ]
)
