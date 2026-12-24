import Foundation
import Engine
import Actions

/// A scripted host for tests: answers prompts from a queue and records what the engine asked for.
final class TestHost: AutomationHost, @unchecked Sendable {
    var answers: [String: JSONValue] = [:]
    var versions: [String: String] = [:]
    var prompted: [String] = []
    var released = false
    var preparedDestructive = false
    let lock = NSLock()

    func appVersion(_ bundleID: String) -> String? { versions[bundleID] }
    func prompt(_ input: CommandInput, commandName: String) async throws -> JSONValue {
        lock.withLock { prompted.append(input.key) }
        guard let a = answers[input.key] else { throw AutomationError.cancelledByUser }
        return a
    }
    func releaseHeldInputs() { released = true }
    var menus: [MenuShortcut]?
    func menuShortcuts(app: String) -> [MenuShortcut]? { menus }
    func prepareForDestructiveCommand(app: String?) async { preparedDestructive = true }
    func machineVariables() -> [String: JSONValue] { ["room": "A"] }
    /// What a Stream Deck chooser answers; nil means no Stream Deck.
    var hardwareAnswer: String?
    var hardwareAsked: [String] = []
    func chooseOnHardware(prompt: String, options: [String], device: String?) async throws -> String? {
        lock.withLock { hardwareAsked.append(prompt) }
        return hardwareAnswer
    }
}

/// Records calls in order so tests can check sequencing.
final class Recorder: @unchecked Sendable {
    private var items: [String] = []
    private let lock = NSLock()
    func add(_ s: String) { lock.lock(); items.append(s); lock.unlock() }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return items }
}

func makeEngine(_ commands: [Command], host: TestHost = TestHost(), configure: (ActionRegistry, Recorder) -> Void = { _, _ in }) -> (Engine, Recorder, TestHost) {
    let registry = ActionRegistry()
    PortableActions.register(registry)
    let rec = Recorder()
    registry.register("test.record") { step, _ in rec.add(step["value"]?.stringValue ?? ""); return step["value"] ?? .null }
    configure(registry, rec)
    let byID = Dictionary(uniqueKeysWithValues: commands.map { ($0.id, $0) })
    let engine = Engine(registry: registry, host: host, resolve: { byID[$0] })
    return (engine, rec, host)
}

func tempDir() -> URL {
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("pb-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}
