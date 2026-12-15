import Foundation

/// The hand-made step of the Ableton Live over OSC pack: AbletonOSC copied into Live's Remote Scripts folder, under
/// the name Live lists as a control surface. Setup reads the folder and says what's left to do; the folder can be
/// opened, and made if it's missing, from setup.
public enum AbletonOSCSetup {
    /// Where Live looks for the user's own control surface scripts.
    public static func remoteScripts(home: URL) -> URL {
        home.appendingPathComponent("Music/Ableton/User Library/Remote Scripts", isDirectory: true)
    }

    public static let downloadURL = "https://github.com/ideoforms/AbletonOSC"

    public enum State: Equatable, Sendable {
        /// No Remote Scripts folder yet: Live makes the User Library on first run, but not this folder.
        case noFolder
        /// The folder is there without AbletonOSC in it.
        case missing
        /// A copy under another name, such as AbletonOSC-master from GitHub's zip: Live lists the folder's name, and
        /// AbletonOSC's own files expect "AbletonOSC".
        case misnamed(String)
        /// A folder named AbletonOSC without the script's __init__.py, such as the zip's outer folder copied whole.
        case nested
        case installed
    }

    /// The state from the Remote Scripts folder's entries (nil when the folder is missing) and whether a given entry
    /// holds `__init__.py`.
    public static func state(entries: [String]?, hasInit: (String) -> Bool) -> State {
        guard let entries else { return .noFolder }
        if entries.contains("AbletonOSC") { return hasInit("AbletonOSC") ? .installed : .nested }
        if let other = entries.sorted().first(where: { $0.lowercased().hasPrefix("abletonosc") && hasInit($0) }) { return .misnamed(other) }
        return .missing
    }

    /// The state of the folder on this Mac.
    public static func state(home: URL, fileManager: FileManager = .default) -> State {
        let folder = remoteScripts(home: home)
        let entries = try? fileManager.contentsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix(".") }
        return state(entries: entries) { name in
            fileManager.fileExists(atPath: folder.appendingPathComponent(name).appendingPathComponent("__init__.py").path)
        }
    }

    /// One line for setup: what's done, or the next step.
    public static func message(_ s: State) -> String {
        switch s {
        case .noFolder:
            return "Live's Remote Scripts folder isn't there yet. Open it from here (SonicFlow makes it), then copy AbletonOSC into it."
        case .missing:
            return "AbletonOSC isn't in Live's Remote Scripts folder. Download it, then copy its folder there, named AbletonOSC."
        case .misnamed(let name):
            return "AbletonOSC is in Remote Scripts as \(name). Rename the folder AbletonOSC, then restart Live."
        case .nested:
            return "The AbletonOSC folder has no __init__.py at its top. The script is probably one folder further in: move that folder up and name it AbletonOSC."
        case .installed:
            return "AbletonOSC is in Live's Remote Scripts folder. In Live's Settings, Link, Tempo & MIDI, choose it as a Control Surface."
        }
    }
}
