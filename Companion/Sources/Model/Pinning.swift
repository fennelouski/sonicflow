import Foundation
import CryptoKit
import Remote

/// Accepts one certificate: the paired Mac's. The Mac makes its own, so the usual check against known authorities
/// can't work, and matching the fingerprint from the QR code is stricter anyway.
final class PinnedDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    private let expected: CertificateFingerprint?
    private let lock = NSLock()
    private var _seen: CertificateFingerprint?

    /// With no `expected`, nothing is accepted: the certificate is only noted, for the person to compare.
    init(expected: CertificateFingerprint?) { self.expected = expected }

    /// The certificate the Mac last showed.
    var seen: CertificateFingerprint? { lock.lock(); defer { lock.unlock() }; return _seen }
    var mismatched: Bool { seen.map { $0 != expected } ?? false }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust,
              let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else {
            completionHandler(.cancelAuthenticationChallenge, nil); return
        }
        let print = CertificateFingerprint(digest: SHA256.hash(data: SecCertificateCopyData(leaf) as Data))
        lock.lock(); _seen = print; lock.unlock()
        if print == expected { completionHandler(.useCredential, URLCredential(trust: trust)) }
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
        return seen
    }

    /// Trades a pairing code for this device's token.
    static func pair(_ address: MacAddress, code: String, certificate: CertificateFingerprint, deviceName: String) async throws -> String {
        struct Body: Encodable { var code: String; var name: String }
        struct Reply: Decodable { var token: String? ; var error: String? ; var message: String? }
        let delegate = PinnedDelegate(expected: certificate)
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
        return token
    }
}
