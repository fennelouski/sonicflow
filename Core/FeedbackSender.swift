import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Engine

/// Sends a report to the feedback service: first the report itself, then each file straight to private storage, then
/// a check that they all arrived. Called only when the person presses Send.
public struct FeedbackSender: Sendable {
    /// Where reports go. The service is in `Feedback/`; a fork that wants its own reports changes this.
    public static let service = URL(string: "https://jfwxtcofrkbwqlopycaa.supabase.co/functions/v1/report")!

    /// The service's limits, checked here first so nobody waits for an upload that will be refused. They're a little over
    /// the round numbers people are told, as the Mac counts a megabyte as 1,000,000 bytes.
    public static let maxFile = 25 * 1_048_576, maxTotal = 60 * 1_048_576, maxFiles = 12

    public enum Problem: Error, Equatable {
        case offline, busy, full, refused(Int)
        public var text: String {
            switch self {
            case .offline: return "\(AppInfo.displayName) couldn't reach the internet, or lost it on the way."
            case .busy: return "A lot of reports have come in. Try again in an hour."
            case .full: return "The feedback box is full for now."
            case .refused(let code): return "The feedback service didn't take it (\(code))."
            }
        }
    }

    let service: URL
    /// Waits between tries at a file, in seconds.
    let waits: [Double]
    public init(service: URL = Self.service, waits: [Double] = [1, 4]) { self.service = service; self.waits = waits }

    /// Why these files can't go, or nil.
    public static func tooMuch(_ files: [FeedbackReport.File]) -> String? {
        // Counted like the window and Finder do.
        func size(_ n: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file) }
        if let big = files.filter({ $0.bytes > maxFile }).max(by: { $0.bytes < $1.bytes }) {
            return "\(big.name) is \(size(big.bytes)), and \(maxFile / 1_048_576) MB is the most for one file. Take it off to send the rest."
        }
        if files.count > maxFiles { return "That's \(files.count) files, and \(maxFiles) is the most. Take some off, or put them in a folder and add that." }
        let total = files.reduce(0) { $0 + $1.bytes }
        return total > maxTotal ? "That's \(size(total)) of files, and \(maxTotal / 1_048_576) MB is the most. Take something off to send the rest." : nil
    }

    /// `files` are in the same order as `report.files`. `progress` goes from 0 to 1.
    public func send(_ report: FeedbackReport, files: [URL], progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        struct Upload: Decodable { var path: String, mime: String }
        struct Begun: Decodable { var uploads: [Upload] }
        struct Finished: Decodable { var missing: [Int] }
        struct Rest: Encodable { var id: UUID, secret: String }

        let begun = try JSONDecoder().decode(Begun.self, from: await post(service, report.json()))
        guard begun.uploads.count == files.count else { throw Problem.refused(200) }
        progress(0.05)
        let sizes = report.files.map { Double($0.bytes) }, all = max(1, sizes.reduce(0, +))
        var done = 0.0
        for (file, (upload, size)) in zip(files, zip(begun.uploads, sizes)) {
            guard upload.path.hasPrefix("/storage/"), let to = URL(string: upload.path, relativeTo: service) else { throw Problem.refused(200) }
            var request = URLRequest(url: to)
            request.httpMethod = "PUT"
            request.setValue(upload.mime, forHTTPHeaderField: "Content-Type")
            let before = done
            _ = try await transfer(request, from: .file(file)) { sent in progress(0.05 + 0.9 * (before + min(sent, size)) / all) }
            done += size
        }
        let rest = try JSONEncoder().encode(Rest(id: report.id, secret: report.secret))
        guard try JSONDecoder().decode(Finished.self, from: await post(service.appendingPathComponent("finish"), rest)).missing.isEmpty else { throw Problem.offline }
        progress(1)
    }

    private func post(_ url: URL, _ body: Data) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return try await transfer(request, from: .data(body))
    }

    private enum Body { case data(Data), file(URL) }

    /// One request, tried again if the connection drops or the service stumbles. Every step can safely be repeated.
    private func transfer(_ request: URLRequest, from body: Body, sent: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> Data {
        for wait in waits {
            do { return try await once(request, from: body, sent: sent) } catch Problem.offline {} catch Problem.refused(let code) where code >= 500 {}
            try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        }
        return try await once(request, from: body, sent: sent)
    }

    private func once(_ request: URLRequest, from body: Body, sent: @escaping @Sendable (Double) -> Void) async throws -> Data {
        let running = Running()
        // The task counts what it has sent, so there's no need for a delegate.
        let watch = Task { while !Task.isCancelled { sent(running.sent); try? await Task.sleep(nanoseconds: 100_000_000) } }
        defer { watch.cancel() }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data, Error>) in
                let done: @Sendable (Data?, URLResponse?, Error?) -> Void = { data, response, error in
                    guard let code = (response as? HTTPURLResponse)?.statusCode else {
                        return c.resume(throwing: (error as? URLError)?.code == .cancelled ? CancellationError() : Problem.offline)
                    }
                    switch code {
                    case 200..<300: c.resume(returning: data ?? Data())
                    case 429: c.resume(throwing: Problem.busy)
                    case 507: c.resume(throwing: Problem.full)
                    default: c.resume(throwing: Problem.refused(code))
                    }
                }
                switch body {
                case .data(let data): running.start(URLSession.shared.uploadTask(with: request, from: data, completionHandler: done))
                case .file(let file): running.start(URLSession.shared.uploadTask(with: request, fromFile: file, completionHandler: done))
                }
            }
        } onCancel: { running.cancel() }
    }

    /// The request in flight, reachable from the progress watcher and from cancelling.
    private final class Running: @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionTask?
        private var cancelled = false
        func start(_ t: URLSessionTask) { lock.lock(); task = t; let stop = cancelled; lock.unlock(); t.resume(); if stop { t.cancel() } }
        func cancel() { lock.lock(); cancelled = true; let t = task; lock.unlock(); t?.cancel() }
        var sent: Double { lock.lock(); defer { lock.unlock() }; return Double(task?.countOfBytesSent ?? 0) }
    }
}
