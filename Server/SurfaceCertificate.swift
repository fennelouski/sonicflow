import Foundation

/// The rules for the phone page's own certificate, apart from the Mac code that makes and loads it.
public enum SurfaceCertificate {
    /// iOS accepts at most 825 days: https://support.apple.com/103769
    static let days = 820
    static let renewBefore: TimeInterval = 30 * 86_400

    public static func requestArguments(hostName: String, key: String, certificate: String) -> [String] {
        ["req", "-x509", "-newkey", "rsa:2048", "-sha256", "-nodes", "-days", "\(days)", "-subj", "/CN=\(hostName)",
         "-addext", "subjectAltName=DNS:\(hostName),DNS:localhost,IP:127.0.0.1",
         "-addext", "extendedKeyUsage=serverAuth",
         "-keyout", key, "-out", certificate]
    }

    public static func needsReplacing(from: Date, until: Date, namesWebServer: Bool, now: Date = Date()) -> Bool {
        !namesWebServer || until.timeIntervalSince(from) > 825 * 86_400 || until.timeIntervalSince(now) < renewBefore
    }
}
