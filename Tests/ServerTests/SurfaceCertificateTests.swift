import XCTest
@testable import Server

final class SurfaceCertificateTests: XCTestCase {
    func testReplacedWhenPhonesFindFaultOrItRunsOut() {
        let now = Date(timeIntervalSince1970: 1_798_000_000), day = 86_400.0
        func replace(_ age: Double, _ days: Double, web: Bool = true) -> SurfaceCertificate.Renewal {
            let from = now.addingTimeInterval(-age * day)
            return SurfaceCertificate.renewal(from: from, until: from.addingTimeInterval(days * day), namesWebServer: web, now: now)
        }
        XCTAssertEqual(replace(0, 820), .notNeeded)
        XCTAssertEqual(replace(780, 820), .notNeeded)
        XCTAssertEqual(replace(795, 820), .sameKey, "within 30 days of running out")
        XCTAssertEqual(replace(0, 3650), .newKey, "the ten years of earlier versions")
        XCTAssertEqual(replace(0, 820, web: false), .newKey)
    }

    func testOpensslMakesWhatPhonesAskFor() throws {
        let openssl = "/usr/bin/openssl"
        guard FileManager.default.isExecutableFile(atPath: openssl) else { throw XCTSkip("no openssl here") }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let cert = dir.appendingPathComponent("c.pem").path
        func run(_ args: [String]) throws -> String {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: openssl)
            p.arguments = args
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            try p.run()
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            XCTAssertEqual(p.terminationStatus, 0, args.joined(separator: " "))
            return String(decoding: data, as: UTF8.self)
        }
        let config = dir.appendingPathComponent("c.cnf")
        try SurfaceCertificate.configuration(hostName: "studio.local").write(to: config, atomically: true, encoding: .utf8)
        _ = try run(SurfaceCertificate.requestArguments(configuration: config.path, key: dir.appendingPathComponent("k.pem").path, certificate: cert))
        let text = try run(["x509", "-in", cert, "-noout", "-text"])
        XCTAssertTrue(text.contains("TLS Web Server Authentication"), text)
        XCTAssertTrue(text.contains("DNS:studio.local"), text)
        XCTAssertTrue(text.contains("Digital Signature, Key Encipherment"), text)
        XCTAssertTrue(text.contains("CA:FALSE"), text)

        // Renewed the way the Mac does it: the key goes into the .p12 and comes back out.
        let key = dir.appendingPathComponent("k.pem").path, p12 = dir.appendingPathComponent("c.p12").path
        let kept = dir.appendingPathComponent("k2.pem").path, renewed = dir.appendingPathComponent("c2.pem").path
        _ = try run(["pkcs12", "-export", "-inkey", key, "-in", cert, "-out", p12, "-passout", "pass:x"])
        _ = try run(["pkcs12", "-in", p12, "-nocerts", "-nodes", "-passin", "pass:x", "-out", kept])
        _ = try run(SurfaceCertificate.requestArguments(configuration: config.path, key: kept, certificate: renewed, keepingKey: true))
        let publicKey = try run(["x509", "-in", cert, "-noout", "-pubkey"])
        XCTAssertTrue(publicKey.contains("PUBLIC KEY"))
        XCTAssertEqual(try run(["x509", "-in", renewed, "-noout", "-pubkey"]), publicKey)
        XCTAssertNotEqual(try run(["x509", "-in", renewed, "-noout", "-fingerprint"]), try run(["x509", "-in", cert, "-noout", "-fingerprint"]))
    }
}
