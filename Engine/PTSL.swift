import Foundation

// Pro Tools' scripting interface (Avid's Pro Tools Scripting SDK, "PTSL"): gRPC on 127.0.0.1:31416,
// one method, and a command number plus a JSON body in each request. Only the interoperability facts
// SonicFlow uses are written here (field numbers, command numbers, JSON keys); no Avid file ships with it.
// SonicFlow isn't made by or affiliated with Avid.

public enum PTSL {
    public static let host = "127.0.0.1"
    public static let port = 31416
    public static let path = "/ptsl.PTSL/SendGrpcRequest"
    /// The header version that current clients send and Pro Tools 2023.3 to 2025.10 accept.
    public static let headerVersion = 5

    public struct Command: Sendable, Equatable {
        public let name: String
        public let id: Int
        /// The first Pro Tools release that has it, for messages.
        public let since: String
        public let summary: String
    }

    public static let commands: [Command] = [
        .init(name: "GetTrackList", id: 3, since: "2022.12", summary: "List the session's tracks with their type, mute, solo and selection"),
        .init(name: "GetTaskStatus", id: 12, since: "2022.12", summary: "Read a long task's status"),
        .init(name: "HostReadyCheck", id: 13, since: "2022.12", summary: "Check that Pro Tools is ready for commands"),
        .init(name: "SetPlaybackMode", id: 32, since: "2022.12", summary: "Set Normal, Loop or Dynamic Transport playback"),
        .init(name: "GetSessionName", id: 42, since: "2022.12", summary: "Read the open session's name"),
        .init(name: "GetPTSLVersion", id: 55, since: "2022.12", summary: "Read the scripting interface's version"),
        .init(name: "GetPlaybackMode", id: 56, since: "2022.12", summary: "Read the playback mode"),
        .init(name: "GetTransportState", id: 59, since: "2022.12", summary: "Read whether Pro Tools is stopped, playing or recording"),
        .init(name: "ClearMemoryLocation", id: 61, since: "2023.3", summary: "Clear memory locations by number"),
        .init(name: "TogglePlayState", id: 64, since: "2023.3", summary: "Start or stop playback"),
        .init(name: "ToggleRecordEnable", id: 65, since: "2023.3", summary: "Arm or disarm the transport for recording"),
        .init(name: "PlayHalfSpeed", id: 66, since: "2023.3", summary: "Play at half speed"),
        .init(name: "RecordHalfSpeed", id: 67, since: "2023.3", summary: "Record at half speed"),
        .init(name: "EditMemoryLocation", id: 68, since: "2023.3", summary: "Change a memory location"),
        .init(name: "GetMemoryLocations", id: 69, since: "2023.3", summary: "List markers and memory locations"),
        .init(name: "RegisterConnection", id: 70, since: "2023.3", summary: "Register a client (SonicFlow does this for you)"),
        .init(name: "CreateMemoryLocation", id: 71, since: "2023.6", summary: "Add a marker or memory location"),
        .init(name: "CreateNewTracks", id: 72, since: "2023.9", summary: "Make new tracks"),
        .init(name: "SelectTracksByName", id: 73, since: "2023.9", summary: "Select tracks by name"),
        .init(name: "SetTimelineSelection", id: 81, since: "2023.9", summary: "Set the timeline selection"),
        .init(name: "GetTimelineSelection", id: 82, since: "2023.9", summary: "Read the timeline selection"),
        .init(name: "SelectMemoryLocation", id: 84, since: "2023.12", summary: "Go to a memory location"),
        .init(name: "SetTrackMuteState", id: 85, since: "2023.12", summary: "Mute or unmute tracks by name"),
        .init(name: "SetTrackSoloState", id: 86, since: "2023.12", summary: "Solo or unsolo tracks by name"),
        .init(name: "SetTrackRecordEnableState", id: 88, since: "2025.10", summary: "Record-arm tracks by name"),
        .init(name: "SetTrackRecordSafeEnableState", id: 89, since: "2023.12", summary: "Record-safe tracks by name"),
        .init(name: "SetTrackInputMonitorState", id: 90, since: "2023.12", summary: "Set input monitoring on tracks"),
        .init(name: "SetTrackHiddenState", id: 92, since: "2023.12", summary: "Hide or show tracks"),
        .init(name: "SetTrackInactiveState", id: 93, since: "2023.12", summary: "Make tracks inactive or active"),
        .init(name: "Undo", id: 104, since: "2024.6", summary: "Undo"),
        .init(name: "Redo", id: 105, since: "2024.6", summary: "Redo"),
        .init(name: "ClearAllMemoryLocations", id: 117, since: "2024.10", summary: "Clear every memory location"),
        .init(name: "GetEditSelection", id: 131, since: "2025.6", summary: "Read the edit selection"),
        .init(name: "PollEvents", id: 135, since: "2025.6", summary: "Read events Pro Tools has queued"),
        .init(name: "CreateSignalPath", id: 146, since: "2025.10", summary: "Make an input, output or bus path"),
        .init(name: "SetTrackMainOutputAssignments", id: 147, since: "2025.10", summary: "Route tracks' main outputs"),
        .init(name: "SetTrackColor", id: 153, since: "2025.10", summary: "Color tracks"),
        .init(name: "DeleteTracks", id: 157, since: "2025.10", summary: "Delete tracks"),
    ]

    static let byName: [String: Command] = Dictionary(uniqueKeysWithValues: commands.map { ($0.name.lowercased(), $0) })

    /// A command by SDK name (SelectTracksByName, CId_SelectTracksByName), SoundFlow-style name (selectTracksByName)
    /// or number. Numbers SonicFlow doesn't list pass through, so newer commands work before they're named here.
    public static func command(_ text: String) -> Command? {
        let t = text.trimmingCharacters(in: .whitespaces)
        if let n = Int(t), n > 0 { return commands.first { $0.id == n } ?? Command(name: commandNames[n] ?? "Command \(n)", id: n, since: "", summary: "") }
        let name = PTSLNames.command(t)
        if let known = byName[name.lowercased()] { return known }
        if let id = commandIDsLower[name.lowercased()] { return Command(name: commandNames[id] ?? name, id: id, since: "", summary: "") }
        return nil
    }

    static let commandIDsLower: [String: Int] = Dictionary(uniqueKeysWithValues: commandIDs.map { ($0.key.lowercased(), $0.value) })
    static let commandNames: [Int: String] = Dictionary(uniqueKeysWithValues: commandIDs.map { ($0.value, $0.key) })

    /// SoundFlow's own sf.app.proTools helpers, and SDK commands it answers in its own way. SoundFlowCompat.swift has each.
    public static let soundFlowHelpers: Set<String> = [
        "invalidate", "tracks", "memoryLocations", "hasOpenSession", "getSessionPath", "renameTrack", "setMainCounterFormat", "clearSpecial", "importAudio",
    ]

    /// Whether `sf.app.proTools.<name>` runs, and if not, why. nil when it runs.
    public static func soundFlowCallProblem(_ name: String) -> String? {
        if soundFlowHelpers.contains(name) || command(name) != nil { return nil }
        return "sf.app.proTools.\(name) isn't a Pro Tools SDK command SonicFlow knows. Run it by number with ptsl.send if your Pro Tools has it."
    }

    public static func request(command: Int, sessionID: String, body: String) -> [UInt8] {
        var header = ProtoWriter()
        header.int(2, command)
        header.int(3, headerVersion)
        header.string(4, sessionID)
        var r = ProtoWriter()
        r.message(1, header.bytes)
        r.string(2, body)
        return r.bytes
    }

    public struct Response: Equatable, Sendable {
        public var status: Int
        public var body: String
        public var errorJSON: String
    }

    public static func response(_ bytes: [UInt8]) throws -> Response {
        let m = try ProtoMessage(bytes)
        let header = try m.message(1)
        return Response(status: header?.int(3) ?? 0, body: m.string(2), errorJSON: m.string(3))
    }

    public static let completed = 3, failed = 4

    /// Request bodies as Pro Tools takes them: snake_case keys, and lists where it wants lists (track_names).
    public static func body(_ v: JSONValue?) -> JSONValue {
        guard let v, case .object = v else { return .object([:]) }
        let snaked = PTSLNames.keys(v, PTSLNames.snake)
        guard case .object(var o) = snaked else { return snaked }
        // Every *_names and *_ids field in the SDK is a list but duplicate_names, which says how to handle clashes.
        for (k, value) in o where (k.hasSuffix("_names") || k.hasSuffix("_ids")) && k != "duplicate_names" {
            if case .string = value { o[k] = .array([value]) }
        }
        // Scripts written for SoundFlow may give "Replace" or "Loop"; Pro Tools names them SM_Replace and PM_Loop.
        for (k, prefix) in enumPrefixes {
            if case .string(let s)? = o[k], !s.isEmpty, !s.hasPrefix(prefix) {
                let word = s == "Remove" && prefix == "SM_" ? "Subtract" : s.prefix(1).uppercased() + s.dropFirst()
                o[k] = .string(prefix + word)
            }
        }
        return .object(o)
    }

    static let enumPrefixes = ["selection_mode": "SM_", "playback_mode": "PM_", "track_format": "TF_", "track_timebase": "TTB_", "location_type": "TLType_"]

    public static func json(_ v: JSONValue) -> String { (try? JSONValue.encodeString(v, pretty: false)) ?? "{}" }

    public static func parse(_ s: String) -> JSONValue {
        guard !s.isEmpty, let v = try? JSONValue.decode(s) else { return .object([:]) }
        return v
    }

    public struct Failure: Error, LocalizedError, Equatable, Sendable {
        public let command: String
        public let type: String
        public let message: String
        public init(command: String, type: String, message: String) { self.command = command; self.type = type; self.message = message }
        public var errorDescription: String? { message }
        /// Pro Tools lost or never had this client's registration.
        public var needsRegistration: Bool {
            type == "SDK_SessionIdParseError" || message.localizedCaseInsensitiveContains("RegisterConnection")
        }
    }

    static let errorNames: [Int: String] = [
        10: "OS_ProToolsIsNotAvailable", 100: "PT_UnknownError", 105: "PT_NoTracksFound", 106: "PT_NoOpenedSession",
        107: "PT_NoTrackFound", 126: "PT_InvalidParameter", 127: "PT_Forbidden", 130: "PT_ForbiddenTrackType",
        133: "PT_UnsupportedCommand", 134: "PT_HostNotReady", 135: "PT_CannotBeDone", 137: "PT_CommandTimeout",
        138: "PT_HostIsBusy", 401: "SDK_VersionMismatch", 402: "SDK_NotImplemented", 403: "SDK_SessionIdParseError", 501: "SDK_GrpcGeneric",
    ]

    /// Turns a failed answer into a message that says what to do.
    public static func failure(_ command: Command, _ r: Response) -> Failure {
        var type = "", detail = ""
        if case .object(let o) = parse(r.errorJSON), case .array(let errors)? = o["errors"] {
            let first = errors.first { if case .object(let e) = $0, e["is_warning"] != .bool(true) { return true }; return false } ?? errors.first
            if case .object(let e)? = first {
                switch e["command_error_type"] {
                case .string(let s)?: type = s
                case .number(let n)?: type = errorNames[Int(n)] ?? "\(Int(n))"
                default: break
                }
                if case .string(let m)? = e["command_error_message"] { detail = m }
            }
        }
        let advice: String
        switch type {
        case "PT_NoOpenedSession": advice = "Open a session in Pro Tools first."
        case "PT_UnsupportedCommand", "SDK_NotImplemented":
            advice = command.since.isEmpty ? "This Pro Tools doesn't support \(command.name)." : "\(command.name) needs Pro Tools \(command.since) or later."
        case "PT_HostNotReady", "PT_HostIsBusy": advice = "Pro Tools is busy. Close any open dialog and try again."
        case "PT_NoTrackFound", "PT_NoTracksFound": advice = "Pro Tools couldn't find that track. Check the name, including capitals."
        case "PT_InvalidParameter": advice = "Pro Tools didn't accept the body for \(command.name)."
        case "PT_ForbiddenTrackType": advice = "That kind of track can't do this, such as muting the Master."
        case "OS_ProToolsIsNotAvailable": advice = "Pro Tools isn't running."
        default: advice = "Pro Tools couldn't do \(command.name)."
        }
        let message = detail.isEmpty || detail == advice ? advice : "\(advice) (\(detail))"
        return Failure(command: command.name, type: type, message: message)
    }
}

// MARK: Steps

extension PTSL {
    public struct TrackState: Sendable {
        public let title: String
        public let command: String
        /// The key in GetTrackList's track_attributes that shows it.
        public let attribute: String
    }

    public static let trackStates: [TrackState] = [
        .init(title: "Mute", command: "SetTrackMuteState", attribute: "is_muted"),
        .init(title: "Solo", command: "SetTrackSoloState", attribute: "is_soloed"),
        .init(title: "Record arm", command: "SetTrackRecordEnableState", attribute: "is_record_enabled"),
        .init(title: "Hidden", command: "SetTrackHiddenState", attribute: "is_hidden"),
        .init(title: "Inactive", command: "SetTrackInactiveState", attribute: "is_inactive"),
    ]

    public static func trackState(_ title: String) -> TrackState? {
        trackStates.first { $0.title.caseInsensitiveCompare(title) == .orderedSame || $0.command.caseInsensitiveCompare(title) == .orderedSame }
    }

    /// Track names from a step: a list, or text with commas between names.
    public static func trackNames(_ v: JSONValue?) -> [String] {
        switch v {
        case .array(let a)?: return a.compactMap { $0.stringValue }.filter { !$0.isEmpty }
        case .string(let s)?: return s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        default: return []
        }
    }

    /// The step's track names, given the session's own: text that is exactly one track's name is that track, commas
    /// and all, such as "Gtr, left".
    public static func trackNames(_ v: JSONValue?, in session: [String]) -> [String] {
        if case .string(let s)? = v, session.contains(s) { return [s] }
        return trackNames(v)
    }

    public static func selectionMode(_ s: String?) -> String {
        switch s?.lowercased() {
        case "add": return "SM_Add"
        case "remove", "subtract": return "SM_Subtract"
        default: return "SM_Replace"
        }
    }

    public static let trackListBody: JSONValue = .object([
        "page_limit": .number(0),
        "track_filter_list": .array([.object(["filter": .string("All"), "is_inverted": .bool(false)])]),
        "is_filter_list_additive": .bool(false),
        "pagination_request": .object(["limit": .number(1000), "offset": .number(0)]),
    ])

    /// Whether a track attribute is set: Pro Tools answers with names such as "None" and "SetExplicitly", or booleans.
    /// A track muted only through its VCA ("SetImplicitly") counts as off, so a toggle turns its own mute on.
    public static func isOn(_ v: JSONValue?) -> Bool {
        switch v {
        case .bool(let b)?: return b
        case .number(let n)?: return n != 0
        case .string(let s)?:
            let l = s.lowercased()
            return l == "true" || (l.contains("explicit") && !l.hasPrefix("none"))
        default: return false
        }
    }

    /// `isOn`, but nil for an attribute that isn't there or a word we don't know.
    static func knownState(_ v: JSONValue?) -> Bool? {
        switch v {
        case .bool?, .number?: return isOn(v)
        case .string(let s)?:
            let l = s.lowercased()
            return l == "true" || l == "false" || l.hasSuffix("none") || l.contains("explicit") || l.contains("implicit") ? isOn(v) : nil
        default: return nil
        }
    }

    /// What GetTrackList shows after a track state was set.
    public enum StateCheck: Equatable, Sendable {
        case done
        /// These tracks still show the old state.
        case unchanged([String])
        /// These tracks, or this state on them, aren't in the answer, so it can't tell.
        case unknown([String])
    }

    /// Compares a fresh GetTrackList with the state that was asked for. Only a state Pro Tools clearly shows counts as
    /// unchanged: a missing track, attribute or a word we don't know is unknown.
    public static func checkState(_ answer: JSONValue, tracks names: [String], state: TrackState, on: Bool) -> StateCheck {
        let list = answer.objectValue?["track_list"]?.arrayValue ?? []
        var unchanged: [String] = [], unknown: [String] = []
        for name in names {
            let shown = list.filter { $0.objectValue?["name"]?.stringValue == name }
                .map { shows($0.objectValue?["track_attributes"]?.objectValue?[state.attribute], on: on) }
            if shown.contains(true) { continue }
            if shown.isEmpty || shown.contains(nil) { unknown.append(name) } else { unchanged.append(name) }
        }
        if !unchanged.isEmpty { return .unchanged(unchanged) }
        return unknown.isEmpty ? .done : .unknown(unknown)
    }

    /// Whether an attribute shows the state asked for; nil when it can't be told. A track that is only muted, soloed or
    /// hidden through its VCA or folder ("SetImplicitly") passes both ways: that part isn't the track's own to change.
    static func shows(_ v: JSONValue?, on: Bool) -> Bool? {
        switch v {
        case .bool?, .number?: return isOn(v) == on
        case .string(let s)?:
            let l = s.lowercased()
            if l.contains("implicit") && !l.contains("explicit") { return true }
            guard l == "true" || l == "false" || l.hasSuffix("none") || l.contains("explicit") else { return nil }
            return isOn(v) == on
        default: return nil
        }
    }

    /// GetTrackList's answer as plain track records: name, type (Audio, Vca, Aux …), id, index, color and states.
    public static func tracks(_ answer: JSONValue) -> [JSONValue] {
        guard case .array(let list)? = answer.objectValue?["track_list"] else { return [] } // {} when the session has none
        return list.compactMap { t in
            guard let o = t.objectValue, let name = o["name"]?.stringValue else { return nil }
            let attrs = o["track_attributes"]?.objectValue ?? [:]
            var type = o["type"]?.stringValue ?? ""
            for p in ["TT_", "TType_"] where type.hasPrefix(p) { type.removeFirst(p.count) }
            if type.hasSuffix("Track") && type.count > 5 { type.removeLast(5) }
            var r: [String: JSONValue] = [
                "name": .string(name), "type": .string(type),
                "selected": .bool(isOn(attrs["is_selected"]) || attrs["is_selected"]?.stringValue?.lowercased().hasPrefix("set") == true),
                "muted": .bool(isOn(attrs["is_muted"])), "soloed": .bool(isOn(attrs["is_soloed"])),
                "recordArmed": .bool(isOn(attrs["is_record_enabled"])), "hidden": .bool(isOn(attrs["is_hidden"])),
                "armable": .bool(["audio", "instrument", "midi"].contains(type.lowercased())),
            ]
            // Left out when Pro Tools doesn't say, or says something new, so a script can tell "no" from "not known".
            for (k, name) in [("is_hidden", "isHidden"), ("is_inactive", "isInactive"), ("is_open", "isOpen")] {
                if let b = knownState(attrs[k]) { r[name] = .bool(b) }
            }
            if let s = attrs["is_selected"]?.stringValue { r["selectedState"] = .string(s.replacingOccurrences(of: #"^(TAState|TAS)_"#, with: "", options: .regularExpression)) }
            for k in ["id", "index", "color", "format", "parent_folder_name"] { if let v = o[k] { r[PTSLNames.camel(k)] = v } }
            return .object(r)
        }
    }

    /// Tracks with solo and mute buttons of their own: not masters, basic folders or video.
    static let mixTypes: Set<String> = ["audio", "aux", "instrument", "midi", "vca", "routingfolder"]

    public static func filter(_ tracks: [JSONValue], only: String?) -> [JSONValue] {
        switch only?.lowercased() {
        case "selected": return tracks.filter { $0.objectValue?["selected"] == .bool(true) }
        case "muted": return tracks.filter { $0.objectValue?["muted"] == .bool(true) }
        case "soloed": return tracks.filter { $0.objectValue?["soloed"] == .bool(true) }
        case "vca": return tracks.filter { $0.objectValue?["type"]?.stringValue?.lowercased() == "vca" }
        case "mix": return tracks.filter { t in
            t["hidden"] != .bool(true) && mixTypes.contains(t["type"]?.stringValue?.lowercased() ?? "")
        }
        case "hidden": return tracks.filter { $0.objectValue?["hidden"] == .bool(true) }
        default: return tracks
        }
    }

    /// The Pro Tools row in Check my DAW: whether the scripting SDK answered, and what it said.
    public struct Check: Equatable, Sendable {
        public enum Status: String, Sendable { case answering = "Answering", noSession = "No session", notAnswering = "No answer" }
        public var status: Status
        public var text: String
    }

    public static func check(session: JSONValue?, trackCount: Int?, error: String?) -> Check {
        if let error {
            if error.localizedCaseInsensitiveContains("session") && !error.localizedCaseInsensitiveContains("isn't answering") {
                return Check(status: .noSession, text: "Pro Tools answered, but no session is open. Open one, then press Check again.")
            }
            return Check(status: .notAnswering, text: error)
        }
        let name = session?["name"]?.stringValue.map { "Session \($0)" } ?? "The session"
        let summary = session?["summary"]?.stringValue ?? ""
        let tracks = trackCount.map { ", \($0) track\($0 == 1 ? "" : "s")" } ?? ""
        return Check(status: .answering, text: "\(name)\(summary.isEmpty ? "" : ": " + summary)\(tracks). Solo, mute, markers and loop work through it with no permission needed.")
    }

    /// The commands Get session info sends, each answer kept under its name. Only the first must answer.
    public static let sessionCommands = ["GetSessionName", "GetSessionPath", "GetSessionSampleRate", "GetSessionBitDepth", "GetSessionTimeCodeRate"]

    /// The folder a session file is in. Pro Tools may give a POSIX path or a colon-separated Mac path.
    public static func folder(ofSessionPath path: String) -> String {
        let sep: Character = path.contains("/") ? "/" : ":"
        var parts = path.split(separator: sep, omittingEmptySubsequences: false).map(String.init)
        if let last = parts.last, last.lowercased().hasSuffix(".ptx") || last.lowercased().hasSuffix(".ptf") || last.isEmpty { parts.removeLast() }
        return parts.joined(separator: String(sep))
    }

    /// Get session info's answer, from the answers it got: name, path, folder, sampleRate (a number),
    /// bitDepth and timecode (words, such as "24-bit" and "29.97 drop"), and a one-line summary.
    public static func sessionInfo(_ answers: [String: JSONValue]) -> JSONValue {
        var o: [String: JSONValue] = [:]
        if let n = answers["GetSessionName"]?["session_name"]?.stringValue { o["name"] = .string(n) }
        if let p = answers["GetSessionPath"]?["session_path"]?["path"]?.stringValue, !p.isEmpty {
            o["path"] = .string(p); o["folder"] = .string(folder(ofSessionPath: p))
        }
        var summary: [String] = []
        if let raw = answers["GetSessionSampleRate"]?["sample_rate"] {
            let number: Int? = raw.stringValue.map { Int($0.filter(\.isNumber)) } ?? raw.doubleValue.map { Int($0) }
            if let n = number, n > 0 {
                o["sampleRate"] = .number(Double(n))
                let k = Double(n) / 1000
                summary.append((k == k.rounded() ? String(Int(k)) : String(k)) + " kHz")
            }
        }
        if let raw = answers["GetSessionBitDepth"]?["current_setting"]?.stringValue {
            let words: [String: String] = ["16": "16-bit", "24": "24-bit", "32float": "32-bit float"]
            let key = raw.lowercased().replacingOccurrences(of: "bdepth_", with: "").replacingOccurrences(of: "bit", with: "").replacingOccurrences(of: "_", with: "")
            if let w = words[key] { o["bitDepth"] = .string(w); summary.append(w) }
        }
        if let raw = answers["GetSessionTimeCodeRate"]?["current_setting"]?.stringValue, let r = raw.range(of: "Fps") {
            var rest = String(raw[r.upperBound...])
            let drop = rest.hasSuffix("Drop")
            if drop { rest.removeLast(4) }
            if rest.count > 2 { rest.insert(".", at: rest.index(rest.startIndex, offsetBy: 2)) }
            let words = rest + (drop ? " drop" : "")
            o["timecode"] = .string(words); summary.append(rest + " fps" + (drop ? " drop" : ""))
        }
        o["summary"] = .string(summary.joined(separator: " · "))
        return .object(o)
    }
}
