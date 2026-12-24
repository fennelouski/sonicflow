import Foundation

/// The rules for the phone page's own certificate, apart from the Mac code that makes and loads it.
public enum SurfaceCertificate {
    /// iOS accepts at most 825 days: https://support.apple.com/103769
    static let days = 820
    static let renewBefore: TimeInterval = 30 * 86_400

    /// A configuration of our own, so the result doesn't depend on the system's openssl.cnf. Since iOS 18.4 a certificate
    /// with key usages that lack digitalSignature can't be passed at all: https://developer.apple.com/forums/thread/780430
    public static func configuration(hostName: String) -> String {
        """
        [req]
        prompt = no
        distinguished_name = name
        x509_extensions = page
        [name]
        CN = \(hostName)
        [page]
        basicConstraints = critical,CA:FALSE
        keyUsage = critical,digitalSignature,keyEncipherment
        extendedKeyUsage = serverAuth
        subjectAltName = DNS:\(hostName),DNS:localhost,IP:127.0.0.1

        """
    }

    /// With `keepingKey`, the certificate is made for the key already in the file.
    public static func requestArguments(configuration: String, key: String, certificate: String, keepingKey: Bool = false) -> [String] {
        ["req", "-x509", "-sha256", "-days", "\(days)", "-config", configuration, "-out", certificate]
            + (keepingKey ? ["-new", "-key", key] : ["-newkey", "rsa:2048", "-nodes", "-keyout", key])
    }

    public enum Renewal: Equatable {
        case notNeeded
        /// It only runs out: the key stays, so the companion app, which remembers the key, needn't pair again.
        case sameKey
        /// Phones find fault with it.
        case newKey
    }

    public static func renewal(from: Date, until: Date, namesWebServer: Bool, now: Date = Date()) -> Renewal {
        if !namesWebServer || until.timeIntervalSince(from) > 825 * 86_400 { return .newKey }
        return until.timeIntervalSince(now) < renewBefore ? .sameKey : .notNeeded
    }
}
