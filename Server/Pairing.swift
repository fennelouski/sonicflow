import Foundation
import Engine

public struct PairedDevice: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// SHA-256 of the device token. The token itself lives only on the device.
    public var tokenHash: String
    public var pairedAt: Date
    public var lastSeen: Date?

    public init(id: String, name: String, tokenHash: String, pairedAt: Date, lastSeen: Date? = nil) {
        self.id = id; self.name = name; self.tokenHash = tokenHash; self.pairedAt = pairedAt; self.lastSeen = lastSeen
    }
}

/// A new device scans a QR code and gets a token. Unpaired devices get nothing.
public final class PairingStore: @unchecked Sendable {
    public struct PendingCode: Sendable { public var code: String; public var expires: Date; var failures: Int }

    public static let codeLifetime: TimeInterval = 600
    public static let maxFailures = 5

    private let url: URL?
    private let lock = NSLock()
    private var _devices: [PairedDevice] = []
    private var pending: PendingCode?

    public init(url: URL?) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url) {
            _devices = (try? JSONDecoder.iso.decode([PairedDevice].self, from: data)) ?? []
        }
    }

    public var devices: [PairedDevice] { lock.lock(); defer { lock.unlock() }; return _devices }

    /// A fresh six-digit code, shown on the Mac and inside the QR code. Valid for ten minutes and one use.
    public func startPairing(now: Date = Date()) -> String {
        let code = String(format: "%06d", Int.random(in: 0...999_999))
        lock.lock(); pending = PendingCode(code: code, expires: now.addingTimeInterval(Self.codeLifetime), failures: 0); lock.unlock()
        return code
    }

    public var currentCode: PendingCode? { lock.lock(); defer { lock.unlock() }; return pending }

    public func cancelPairing() { lock.lock(); pending = nil; lock.unlock() }

    public enum PairError: Error, Equatable { case noPairingInProgress, wrongCode, expired, tooManyAttempts }

    /// Exchanges a code for a device token.
    public func pair(code: String, deviceName: String, now: Date = Date()) throws -> (device: PairedDevice, token: String) {
        lock.lock(); defer { lock.unlock() }
        guard var p = pending else { throw PairError.noPairingInProgress }
        guard now < p.expires else { pending = nil; throw PairError.expired }
        guard code.filter(\.isNumber) == p.code else {
            p.failures += 1
            pending = p.failures >= Self.maxFailures ? nil : p
            throw p.failures >= Self.maxFailures ? PairError.tooManyAttempts : PairError.wrongCode
        }
        pending = nil
        return addDeviceLocked(name: deviceName, fallback: "Phone or tablet", now: now)
    }

    /// Pairs the Mac's own deck window, with no code: only the app itself calls this, and it reaches the server
    /// over loopback. A phone's pending code is left as it was.
    public func pairLocal(deviceName: String = "This Mac", now: Date = Date()) -> (device: PairedDevice, token: String) {
        lock.lock(); defer { lock.unlock() }
        return addDeviceLocked(name: deviceName, fallback: "This Mac", now: now)
    }

    private func addDeviceLocked(name deviceName: String, fallback: String, now: Date) -> (device: PairedDevice, token: String) {
        var bytes = [UInt8](repeating: 0, count: 32)
        for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255) }
        let token = bytes.map { String(format: "%02x", $0) }.joined()
        let name = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let device = PairedDevice(id: IDGenerator.make(), name: name.isEmpty ? fallback : String(name.prefix(60)),
                                  tokenHash: SHA256.hex(Data(token.utf8)), pairedAt: now, lastSeen: now)
        _devices.append(device)
        persistLocked()
        return (device, token)
    }

    public func device(forToken token: String?) -> PairedDevice? {
        guard let token, !token.isEmpty else { return nil }
        let h = SHA256.hex(Data(token.utf8))
        lock.lock(); defer { lock.unlock() }
        guard let i = _devices.firstIndex(where: { $0.tokenHash == h }) else { return nil }
        _devices[i].lastSeen = Date()
        return _devices[i]
    }

    public func revoke(_ id: String) {
        lock.lock(); _devices.removeAll { $0.id == id }; persistLocked(); lock.unlock()
    }

    private func persistLocked() {
        guard let url else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Library.encoder.encode(_devices).write(to: url, options: .atomic)
    }
}
