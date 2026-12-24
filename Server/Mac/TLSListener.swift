#if os(macOS)
import Foundation
import Network
import Security
import Engine

/// HTTPS and WSS for phone and tablet surfaces, with a self-signed certificate made on first run.
/// Browsers show a one-time warning for the certificate. The iPhone and iPad app doesn't: the pairing QR code carries
/// the certificate's fingerprint, and the app talks only to a Mac that has it.
public final class TLSListener: @unchecked Sendable {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "TLSListener")
    private let handler: (ByteStream) -> Void
    public private(set) var boundPort: UInt16 = 0
    public let identity: SelfSignedIdentity

    public init(identity: SelfSignedIdentity, handler: @escaping (ByteStream) -> Void) {
        self.identity = identity
        self.handler = handler
    }

    /// With `advertisedName`, the Mac also shows up by that name in the iPhone and iPad app's list of Macs.
    public func start(port: UInt16, advertisedName: String? = nil) throws {
        let tls = NWProtocolTLS.Options()
        guard let secIdentity = sec_identity_create(identity.identity) else { throw ServerError.badRequest("Couldn't load the certificate.") }
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, secIdentity)
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        let params = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        params.allowLocalEndpointReuse = true
        let l = try NWListener(using: params, on: NWEndpoint.Port(rawValue: port) ?? .any)
        if let advertisedName {
            // Only where to connect and which certificate to expect. Nothing here lets a device in: that takes pairing.
            let txt = NWTXTRecord([RemoteService.hostKey: MachineName.network, RemoteService.portKey: String(port),
                                   RemoteService.certificateKey: identity.fingerprint])
            l.service = NWListener.Service(name: advertisedName, type: RemoteService.type, txtRecord: txt)
        }
        let sem = DispatchSemaphore(value: 0)
        var failure: Error?
        l.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.boundPort = l.port?.rawValue ?? 0
                sem.signal()
            case .failed(let e):
                failure = e
                sem.signal()
            default: break
            }
        }
        l.newConnectionHandler = { [weak self] conn in
            guard let self else { return }
            let stream = NWByteStream(conn)
            conn.start(queue: DispatchQueue(label: "surface.conn"))
            Thread.detachNewThread { self.handler(stream) }
        }
        l.start(queue: queue)
        _ = sem.wait(timeout: .now() + 5)
        if let failure { throw ServerError.badRequest("Port \(port) is in use (\(failure.localizedDescription)).") }
        listener = l
    }

    public func stop() {
        listener?.cancel()
        listener = nil
    }
}

/// Wraps an NWConnection as the blocking ByteStream the server's handler expects.
final class NWByteStream: ByteStream, @unchecked Sendable {
    let conn: NWConnection
    init(_ c: NWConnection) { conn = c }

    var peerAddress: String {
        if case .hostPort(let host, _) = conn.endpoint {
            switch host {
            case .ipv4(let a): return "\(a)"
            case .ipv6(let a): return "\(a)".components(separatedBy: "%").first ?? "\(a)"
            case .name(let n, _): return n
            @unknown default: return ""
            }
        }
        return ""
    }

    func read() -> Data? {
        let sem = DispatchSemaphore(value: 0)
        var out: Data?
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, complete, error in
            if let data, !data.isEmpty { out = data } else if complete || error != nil { out = nil }
            sem.signal()
        }
        sem.wait()
        return out
    }

    func write(_ data: Data) {
        conn.send(content: data, completion: .idempotent)
    }

    func close() {
        conn.send(content: nil, isComplete: true, completion: .contentProcessed { [conn] _ in conn.cancel() })
    }
}

/// A self-signed certificate kept in the library folder, made with the system's openssl on first run.
public struct SelfSignedIdentity: @unchecked Sendable {
    public let identity: SecIdentity
    /// SHA-256 of the certificate, shown on the pairing screen.
    public let fingerprint: String

    public static func loadOrCreate(in folder: URL, hostName: String) throws -> SelfSignedIdentity {
        let p12 = folder.appendingPathComponent("surface-cert.p12")
        // The password only protects the file format; the folder is the user's own.
        let password = "sonicflow"
        if !FileManager.default.fileExists(atPath: p12.path) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let key = folder.appendingPathComponent("surface-key.pem"), cert = folder.appendingPathComponent("surface-cert.pem")
            defer { try? FileManager.default.removeItem(at: key); try? FileManager.default.removeItem(at: cert) }
            try run(["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "3650", "-subj", "/CN=\(hostName)",
                     "-addext", "subjectAltName=DNS:\(hostName),DNS:localhost,IP:127.0.0.1",
                     "-keyout", key.path, "-out", cert.path])
            try run(["pkcs12", "-export", "-inkey", key.path, "-in", cert.path, "-out", p12.path, "-passout", "pass:\(password)"])
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: p12.path)
        }
        let data = try Data(contentsOf: p12)
        var items: CFArray?
        let status = SecPKCS12Import(data as CFData, [kSecImportExportPassphrase as String: password] as CFDictionary, &items)
        guard status == errSecSuccess, let first = (items as? [[String: Any]])?.first,
              let ref = first[kSecImportItemIdentity as String] else {
            throw ServerError.badRequest("Couldn't read the surface certificate. Delete surface-cert.p12 to make a new one.")
        }
        let identity = ref as! SecIdentity
        var cert: SecCertificate?
        SecIdentityCopyCertificate(identity, &cert)
        let der = cert.map { SecCertificateCopyData($0) as Data } ?? Data()
        return SelfSignedIdentity(identity: identity, fingerprint: SHA256.hex(der).uppercased())
    }

    static func run(_ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw ServerError.badRequest("Making the certificate failed.") }
    }
}
#endif
