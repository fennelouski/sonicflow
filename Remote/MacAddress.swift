import Foundation

/// Where a Mac listens for phones and tablets.
public struct MacAddress: Codable, Hashable, Sendable {
    public static let defaultPort = 8443
    public var host: String
    public var port: Int

    public init(host: String, port: Int = MacAddress.defaultPort) { self.host = host; self.port = port }

    /// What someone types: "studio.local", "192.168.1.20:8443" or the whole https address shown on the Mac.
    /// Nil for anything else, plain http included: the app only connects over TLS.
    public init?(typed: String) {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        let full = text.contains("://") ? text : "https://" + text
        guard let c = URLComponents(string: full), c.scheme?.lowercased() == "https", let host = c.host, !host.isEmpty,
              c.user == nil, c.password == nil else { return nil }
        if let p = c.port, !(1...65_535).contains(p) { return nil }
        self.init(host: host, port: c.port ?? Self.defaultPort)
    }

    /// "https" or "wss" and a path, such as "/ws".
    public func url(scheme: String, path: String) -> URL? {
        var c = URLComponents()
        c.scheme = scheme; c.host = host; c.port = port; c.path = path
        return c.url
    }

    public var display: String { port == Self.defaultPort ? host : "\(host):\(port)" }
}

/// SHA-256 of a Mac's certificate, or of the key in it, as 64 uppercase hex digits.
public struct CertificateFingerprint: Codable, Hashable, Sendable {
    public let hex: String

    public init?(_ text: String) {
        let hex = text.filter { $0 != ":" && $0 != " " }.uppercased()
        guard hex.count == 64, hex.allSatisfy({ "0123456789ABCDEF".contains($0) }) else { return nil }
        self.hex = hex
    }

    public init(digest: some Sequence<UInt8>) { hex = digest.map { String(format: "%02X", $0) }.joined() }

    /// The part the Mac shows beside the pairing code, to compare by eye.
    public var short: String { String(hex.prefix(23)) }
}

/// The QR code on the Mac: https://studio.local:8443/#pair=123456&cert=AB12…
public struct PairingLink: Hashable, Sendable {
    public var address: MacAddress
    public var code: String
    /// Nil in a code made by a SonicFlow too old to include it.
    public var certificate: CertificateFingerprint?
    /// A designed surface to open once paired.
    public var surfaceID: String?

    public init?(_ text: String) {
        guard let c = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), c.scheme != nil,
              let address = MacAddress(typed: text), let fragment = c.percentEncodedFragment else { return nil }
        var parts: [String: String] = [:]
        for part in fragment.split(separator: "&") {
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { parts[kv[0]] = kv[1].removingPercentEncoding ?? kv[1] }
        }
        guard let code = parts["pair"].flatMap(Self.code) else { return nil }
        self.address = address
        self.code = code
        certificate = parts["cert"].flatMap { CertificateFingerprint($0) }
        // A certificate that can't be read is a damaged code, not an old one: don't fall back to asking.
        if parts["cert"] != nil && certificate == nil { return nil }
        surfaceID = parts["surface"]
    }

    /// Six digits, with any spaces or dashes taken out. Nil if that's not what's left.
    public static func code(_ typed: String) -> String? {
        let digits = typed.filter { !$0.isWhitespace && $0 != "-" }
        return digits.count == 6 && digits.allSatisfy({ ("0"..."9").contains($0) }) ? digits : nil
    }
}

/// A Mac this device has paired with. Its token is kept apart, in the keychain.
public struct PairedMac: Codable, Hashable, Sendable, Identifiable {
    /// The key inside its certificate says which Mac it is. Names and addresses change, and so does the certificate,
    /// which the Mac renews.
    public var id: String { key.hex }
    public var name: String
    public var address: MacAddress
    /// The certificate it showed last, to know it by in the list of Macs on the network.
    public var certificate: CertificateFingerprint
    /// SHA-256 of the certificate's public key. Connections go only to a Mac that holds this key.
    public var key: CertificateFingerprint
    public init(name: String, address: MacAddress, certificate: CertificateFingerprint, key: CertificateFingerprint) {
        self.name = name; self.address = address; self.certificate = certificate; self.key = key
    }
}

/// A Mac seen on the network. What it says about itself isn't proof, so pairing still checks the certificate.
public struct DiscoveredMac: Hashable, Sendable, Identifiable {
    public var id: String { certificate?.hex ?? address.display }
    public var name: String
    public var address: MacAddress
    public var certificate: CertificateFingerprint?

    public init?(name: String, record: [String: String]) {
        guard let host = record["host"], let port = record["port"].flatMap(Int.init), let address = MacAddress(typed: "\(host):\(port)") else { return nil }
        self.name = name; self.address = address
        certificate = record["cert"].flatMap { CertificateFingerprint($0) }
    }
}
