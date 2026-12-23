import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import Core
import Engine

/// Stands in for the feedback service at feedback.test.
private final class FakeService: URLProtocol {
    static let lock = NSLock()
    nonisolated(unsafe) static var requests: [String] = []
    /// Answers by "METHOD path", used up in order; the last one repeats. Nil drops the connection.
    nonisolated(unsafe) static var answers: [String: [(Int, String)?]] = [:]

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "feedback.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let key = "\(request.httpMethod ?? "") \(request.url?.path ?? "")"
        Self.lock.lock()
        Self.requests.append(key)
        let left = Self.answers[key] ?? [(404, "")]
        if left.count > 1 { Self.answers[key] = Array(left.dropFirst()) }
        Self.lock.unlock()
        guard let (code, body) = left[0] else { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)); return }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class FeedbackSenderTests: XCTestCase {
    let sender = FeedbackSender(service: URL(string: "https://feedback.test/functions/v1/report")!, waits: [0.01, 0.01])
    let begin = "POST /functions/v1/report", finish = "POST /functions/v1/report/finish", put = "PUT /storage/1"
    let ok: [String: [(Int, String)?]] = ["POST /functions/v1/report": [(200, #"{"uploads":[{"path":"/storage/1?token=a","mime":"image/png"}]}"#)],
                                          "PUT /storage/1": [(200, "{}")], "POST /functions/v1/report/finish": [(200, #"{"missing":[]}"#)]]
    var file: URL!

    override func setUpWithError() throws {
        URLProtocol.registerClass(FakeService.self)
        FakeService.requests = []; FakeService.answers = ok
        file = FileManager.default.temporaryDirectory.appendingPathComponent("shot-\(UUID().uuidString).png")
        try Data("hello".utf8).write(to: file)
    }
    override func tearDown() { URLProtocol.unregisterClass(FakeService.self); try? FileManager.default.removeItem(at: file) }

    func send() async throws {
        let report = FeedbackReport(Feedback(message: "Hi"), facts: .init(), files: [.init(name: "shot.png", kind: .picture, bytes: 5)])
        try await sender.send(report, files: [file])
    }
    func problem() async -> FeedbackSender.Problem? {
        do { try await send(); return nil } catch { return error as? FeedbackSender.Problem }
    }

    func testSendsTheReportThenItsFilesThenChecks() async throws {
        try await send()
        XCTAssertEqual(FakeService.requests, [begin, put, finish])
    }

    func testTriesAgainAfterADroppedConnection() async throws {
        FakeService.answers[put] = [nil, (503, ""), (200, "{}")]
        try await send()
        XCTAssertEqual(FakeService.requests, [begin, put, put, put, finish])
    }

    func testSaysWhyItCouldNotSend() async {
        FakeService.answers[begin] = [nil]
        var got = await problem()
        XCTAssertEqual(got, .offline)
        FakeService.requests = []; FakeService.answers[begin] = [(429, "")]
        got = await problem()
        XCTAssertEqual(got, .busy)
        XCTAssertEqual(FakeService.requests, [begin], "asking again straight away won't help")
        FakeService.answers[begin] = [(507, "")]
        got = await problem()
        XCTAssertEqual(got, .full)
        FakeService.answers = ok; FakeService.answers[finish] = [(200, #"{"missing":[1]}"#)]
        got = await problem()
        XCTAssertEqual(got, .offline)
    }

    func testFilesOnlyGoToTheServicesOwnStorage() async {
        FakeService.answers[begin] = [(200, #"{"uploads":[{"path":"//evil.test/storage/1","mime":"image/png"}]}"#)]
        let got = await problem()
        XCTAssertEqual(got, .refused(200))
        XCTAssertEqual(FakeService.requests, [begin])
    }

    func testLimits() {
        func files(_ n: Int, _ mb: Int) -> [FeedbackReport.File] { (0..<n).map { .init(name: "f\($0)", kind: .file, bytes: mb * 1_048_576) } }
        XCTAssertNil(FeedbackSender.tooMuch(files(12, 5)))
        XCTAssertEqual(FeedbackSender.tooMuch(files(1, 80)), "f0 is 80 MB, and 25 MB is the most for one file. Take it off to send the rest.")
        XCTAssertTrue(FeedbackSender.tooMuch(files(13, 1))!.contains("13 files"))
        XCTAssertTrue(FeedbackSender.tooMuch(files(3, 24))!.contains("72 MB"))
    }
}
