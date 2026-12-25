// swift-tools-version: 6.2
import Foundation
import PackageDescription

// Los recursos de cada .exe (el icono y, en el askpass, el manifiesto): desktop.ps1 compila su .rc a .res antes de
// construir. Sin él (otro entorno) se enlaza sin ellos.
func recursos(_ exe: String) -> [String] {
    let res = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent(exe + ".res").path
    return FileManager.default.fileExists(atPath: res) ? ["-Xlinker", res] : []
}

let package = Package(
    name: "NetDeckWindows",
    dependencies: [
        .package(name: "Terminal-NetDeck", path: "../.."),
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.6"),
        .package(url: "https://github.com/moreSwift/swift-winui.git", exact: "0.1.1"),
    ],
    targets: [
        .executableTarget(
            name: "NetDeckAskpass",
            dependencies: [.product(name: "NetDeckCore", package: "Terminal-NetDeck")],
            linkerSettings: [.unsafeFlags(recursos("NetDeckAskpass"))]
        ),
        .executableTarget(
            name: "NetDeckWindows",
            dependencies: [
                .product(name: "NetDeckCore", package: "Terminal-NetDeck"),
                .product(name: "SwiftTerm", package: "SwiftTerm"),
                .product(name: "WinUI", package: "swift-winui"),
            ],
            linkerSettings: [
                .linkedLibrary("WindowsFoundation"),
                .linkedLibrary("WinAppSDK"),
                .linkedLibrary("UWP"),
                // App gráfica, sin ventana de consola detrás. Con -Xlinker: suelto, clang tomaba «/SUBSYSTEM…» por
                // una ruta. Swift genera `main`, no `WinMain`: de ahí el punto de entrada.
                .unsafeFlags(["-Xlinker", "/SUBSYSTEM:WINDOWS", "-Xlinker", "/ENTRY:mainCRTStartup"] + recursos("NetDeckWindows")),
            ]
        ),
    ],
    swiftLanguageModes: [.v5]
)
