import Foundation
import Engine

/// Talks to Pro Tools' scripting interface: registers once, keeps the session ID, sends one command at a time,
/// and registers again if Pro Tools forgets it (after a restart).
public final class PTSLClient: @unchecked Sendable {
    /// SONICFLOW_PTSL_PORT points it at a stand-in server for tests.
    public static let shared = PTSLClient(port: ProcessInfo.processInfo.environment["SONICFLOW_PTSL_PORT"].flatMap(Int.init) ?? PTSL.port)

    public let host: String
    public let port: Int
    let lock = NSLock()
    var sessionID: String?
    /// The carrier, swappable in tests.
    var transport: @Sendable (_ host: String, _ port: Int, _ message: [UInt8], _ timeoutMs: Int) throws -> [UInt8]

    public init(host: String = PTSL.host, port: Int = PTSL.port,
                transport: (@Sendable (String, Int, [UInt8], Int) throws -> [UInt8])? = nil) {
        self.host = host; self.port = port
        self.transport = transport ?? { host, port, message, timeout in
            try GRPCSocket.call(host: host, port: port, path: PTSL.path, message: message, timeoutMs: timeout)
        }
    }

    /// Sends a command and gives Pro Tools' answer, parsed from JSON ({} when it has none).
    public func send(_ commandText: String, body: JSONValue? = nil, timeoutMs: Int = 5_000) throws -> JSONValue {
        guard let command = PTSL.command(commandText) else {
            throw AutomationError.invalidStep("Pro Tools' scripting interface has no command called \(commandText). Use a name such as SelectTracksByName, or the command's number.")
        }
        lock.lock(); defer { lock.unlock() }
        let json = PTSL.json(PTSL.body(body))
        if command.id == 13 { return try call(command, json: json, timeoutMs: timeoutMs) } // HostReadyCheck needs no registration
        if sessionID == nil { try register(timeoutMs: timeoutMs) }
        do {
            return try call(command, json: json, timeoutMs: timeoutMs)
        } catch let f as PTSL.Failure where f.needsRegistration {
            sessionID = nil
            try register(timeoutMs: timeoutMs)
            return try call(command, json: json, timeoutMs: timeoutMs)
        }
    }

    func register(timeoutMs: Int) throws {
        let answer = try call(PTSL.command("RegisterConnection")!, json: #"{"company_name":"SonicFlow","application_name":"SonicFlow"}"#, timeoutMs: timeoutMs)
        guard case .string(let id)? = answer.objectValue?["session_id"], !id.isEmpty else {
            throw AutomationError.actionFailed("Pro Tools didn't register SonicFlow. Check that Pro Tools 2023.3 or later is open.")
        }
        sessionID = id
    }

    func call(_ command: PTSL.Command, json: String, timeoutMs: Int) throws -> JSONValue {
        let bytes: [UInt8]
        do {
            bytes = try transport(host, port, PTSL.request(command: command.id, sessionID: sessionID ?? "", body: json), timeoutMs)
        } catch is GRPCSocket.Unreachable {
            sessionID = nil
            throw AutomationError.actionFailed("Pro Tools isn't answering on its scripting port. Open Pro Tools 2023.3 or later, with a session.")
        } catch GRPCError.status(let code, let message) {
            if code == 14 { sessionID = nil }
            throw AutomationError.actionFailed(code == 14 ? "Pro Tools isn't answering on its scripting port. Open Pro Tools 2023.3 or later, with a session." : "Pro Tools refused \(command.name): \(message.isEmpty ? "gRPC status \(code)" : message)")
        }
        let r = try PTSL.response(bytes)
        if r.status == PTSL.failed || !r.errorJSON.isEmpty && r.status != PTSL.completed { throw PTSL.failure(command, r) }
        guard r.status == PTSL.completed else {
            throw AutomationError.actionFailed("Pro Tools answered \(command.name) with task status \(r.status), not done or failed.")
        }
        return PTSL.parse(r.body)
    }
}
