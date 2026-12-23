import Foundation

/// A report macOS wrote when the app crashed or stopped responding, from ~/Library/Logs/DiagnosticReports.
/// macOS makes these for every app; SonicFlow only reads its own, and only to offer it with feedback.
public struct CrashReport: Hashable, Sendable {
    public var url: URL
    public var date: Date

    public static let extensions: Set<String> = ["ips", "crash", "hang", "spin"]

    public static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true)
    }

    /// The newest report for the app, no older than `since`.
    public static func latest(in folder: URL = folder, app: String = AppInfo.displayName, since: Date) -> CrashReport? {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.compactMap { f -> CrashReport? in
            // "SonicFlow-2026-12-23-101500.ips": the app's name, then a date, so SonicFlowHelper's don't match.
            let name = f.lastPathComponent
            guard extensions.contains(f.pathExtension.lowercased()), name.hasPrefix(app + "-") || name.hasPrefix(app + "_"),
                  let date = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, date >= since else { return nil }
            return CrashReport(url: f, date: date)
        }.max { $0.date < $1.date }
    }

    /// The part a person reads first: why it crashed and the stack trace of the thread that did it. Nil when the
    /// file isn't in the JSON form macOS 12 and later write.
    public static func summary(ofIPS text: String, maxFrames: Int = 60) -> String? {
        // The first line is a short JSON header; the report is a second JSON object after it.
        guard let newline = text.firstIndex(of: "\n"),
              let body = (try? JSONSerialization.jsonObject(with: Data(text[text.index(after: newline)...].utf8))) as? [String: Any] else { return nil }
        var out: [String] = []
        if let when = body["captureTime"] as? String { out.append("Crashed: \(when)") }
        if let e = body["exception"] as? [String: Any] {
            out.append("Exception: " + [e["type"], e["signal"], e["subtype"]].compactMap { $0 as? String }.joined(separator: ", "))
        }
        if let t = body["termination"] as? [String: Any], let why = t["indicator"] as? String { out.append("Ended by: \(why)") }
        // Messages such as "Fatal error: Index out of range", by the library that printed them.
        if let asi = body["asi"] as? [String: Any] {
            for key in asi.keys.sorted() { for m in asi[key] as? [String] ?? [] { out.append("Message: \(m)") } }
        }
        let images = (body["usedImages"] as? [[String: Any]] ?? []).map { $0["name"] as? String ?? "?" }
        func trace(_ title: String, _ frames: [[String: Any]]) {
            out += ["", title]
            for (i, f) in frames.prefix(maxFrames).enumerated() {
                let image = (f["imageIndex"] as? Int).flatMap { images.indices.contains($0) ? images[$0] : nil } ?? "?"
                var place = (f["symbol"] as? String).map { s in "\(s) + \(f["symbolLocation"] as? Int ?? 0)" } ?? "offset \(f["imageOffset"] as? Int ?? 0)"
                if let file = f["sourceFile"] as? String { place += " (\(file):\(f["sourceLine"] as? Int ?? 0))" }
                out.append("\(i)  \(image)  \(place)")
            }
            if frames.count > maxFrames { out.append("… \(frames.count - maxFrames) more") }
        }
        if let last = body["lastExceptionBacktrace"] as? [[String: Any]] { trace("Where the exception was raised", last) }
        let threads = body["threads"] as? [[String: Any]] ?? []
        let crashed = (body["faultingThread"] as? Int) ?? threads.firstIndex { $0["triggered"] as? Bool == true }
        if let i = crashed, threads.indices.contains(i), let frames = threads[i]["frames"] as? [[String: Any]] {
            let name = (threads[i]["name"] ?? threads[i]["queue"]) as? String
            trace("Stack trace of thread \(i)" + (name.map { " (\($0))" } ?? "") + ", which crashed", frames)
        }
        return out.isEmpty ? nil : out.joined(separator: "\n")
    }
}
