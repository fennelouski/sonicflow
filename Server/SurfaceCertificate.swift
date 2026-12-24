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

    public static func requestArguments(configuration: String, key: String, certificate: String) -> [String] {
        ["req", "-x509", "-newkey", "rsa:2048", "-sha256", "-nodes", "-days", "\(days)", "-config", configuration,
         "-keyout", key, "-out", certificate]
    }

    public static func needsReplacing(from: Date, until: Date, namesWebServer: Bool, now: Date = Date()) -> Bool {
        !namesWebServer || until.timeIntervalSince(from) > 825 * 86_400 || until.timeIntervalSince(now) < renewBefore
    }
}
