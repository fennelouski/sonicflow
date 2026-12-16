import Foundation

/// What the script editor colours, and what its gutter shows per line. Kept apart from AppKit so it can be tested anywhere.
public enum ScriptHighlight {
    public enum Kind: String, Sendable, Equatable {
        case keyword, string, number, comment
        /// A name from the script API, such as `ui` or `proTools`, where it starts a chain.
        case api
    }

    /// A run of text to colour, in UTF-16 offsets so it maps straight onto an NSRange.
    public struct Token: Equatable, Sendable {
        public var kind: Kind
        public var location: Int
        public var length: Int
        public init(_ kind: Kind, _ location: Int, _ length: Int) { self.kind = kind; self.location = location; self.length = length }
    }

    public static let keywords: Set<String> = [
        "async", "await", "break", "case", "catch", "class", "const", "continue", "default", "delete", "do", "else",
        "false", "finally", "for", "function", "if", "in", "instanceof", "let", "new", "null", "of", "return",
        "switch", "this", "throw", "true", "try", "typeof", "undefined", "var", "void", "while", "yield",
    ]

    /// Splits a script into coloured runs. Plain names, operators and white space get no token.
    /// Template strings are one string token, `${…}` included; a regular expression literal is left plain.
    public static func tokens(_ source: String, api: Set<String> = []) -> [Token] {
        let u = Array(source.utf16)
        var out: [Token] = []
        var i = 0
        let n = u.count
        func at(_ k: Int) -> UInt16 { k < n ? u[k] : 0 }
        func isIdentStart(_ c: UInt16) -> Bool { (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c == 36 || c > 127 }
        func isDigit(_ c: UInt16) -> Bool { c >= 48 && c <= 57 }
        func previousSignificant(_ k: Int) -> UInt16 {
            var j = k - 1
            while j >= 0, u[j] == 32 || u[j] == 9 { j -= 1 }
            return j >= 0 ? u[j] : 0
        }
        while i < n {
            let c = u[i]
            // Comments.
            if c == 47, at(i + 1) == 47 {
                let start = i
                while i < n, u[i] != 10 { i += 1 }
                out.append(Token(.comment, start, i - start)); continue
            }
            if c == 47, at(i + 1) == 42 {
                let start = i
                i += 2
                while i < n, !(u[i] == 42 && at(i + 1) == 47) { i += 1 }
                i = min(n, i + 2)
                out.append(Token(.comment, start, i - start)); continue
            }
            // Strings: '…', "…" and `…`. A quote string ends at its line's end if it isn't closed.
            if c == 39 || c == 34 || c == 96 {
                let start = i
                i += 1
                while i < n, u[i] != c {
                    if u[i] == 92 { i += 2; continue }
                    if u[i] == 10, c != 96 { break }
                    i += 1
                }
                if i < n, u[i] == c { i += 1 }
                i = min(i, n)
                out.append(Token(.string, start, i - start)); continue
            }
            if isDigit(c) || (c == 46 && isDigit(at(i + 1))) {
                let start = i
                while i < n, isDigit(u[i]) || isIdentStart(u[i]) || u[i] == 46 { i += 1 }
                out.append(Token(.number, start, i - start)); continue
            }
            if isIdentStart(c) {
                let start = i
                while i < n, isIdentStart(u[i]) || isDigit(u[i]) { i += 1 }
                let word = String(utf16CodeUnits: Array(u[start..<i]), count: i - start)
                let afterDot = previousSignificant(start) == 46
                if keywords.contains(word), !afterDot {
                    out.append(Token(.keyword, start, i - start))
                } else if !afterDot, api.contains(word) {
                    out.append(Token(.api, start, i - start))
                }
                continue
            }
            i += 1
        }
        return out
    }

    /// What the gutter shows for one line.
    public enum Mark: Equatable, Sendable {
        /// Check found a problem here.
        case problem(String)
        /// A step this line ran failed, with its message.
        case failed(String)
        case running
        case passed
        case skipped

        var rank: Int {
            switch self {
            case .problem: return 5
            case .failed: return 4
            case .running: return 3
            case .passed: return 2
            case .skipped: return 1
            }
        }

        /// Whether the mark comes from a run, finished or not, rather than from Check.
        public var fromRun: Bool { if case .problem = self { return false }; return true }

        /// Whether the mark reports something wrong.
        public var isTrouble: Bool {
            switch self {
            case .problem, .failed: return true
            default: return false
            }
        }

        /// What a screen reader and the gutter's tooltip say.
        public var help: String {
            switch self {
            case .problem(let m): return m
            case .failed(let m): return "Failed in the last run: \(m)"
            case .running: return "Running now"
            case .passed: return "Passed in the last run"
            case .skipped: return "Skipped in the last run"
            }
        }
    }

    /// The script's line in a JavaScript stack: the first `command.js:LINE:COL` frame, less `base`, the line the
    /// wrapper starts on. The same sum as the prelude's `__line()`.
    public static func scriptLine(stack: String, base: Int) -> Int? {
        guard let r = stack.range(of: #"command\.js:(\d+):\d+"#, options: .regularExpression) else { return nil }
        let frame = stack[r].dropFirst("command.js:".count)
        guard let n = Int(frame.prefix(while: \.isNumber)), n > base else { return nil }
        return n - base
    }

    /// The line a syntax error names, from JSRunner.check's "… (line N)".
    public static func syntaxErrorLine(_ message: String) -> Int? {
        guard let r = message.range(of: #"\(line (\d+)\)\s*$"#, options: .regularExpression) else { return nil }
        let digits = message[r].filter(\.isNumber)
        return Int(digits)
    }

    /// Gutter marks by line number (from 1): Check's problems first, then the last run's steps that know their line.
    /// When a line ran more than once, a failure shows over a pass.
    /// `runError` is a run's failure that no step owns, such as "Script error: x is not defined (line 4)".
    public static func marks(problems: [ScriptCheck.Problem], syntaxError: String?, steps: [StepRecord],
                             runError: String? = nil) -> [Int: Mark] {
        var out: [Int: Mark] = [:]
        func put(_ line: Int, _ mark: Mark) {
            guard line >= 1 else { return }
            if let old = out[line], old.rank >= mark.rank { return }
            out[line] = mark
        }
        if let syntaxError, let line = syntaxErrorLine(syntaxError) { put(line, .problem(syntaxError)) }
        if let runError, let line = syntaxErrorLine(runError) { put(line, .failed(runError)) }
        for p in problems { put(p.line, .problem(p.message)) }
        for s in steps {
            guard let line = s.line else { continue }
            switch s.status {
            case .failed: put(line, .failed(s.message ?? "This step failed."))
            case .running: put(line, .running)
            case .passed, .dry: put(line, .passed)
            case .skipped: put(line, .skipped)
            case .pending: break
            }
        }
        return out
    }
}

/// Breakpoints in a script: line numbers where a run pauses before the step that line makes.
public enum ScriptBreakpoints {
    /// Whether a run pauses before this step: always while stepping through, otherwise on a breakpoint's line.
    public static func shouldPause(line: Int?, stepping: Bool, breakpoints: Set<Int>) -> Bool {
        if stepping { return true }
        guard let line else { return false }
        return breakpoints.contains(line)
    }

    /// Breakpoints still inside a script of `lineCount` lines, after an edit shortened it.
    public static func pruned(_ breakpoints: Set<Int>, lineCount: Int) -> Set<Int> {
        breakpoints.filter { $0 >= 1 && $0 <= lineCount }
    }

    /// Adds the line, or takes it away if it's there.
    public static func toggled(_ breakpoints: Set<Int>, _ line: Int) -> Set<Int> {
        var b = breakpoints
        if b.contains(line) { b.remove(line) } else { b.insert(line) }
        return b
    }
}
