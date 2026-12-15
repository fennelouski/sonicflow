import Foundation

/// State an app reports over OSC, such as AbletonOSC's replies, turned into state keys that deck keys and
/// surface items can show. A pack lists the replies it understands; SonicFlow listens on `port` on this Mac.
public struct OSCFeedback: Codable, Hashable, Sendable {
    /// The port replies arrive on, such as 11001 for AbletonOSC.
    public var port: Int
    public var rules: [Rule]
    /// Messages that ask the app to start sending its state, such as AbletonOSC's start_listen addresses.
    public var subscribe: Subscribe?
    /// A message the app answers, to check that it's listening, such as AbletonOSC's /live/test.
    /// It goes to the subscribe host and port.
    public var test: Test?

    public struct Test: Codable, Hashable, Sendable {
        /// What's being checked, for setup: "AbletonOSC".
        public var name: String
        public var address: String
        public var args: JSONValue?
        /// The reply's address. `*` matches any run of characters.
        public var reply: String
        /// What to do when there's no reply, such as how to install it.
        public var fix: String
        public init(name: String, address: String, args: JSONValue? = nil, reply: String, fix: String) {
            self.name = name; self.address = address; self.args = args; self.reply = reply; self.fix = fix
        }
        public var message: OSCMessage { OSCMessage(address, OSCMessage.arguments(from: args)) }
    }

    public struct Subscribe: Codable, Hashable, Sendable {
        /// Where to send them: this Mac unless a pack says otherwise.
        public var host: String?
        public var port: Int
        public var messages: [Message]
        /// Replies that mean the app has forgotten the subscription, such as "/live/startup" when Live reloads its
        /// control surface script. The messages are sent again when one arrives.
        public var resendOn: [String]?

        public init(host: String? = nil, port: Int, messages: [Message], resendOn: [String]? = nil) {
            self.host = host; self.port = port; self.messages = messages; self.resendOn = resendOn
        }
    }

    public struct Message: Codable, Hashable, Sendable {
        public var address: String
        public var args: JSONValue?
        /// OSC types for `args`, as for the Send OSC step, such as "if".
        public var types: String?
        public init(address: String, args: JSONValue? = nil, types: String? = nil) { self.address = address; self.args = args; self.types = types }
        public var osc: OSCMessage { OSCMessage(address, OSCMessage.arguments(from: args, types: types)) }
    }

    public struct Rule: Codable, Hashable, Sendable {
        /// The reply's address, such as "/live/song/get/is_playing". `*` matches any run of characters.
        public var address: String
        /// The state key to set, such as "live.playing". `$1`, `$2`… are the reply's first, second… argument,
        /// so "live.track.$1.volume" gives one key per track.
        public var key: String
        /// What the key means, for the deck designer's state menu: "Live is playing".
        public var label: String?
        /// Keep every argument not used in the key, as a list, such as the names in AbletonOSC's track_names reply,
        /// for a deck that makes a key per item (see `DeckList`).
        public var list: Bool?
        /// Group the arguments into one object per item, named in order, such as ["name", "time"] for AbletonOSC's
        /// cue_points reply of name, time, name, time…; a list of these objects is kept. A short last group is left out.
        public var fields: [String]?

        public init(address: String, key: String, label: String? = nil, list: Bool? = nil, fields: [String]? = nil) {
            self.address = address; self.key = key; self.label = label; self.list = list; self.fields = fields
        }

        /// Arguments named in the key, such as 1 for "$1".
        var usedArguments: [Int] {
            var out: [Int] = []
            var rest = Substring(key)
            while let r = rest.range(of: "$") {
                let digits = rest[r.upperBound...].prefix { $0.isNumber }
                if let n = Int(digits) { out.append(n) }
                rest = rest[r.upperBound...]
            }
            return out
        }
    }

    public init(port: Int, rules: [Rule], subscribe: Subscribe? = nil, test: Test? = nil) {
        self.port = port; self.rules = rules; self.subscribe = subscribe; self.test = test
    }

    /// True when this reply means the subscription should be sent again.
    public func asksToResubscribe(_ message: OSCMessage) -> Bool {
        (subscribe?.resendOn ?? []).contains { Wildcard.matches($0, message.address) }
    }

    /// The state keys a reply sets, and their values. The value is the reply's last argument not used in the key,
    /// or true when there is none; for a `list` rule, all of them in order; with `fields`, one object per group.
    public static func states(for message: OSCMessage, rules: [Rule]) -> [(key: String, value: JSONValue)] {
        rules.compactMap { rule in
            guard Wildcard.matches(rule.address, message.address) else { return nil }
            let used = rule.usedArguments
            guard used.allSatisfy({ $0 >= 1 && $0 <= message.arguments.count }) else { return nil }
            var key = rule.key
            // Longest numbers first, so $12 isn't read as $1 then 2.
            for n in Set(used).sorted(by: >) { key = key.replacingOccurrences(of: "$\(n)", with: text(message.arguments[n - 1])) }
            let free = message.arguments.indices.filter { !used.contains($0 + 1) }
            let value: JSONValue
            if let names = rule.fields, !names.isEmpty {
                value = .array(stride(from: 0, to: free.count - names.count + 1, by: names.count).map { start in
                    .object(Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, json(message.arguments[free[start + $0]])) }))
                })
            } else if rule.list == true {
                value = .array(free.map { json(message.arguments[$0]) })
            } else {
                value = free.last.map { json(message.arguments[$0]) } ?? .bool(true)
            }
            return (key, value)
        }
    }

    static func text(_ a: OSCMessage.Argument) -> String {
        switch a {
        case .int(let i): return String(i)
        case .float(let f): return f.rounded() == f ? String(Int(f)) : String(f)
        case .string(let s): return s
        case .bool(let b): return b ? "true" : "false"
        case .blob: return "blob"
        }
    }

    static func json(_ a: OSCMessage.Argument) -> JSONValue {
        switch a {
        case .int(let i): return .number(Double(i))
        // Float32 to the nearest 1/10000, so 0.85 isn't stored as 0.8500000238.
        case .float(let f): return .number((Double(f) * 10_000).rounded() / 10_000)
        case .string(let s): return .string(s)
        case .bool(let b): return .bool(b)
        case .blob(let d): return .string(d.base64EncodedString())
        }
    }

    /// Problems lint reports for a pack's OSC feedback.
    public static func problems(_ f: OSCFeedback) -> [String] {
        var out: [String] = []
        if !(1024...65535).contains(f.port) { out.append("oscFeedback port \(f.port) must be between 1024 and 65535.") }
        if f.rules.isEmpty { out.append("oscFeedback has no rules.") }
        if let sub = f.subscribe {
            if !(1...65535).contains(sub.port) { out.append("oscFeedback subscribe port \(sub.port) must be between 1 and 65535.") }
            if sub.port == f.port { out.append("oscFeedback subscribe port is the port replies arrive on; it should be the app's own port.") }
            for m in sub.messages where !m.address.hasPrefix("/") { out.append("oscFeedback subscribe address \"\(m.address)\" must start with /.") }
        }
        if let t = f.test {
            if f.subscribe == nil { out.append("oscFeedback test needs subscribe, which says where to send it.") }
            if !t.address.hasPrefix("/") || !t.reply.hasPrefix("/") { out.append("oscFeedback test addresses must start with /.") }
        }
        let allowed = StateWatch.keyCharacters.union(CharacterSet(charactersIn: "$"))
        for r in f.rules {
            if !r.address.hasPrefix("/") { out.append("oscFeedback address \"\(r.address)\" must start with /.") }
            if r.key.isEmpty || r.key.unicodeScalars.contains(where: { !allowed.contains($0) }) {
                out.append("oscFeedback key \"\(r.key)\" can only have letters, digits, dots, dashes, underscores and $1-style arguments.")
            }
        }
        return out
    }
}
