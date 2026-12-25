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
            try make(p12, hostName: hostName, password: password)
            return try load(p12, password: password)
        }
        let current = try load(p12, password: password)
        let renewal = current.renewal
        guard renewal != .notNeeded else { return current }
        // A certificate that can't be replaced still works as well as it did.
        guard (try? make(p12, hostName: hostName, password: password, keepingKey: renewal == .sameKey)) != nil else { return current }
        return try load(p12, password: password)
    }

    private static func make(_ p12: URL, hostName: String, password: String, keepingKey: Bool = false) throws {
        let folder = p12.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let key = folder.appendingPathComponent("surface-key.pem"), cert = folder.appendingPathComponent("surface-cert.pem")
        let config = folder.appendingPathComponent("surface-cert.cnf")
        let fresh = folder.appendingPathComponent("surface-cert-new.p12")
        defer { for f in [key, cert, config, fresh] { try? FileManager.default.removeItem(at: f) } }
        try SurfaceCertificate.configuration(hostName: hostName).write(to: config, atomically: true, encoding: .utf8)
        // Made first, so that nobody else can read the key while it's here.
        FileManager.default.createFile(atPath: key.path, contents: nil, attributes: [.posixPermissions: 0o600])
        if keepingKey { try run(["pkcs12", "-in", p12.path, "-nocerts", "-nodes", "-passin", "pass:\(password)", "-out", key.path]) }
        try run(SurfaceCertificate.requestArguments(configuration: config.path, key: key.path, certificate: cert.path, keepingKey: keepingKey))
        try run(["pkcs12", "-export", "-inkey", key.path, "-in", cert.path, "-out", fresh.path, "-passout", "pass:\(password)"])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fresh.path)
        // The old one goes only once the new one is whole.
        if FileManager.default.fileExists(atPath: p12.path) { _ = try FileManager.default.replaceItemAt(p12, withItemAt: fresh) }
        else { try FileManager.default.moveItem(at: fresh, to: p12) }
    }

    private static func load(_ p12: URL, password: String) throws -> SelfSignedIdentity {
        let data = try Data(contentsOf: p12)
        var items: CFArray?
        var options: [String: Any] = [kSecImportExportPassphrase as String: password]
        // Without this macOS also puts the certificate and its key in the person's login keychain.
        if #available(macOS 15, *) { options[kSecImportToMemoryOnly as String] = true }
        let status = SecPKCS12Import(data as CFData, options as CFDictionary, &items)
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

    /// Whether phones find fault with this certificate, or soon will.
    var renewal: SurfaceCertificate.Renewal {
        var cert: SecCertificate?
        SecIdentityCopyCertificate(identity, &cert)
        let oids = [kSecOIDX509V1ValidityNotBefore, kSecOIDX509V1ValidityNotAfter, kSecOIDExtendedKeyUsage]
        guard let cert, let values = SecCertificateCopyValues(cert, oids as CFArray, nil) as? [String: [String: Any]] else { return .notNeeded }
        func date(_ oid: CFString) -> Date? {
            (values[oid as String]?[kSecPropertyKeyValue as String] as? NSNumber).map { Date(timeIntervalSinceReferenceDate: $0.doubleValue) }
        }
        guard let from = date(kSecOIDX509V1ValidityNotBefore), let until = date(kSecOIDX509V1ValidityNotAfter) else { return .notNeeded }
        return SurfaceCertificate.renewal(from: from, until: until, namesWebServer: values[kSecOIDExtendedKeyUsage as String] != nil)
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
