import Foundation
import CryptoKit
import Remote

/// Accepts one Mac. It makes its own certificate, so the usual check against known authorities can't work, and matching
/// a fingerprint is stricter anyway. Pairing matches the certificate itself, which the QR code vouches for; after that
/// the key in it is matched, so a certificate renewed with the same key is still the same Mac.
final class PinnedDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    enum Expected { case certificate(CertificateFingerprint), key(CertificateFingerprint) }
    struct Seen { var certificate: CertificateFingerprint; var key: CertificateFingerprint }

    private let expected: Expected?
    private let lock = NSLock()
    private var _seen: Seen?
    private var _mismatched = false

    /// With no `expected`, nothing is accepted: the certificate is only noted, for the person to compare.
    init(expected: Expected?) { self.expected = expected }

    /// The certificate the Mac last showed, and its key.
    var seen: Seen? { lock.lock(); defer { lock.unlock() }; return _seen }
    var mismatched: Bool { lock.lock(); defer { lock.unlock() }; return _mismatched }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust,
              let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first,
              let key = SecCertificateCopyKey(leaf), let keyData = SecKeyCopyExternalRepresentation(key, nil) as Data? else {
            completionHandler(.cancelAuthenticationChallenge, nil); return
        }
        let now = Seen(certificate: CertificateFingerprint(digest: SHA256.hash(data: SecCertificateCopyData(leaf) as Data)),
                       key: CertificateFingerprint(digest: SHA256.hash(data: keyData)))
        let matches = switch expected {
        case .certificate(let c): now.certificate == c
        case .key(let k): now.key == k
        case nil: false
        }
        lock.lock(); _seen = now; _mismatched = !matches; lock.unlock()
        if matches { completionHandler(.useCredential, URLCredential(trust: trust)) }
        else { completionHandler(.cancelAuthenticationChallenge, nil) }
    }

    /// Never follow a redirect: the Mac doesn't send any.
    static func session(_ delegate: PinnedDelegate) -> URLSession {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 8
        c.waitsForConnectivity = false
        c.allowsCellularAccess = false
        return URLSession(configuration: c, delegate: delegate, delegateQueue: nil)
    }
}

enum PairingError: LocalizedError {
    case unreachable(String), refused(String), wrongMac
    var errorDescription: String? {
        switch self {
        case .unreachable(let host): "Couldn't reach \(host). Check that the Mac is awake, on the same Wi-Fi, and that Local Network is on for SonicFlow in Settings."
        case .refused(let why): why
        case .wrongMac: "That Mac's certificate doesn't match the code. Choose Pair on the Mac again and scan the new code."
        }
    }
}

enum PairingClient {
    /// The certificate a Mac shows, without sending it anything.
    static func certificate(of address: MacAddress) async throws -> CertificateFingerprint {
        let delegate = PinnedDelegate(expected: nil)
        let session = PinnedDelegate.session(delegate)
        defer { session.invalidateAndCancel() }
        guard let url = address.url(scheme: "https", path: "/") else { throw PairingError.unreachable(address.display) }
        _ = try? await session.data(from: url)
        guard let seen = delegate.seen else { throw PairingError.unreachable(address.display) }
        return seen.certificate
    }

    /// Trades a pairing code for this device's token, and says which key the Mac holds.
    static func pair(_ address: MacAddress, code: String, certificate: CertificateFingerprint, deviceName: String) async throws -> (token: String, key: CertificateFingerprint) {
        struct Body: Encodable { var code: String; var name: String }
        struct Reply: Decodable { var token: String? ; var error: String? ; var message: String? }
        let delegate = PinnedDelegate(expected: .certificate(certificate))
        let session = PinnedDelegate.session(delegate)
        defer { session.finishTasksAndInvalidate() }
        guard let url = address.url(scheme: "https", path: "/api/pair") else { throw PairingError.unreachable(address.display) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Body(code: code, name: deviceName))
        let data: Data
        do { data = try await session.data(for: request).0 } catch {
            throw delegate.mismatched ? PairingError.wrongMac : PairingError.unreachable(address.display)
        }
        let reply = try? JSONDecoder().decode(Reply.self, from: data)
        guard let token = reply?.token else { throw PairingError.refused(reply?.error ?? reply?.message ?? "The Mac didn't accept the code.") }
        guard let key = delegate.seen?.key else { throw PairingError.unreachable(address.display) }
        return (token, key)
    }
}
