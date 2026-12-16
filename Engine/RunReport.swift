import Foundation

/// A run written out to paste into a bug report or a forum post: what ran, each step, how it failed and on what.
/// The command's own steps are only included when asked, since they can hold paths or names.
public enum RunReport {
    public static func markdown(_ run: RunRecord, appVersion: String?, macOS: String?, command: Command? = nil, includeCommand: Bool = false) -> String {
        var lines: [String] = []
        lines.append("## \(run.commandName): \(label(run.status))\(run.dryRun ? " (dry run)" : "")")
        lines.append("")
        var facts: [String] = ["\(AppInfo.displayName) \(AppInfo.version)"]
        if let macOS { facts.append("macOS \(macOS)") }
        if let app = run.app { facts.append(AppNames.display(app) + (appVersion.map { " " + $0 } ?? "")) }
        lines.append(facts.joined(separator: " · "))
        if let t = run.trigger { lines.append("Started from: \(t)") }
        if let end = run.finishedAt { lines.append("Took: \(String(format: "%.1f", end.timeIntervalSince(run.startedAt))) s") }
        if let f = run.failure {
            lines.append("")
            lines.append("**\(run.headline)**")
            lines.append("")
            lines.append(f.message)
            if !f.suggestion.isEmpty { lines.append(""); lines.append("Suggested: \(f.suggestion)") }
            if let near = f.nearby, !near.isEmpty { lines.append(""); lines.append("In the window instead: " + StepRepair.sentence(near)) }
        }
        if !run.steps.isEmpty {
            // Scripts say which of their lines ran each step.
            let withLines = run.steps.contains { $0.line != nil }
            lines.append("")
            lines.append(withLines ? "| Step | Line | What | Result | Time |" : "| Step | What | Result | Time |")
            lines.append(withLines ? "| --- | --- | --- | --- | --- |" : "| --- | --- | --- | --- |")
            for s in run.steps {
                var result = s.status.rawValue
                if s.attempts > 1 { result += " after \(s.attempts) tries" }
                if let m = s.message, !m.isEmpty { result += ": " + m }
                if let found = s.matchedTarget { result += " (found \(found))" }
                let line = withLines ? " \(s.line.map(String.init) ?? "") |" : ""
                lines.append("| \(s.index) |\(line) \(cell(s.summary)) | \(cell(result)) | \(s.durationMs) ms |")
            }
        }
        if !run.messages.isEmpty {
            lines.append("")
            lines.append("Notes:")
            lines += run.messages.enumerated().map { i, m in "- " + m + (run.messageLine(i).map { " (line \($0))" } ?? "") }
        }
        if includeCommand, let command, case .script(let source) = command.kind {
            lines.append("")
            lines.append("```js")
            lines.append(source.trimmingCharacters(in: .newlines))
            lines.append("```")
        } else if includeCommand, let command, let json = try? JSONValue.encodeString(command.toJSON(), pretty: true) {
            lines.append("")
            lines.append("```json")
            lines.append(json)
            lines.append("```")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The script editor's "Copy for help": the script itself, and its last run with each step's line when there
    /// is one, for a GitHub issue or a forum post. Nothing is sent anywhere; it goes on the clipboard.
    public static func scriptHelp(_ command: Command, run: RunRecord?, appVersion: String?, macOS: String?) -> String {
        if let run { return markdown(run, appVersion: appVersion, macOS: macOS, command: command, includeCommand: true) }
        var lines = ["## \(command.name): not run yet", ""]
        var facts = ["\(AppInfo.displayName) \(AppInfo.version)"]
        if let macOS { facts.append("macOS \(macOS)") }
        if let app = command.app { facts.append(AppNames.display(app) + (appVersion.map { " " + $0 } ?? "")) }
        lines.append(facts.joined(separator: " · "))
        if case .script(let source) = command.kind {
            lines += ["", "```js", source.trimmingCharacters(in: .newlines), "```"]
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func label(_ s: RunRecord.Status) -> String {
        switch s {
        case .passed: return "passed"
        case .passedWithErrors: return "passed with errors"
        case .failed: return "failed"
        case .stopped: return "stopped"
        case .cancelled: return "cancelled"
        case .queued, .running: return "running"
        }
    }

    /// Keeps a table cell on one line.
    static func cell(_ s: String) -> String {
        s.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
    }
}
