// swift-tools-version: 6.2
// Motor de la app del pan, un módulo por capa. Domain no depende de nada y no importa Foundation
// (reglas puras, también en Linux); RecipeCatalog (las recetas, con sus recursos) depende solo de
// Domain. Application (los datos de la app, sus puertos y la copia en GitHub) depende de Domain;
// Adapters (el fichero JSON y GitHub), de Application y Domain; Presentation (los textos de las pantallas), de
// Domain; ViewModels (el estado de cada pantalla, @Observable), de Application, Presentation y
// Domain; AppleAdapters (avisos locales, portapapeles, Llavero y red, tras `#if canImport`: en Linux compila
// vacío), de Application y Domain; BreadCoreTesting (dobles y tests de contrato), de Application,
// Domain y RecipeCatalog. Solo las apps conocen los adaptadores. Los tests corren también en Linux.
import PackageDescription

let package = Package(
    name: "BreadCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "Domain", targets: ["Domain"]),
        .library(name: "RecipeCatalog", targets: ["RecipeCatalog"]),
        .library(name: "Application", targets: ["Application"]),
        .library(name: "Adapters", targets: ["Adapters"]),
        .library(name: "AppleAdapters", targets: ["AppleAdapters"]),
        .library(name: "Presentation", targets: ["Presentation"]),
        .library(name: "ViewModels", targets: ["ViewModels"]),
    ],
    targets: [
        .target(name: "Domain"),
        .target(name: "RecipeCatalog", dependencies: ["Domain"], resources: [.process("Resources")]),
        .target(name: "Application", dependencies: ["Domain"]),
        .target(name: "Adapters", dependencies: ["Application", "Domain"]),
        .target(name: "AppleAdapters", dependencies: ["Application", "Domain"]),
        .target(name: "Presentation", dependencies: ["Domain"]),
        .target(name: "ViewModels", dependencies: ["Application", "Presentation", "Domain"]),
        // Para los tests: dobles de los puertos y tests de contrato que cualquier adaptador debe pasar.
        .target(name: "BreadCoreTesting", dependencies: ["Application", "Domain", "RecipeCatalog"]),
        .testTarget(name: "DomainTests", dependencies: ["Domain", "RecipeCatalog"]),
        .testTarget(name: "RecipeCatalogTests", dependencies: ["RecipeCatalog", "Domain"]),
        .testTarget(name: "ApplicationTests", dependencies: ["Application", "Domain", "RecipeCatalog", "Presentation", "BreadCoreTesting"]),
        .testTarget(name: "PresentationTests", dependencies: ["Presentation", "Domain", "RecipeCatalog"]),
        // Fixtures/v1/bread-data.json: un fichero real de la versión 1, que siempre se tiene que poder leer.
        .testTarget(name: "AdaptersTests", dependencies: ["Adapters", "Application", "Domain", "BreadCoreTesting"],
                    resources: [.copy("Fixtures")]),
        .testTarget(
            name: "ViewModelsTests",
            dependencies: ["ViewModels", "Application", "Presentation", "Domain", "RecipeCatalog", "BreadCoreTesting"]),
    ]
)
