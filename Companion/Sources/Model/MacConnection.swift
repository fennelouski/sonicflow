import Foundation
import Remote

/// The live connection to one Mac. It keeps trying until stopped, and never holds a request back to send later: a tap
/// made while offline must not run a command minutes afterwards.
@MainActor
final class MacConnection {
    enum Status: Equatable { case connecting, connected, offline, wrongCertificate }

    private let mac: PairedMac
    private let token: String
    private let onEvent: (RemoteEvent) -> Void
    private let onStatus: (Status) -> Void
    private let onCertificate: (CertificateFingerprint) -> Void
    private var loop: Task<Void, Never>?
    private var socket: URLSessionWebSocketTask?
    private var lastHeard = ContinuousClock.now
    private(set) var status = Status.connecting { didSet { if status != oldValue { onStatus(status) } } }

    init(mac: PairedMac, token: String, onEvent: @escaping (RemoteEvent) -> Void, onStatus: @escaping (Status) -> Void,
         onCertificate: @escaping (CertificateFingerprint) -> Void) {
        self.mac = mac; self.token = token; self.onEvent = onEvent; self.onStatus = onStatus; self.onCertificate = onCertificate
    }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            var backoff = Backoff()
            while !Task.isCancelled {
                guard let self else { return }
                if await self.runOnce() { backoff.reset() }
                if Task.isCancelled || self.status == .wrongCertificate { return }
                self.status = .offline
                try? await Task.sleep(for: .seconds(backoff.next()))
            }
        }
    }

    func stop() {
        loop?.cancel(); loop = nil
        socket?.cancel(with: .goingAway, reason: nil); socket = nil
    }

    /// False when not connected; nothing is sent.
    @discardableResult func send(_ request: RemoteRequest) -> Bool {
        guard status == .connected, let socket, let text = try? request.encoded() else { return false }
        socket.send(.string(text)) { _ in }
        return true
    }

    /// One connection, from opening to closing. True if the Mac let this device in.
    private func runOnce() async -> Bool {
        guard let url = mac.address.url(scheme: "wss", path: "/ws"), let hello = try? RemoteRequest.hello(token: token).encoded() else { return false }
        let delegate = PinnedDelegate(expected: .key(mac.key))
        let session = PinnedDelegate.session(delegate)
        let ws = session.webSocketTask(with: url)
        // Snapshots carry the keys' pictures.
        ws.maximumMessageSize = 32 * 1024 * 1024
        socket = ws
        ws.resume()
        lastHeard = .now
        let watchdog = Task { [weak self] in
            // A Mac that goes to sleep or out of range doesn't say goodbye.
            var n = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                guard let self, !Task.isCancelled else { return }
                if .now - self.lastHeard > .seconds(10) { ws.cancel(); return }
                n += 1
                self.send(.ping(n))
            }
        }
        defer {
            watchdog.cancel()
            ws.cancel()
            session.invalidateAndCancel()
            if socket === ws { socket = nil }
        }
        var letIn = false
        do {
            try await ws.send(.string(hello))
            while !Task.isCancelled {
                let data: Data
                switch try await ws.receive() {
                case .string(let s): data = Data(s.utf8)
                case .data(let d): data = d
                @unknown default: continue
                }
                lastHeard = .now
                // Decoded off the main thread: a snapshot with pictures is large, and drags must stay smooth.
                guard let event = await Task.detached(priority: .userInitiated, operation: { try? RemoteEvent(data) }).value else { continue }
                if Task.isCancelled { break }
                if case .welcome = event {
                    letIn = true; status = .connected
                    if let c = delegate.seen?.certificate, c != mac.certificate { onCertificate(c) }
                }
                onEvent(event)
            }
        } catch {
            if delegate.mismatched, !Task.isCancelled { status = .wrongCertificate }
        }
        return letIn
    }
}
