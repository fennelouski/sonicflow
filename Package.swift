// swift-tools-version: 5.10
// SonicFlow: free, open source studio automation for macOS.
// Folder layout follows the PRD: /App /Engine /Actions /ScriptAPI /Triggers /Server /Surfaces /Sync /Themes /Packs /Docs /Tests
import PackageDescription

var products: [Product] = [
    .library(name: "SonicFlowKit", targets: ["Engine", "Actions", "Triggers", "Server", "Sync", "Themes", "ScriptAPI", "Core"]),
    // What the iPhone and iPad app in Companion/ is built on.
    .library(name: "SonicFlowRemoteKit", targets: ["Remote", "SurfaceWire"]),
    .executable(name: "sonicflow-cli", targets: ["CLI"]),
]

var targets: [Target] = [
    // Command model, file formats, library, runner, run log, search. Foundation only, builds on Linux.
    .target(name: "Engine", path: "Engine"),
    // Built-in actions. Cross-platform ones live at the top, macOS ones under Mac/ behind #if os(macOS).
    .target(name: "Actions", dependencies: ["Engine"], path: "Actions"),
    // Trigger resolution, OSC/MIDI codecs, Stream Deck protocol, and the macOS listeners.
    .target(name: "Triggers", dependencies: ["Engine"], path: "Triggers"),
    // Local HTTP + WebSocket server for phone and tablet surfaces.
    .target(name: "Server", dependencies: ["Engine", "SurfaceWire"], path: "Server"),
    // What the Mac sends phones and tablets. Foundation only, so the Mac and the iPhone and iPad app share it.
    .target(name: "SurfaceWire", path: "Wire"),
    // The iPhone and iPad app's side of the connection, without its screens. Foundation only, builds and tests on Linux.
    .target(name: "Remote", dependencies: ["SurfaceWire"], path: "Remote"),
    // Shared folder and git sync, history and conflicts.
    .target(name: "Sync", dependencies: ["Engine"], path: "Sync"),
    // Theme model, built-in themes and WCAG contrast checks.
    .target(name: "Themes", dependencies: ["Engine"], path: "Themes", resources: [.copy("Builtin")]),
    // JavaScriptCore bindings (macOS). Type definitions ship in ScriptAPI/types.
    .target(name: "ScriptAPI", dependencies: ["Engine", "Actions"], path: "ScriptAPI", resources: [.copy("types")]),
    // Wires library, engine, themes and the surface server together. Shared by the app and the CLI.
    .target(name: "Core", dependencies: ["Engine", "Actions", "Server", "Themes", "Triggers"], path: "Core"),
    // Headless runner: run, lint and serve commands from a terminal.
    .executableTarget(name: "CLI", dependencies: ["Core", "Engine", "Actions", "Server", "Themes", "Triggers", "ScriptAPI"], path: "CLI"),

    .testTarget(name: "EngineTests", dependencies: ["Engine", "Actions"], path: "Tests/EngineTests"),
    .testTarget(name: "ScriptRunnerTests", dependencies: ["ScriptAPI", "Engine", "Actions"], path: "Tests/ScriptRunnerTests"),
    .testTarget(name: "TriggersTests", dependencies: ["Triggers", "Engine", "Actions"], path: "Tests/TriggersTests"),
    .testTarget(name: "ServerTests", dependencies: ["Server", "Engine"], path: "Tests/ServerTests"),
    .testTarget(name: "RemoteTests", dependencies: ["Remote", "Server", "Engine", "SurfaceWire"], path: "Tests/RemoteTests"),
    .testTarget(name: "SyncTests", dependencies: ["Sync", "Engine"], path: "Tests/SyncTests"),
    .testTarget(name: "ThemesTests", dependencies: ["Themes", "Engine"], path: "Tests/ThemesTests"),
    .testTarget(name: "CoreTests", dependencies: ["Core", "Engine", "Server", "Actions", "Triggers"], path: "Tests/CoreTests"),
]

#if os(macOS)
// The SwiftUI app only builds on macOS. scripts/build-app.sh wraps it in a signed .app bundle.
products.append(.executable(name: "SonicFlow", targets: ["App"]))
targets.append(
    .executableTarget(
        name: "App",
        dependencies: ["Core", "Engine", "Actions", "Triggers", "Server", "Sync", "Themes", "ScriptAPI"],
        path: "App",
        exclude: ["Info.plist", "SonicFlow.entitlements"],
        resources: [.copy("Resources")]
    )
)
#endif

let package = Package(
    name: "SonicFlow",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: products,
    targets: targets
)
