import Foundation

/// Setup's first command for someone who picked Pro Tools: solo one of their own tracks through Pro Tools'
/// scripting interface, then press again to put it back. It needs no permission, moves no mouse, and leaves the
/// session's other solos alone. When Pro Tools doesn't answer, setup keeps `FirstCommand` and its Finder run.
public enum ProToolsFirstRun {
    public static let app = "com.avid.ProTools"

    /// What setup can offer once Pro Tools has answered.
    public struct Offer: Equatable, Sendable {
        /// The open session's name, empty when Pro Tools didn't say.
        public var session: String
        /// Every track in the session, counted.
        public var trackCount: Int
        /// Tracks worth soloing, in the session's order.
        public var tracks: [String]
        /// The track to start on: the first selected one, else the first.
        public var suggested: String

        /// "Pro Tools answered: Song 1, 24 tracks"
        public var headline: String {
            "Pro Tools answered: \(session.isEmpty ? "your session" : session), \(trackCount) track\(trackCount == 1 ? "" : "s")"
        }
    }

    /// Kinds of track you'd hear when soloed.
    static let audible: Set<String> = ["audio", "aux", "instrument", "routingfolder"]

    /// Reads the open session through `send`, which takes an SDK command and its body. Nil when Pro Tools isn't
    /// answering, has no session open, or has no track to solo, so setup shows its usual first command.
    public static func offer(send: (String, JSONValue?) throws -> JSONValue) -> Offer? {
        guard let name = try? send("GetSessionName", nil),
              let list = try? send("GetTrackList", PTSL.trackListBody) else { return nil }
        return offer(session: name["session_name"]?.stringValue ?? "", tracks: PTSL.tracks(list))
    }

    /// `tracks` as `PTSL.tracks` gives them. Left out: muted and hidden tracks, since soloing one shows nothing;
    /// tracks already soloed, since the first press would turn that off; and names shared by two tracks, since
    /// Pro Tools goes by name.
    static func offer(session: String, tracks: [JSONValue]) -> Offer? {
        let all = tracks.compactMap(\.objectValue)
        let names = all.compactMap { $0["name"]?.stringValue }
        let counts = Dictionary(names.map { ($0, 1) }, uniquingKeysWith: +)
        let usable = all.filter { t in
            guard let name = t["name"]?.stringValue, counts[name] == 1, !name.contains("{{") else { return false }
            return audible.contains((t["type"]?.stringValue ?? "").lowercased())
                && !["muted", "hidden", "soloed"].contains { t[$0] == .bool(true) }
        }
        let first = usable.first { $0["selected"] == .bool(true) } ?? usable.first
        guard let suggested = first?["name"]?.stringValue else { return nil }
        return Offer(session: session, trackCount: all.count, tracks: usable.compactMap { $0["name"]?.stringValue }, suggested: suggested)
    }

    /// One step that turns the track's solo on, or off again when it's on. Its ID is new each time.
    public static func make(track: String, name: String? = nil) -> Command {
        let title = name?.trimmingCharacters(in: .whitespaces).isEmpty == false ? name! : "Solo \(track)"
        // Text splits at commas, so a name with one goes in as a list.
        let tracks: JSONValue = track.contains(",") ? .array([.string(track)]) : .string(track)
        return Command(name: title, app: app, tags: ["my first command"],
                       summary: "Made during setup: solos \(track) through Pro Tools' scripting interface. Run it again to take the solo off.",
                       steps: [Step(action: "ptsl.trackState", ["tracks": tracks, "state": .string("Solo"), "value": .string("Toggle")])],
                       requires: Requirements(appVersion: ">=2023.12"))
    }

    /// What to say once the command has run, read back from Pro Tools rather than assumed. Nil when it can't be read.
    public static func result(track: String, send: (String, JSONValue?) throws -> JSONValue) -> String? {
        guard let list = try? send("GetTrackList", PTSL.trackListBody),
              let t = PTSL.tracks(list).first(where: { $0["name"]?.stringValue == track }) else { return nil }
        return t["soloed"] == .bool(true) ? "\(track) is soloed in Pro Tools. Run it again to take the solo off." : "\(track) is no longer soloed."
    }
}
