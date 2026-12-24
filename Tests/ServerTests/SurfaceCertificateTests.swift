import XCTest
@testable import Server

final class SurfaceCertificateTests: XCTestCase {
    func testReplacedWhenPhonesFindFaultOrItRunsOut() {
        let now = Date(timeIntervalSince1970: 1_798_000_000), day = 86_400.0
        func replace(_ age: Double, _ days: Double, web: Bool = true) -> Bool {
            let from = now.addingTimeInterval(-age * day)
            return SurfaceCertificate.needsReplacing(from: from, until: from.addingTimeInterval(days * day), namesWebServer: web, now: now)
        }
        XCTAssertFalse(replace(0, 820))
        XCTAssertFalse(replace(780, 820))
        XCTAssertTrue(replace(795, 820), "within 30 days of running out")
        XCTAssertTrue(replace(0, 3650), "the ten years of earlier versions")
        XCTAssertTrue(replace(0, 820, web: false))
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
    }
}
