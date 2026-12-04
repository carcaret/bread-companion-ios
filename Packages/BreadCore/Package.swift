// swift-tools-version: 6.2
// Motor de la app del pan, un módulo por capa. Domain no depende de nada y no importa Foundation
// (reglas puras, también en Linux); RecipeCatalog (las recetas, con sus recursos) depende solo de
// Domain. Los tests corren también en Linux.
import PackageDescription

let package = Package(
    name: "BreadCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "Domain", targets: ["Domain"]),
        .library(name: "RecipeCatalog", targets: ["RecipeCatalog"]),
    ],
    targets: [
        .target(name: "Domain"),
        .target(name: "RecipeCatalog", dependencies: ["Domain"], resources: [.process("Resources")]),
        .testTarget(name: "DomainTests", dependencies: ["Domain", "RecipeCatalog"]),
        .testTarget(name: "RecipeCatalogTests", dependencies: ["RecipeCatalog", "Domain"]),
    ]
)
