import Foundation
import Engine

// MARK: Schedules

/// Works out which schedule triggers came due since the last look. A timer calls `tick` every
/// so often; a missed time (the Mac was asleep) still fires if it was missed by no more than
/// `catchUp`, and is skipped otherwise so an overnight bounce doesn't start at lunchtime.
public final class ScheduleClock: @unchecked Sendable {
    public var catchUp: TimeInterval
    public var calendar: Calendar
    private var last: Date
    private let lock = NSLock()

    public init(start: Date = Date(), catchUp: TimeInterval = 15 * 60, calendar: Calendar = .current) {
        self.last = start; self.catchUp = catchUp; self.calendar = calendar
    }

    public struct Result: Equatable, Sendable {
        public var due: [String]
        public var skipped: [String]
    }

    /// Trigger IDs due between the last tick and `now`, and those missed by too long.
    public func tick(now: Date, triggers: [Trigger]) -> Result {
        lock.lock(); defer { lock.unlock() }
        var due: [String] = [], skipped: [String] = []
        for t in triggers where t.enabled {
            guard case .schedule(let s) = t.input, let next = s.nextFire(after: last, calendar: calendar), next <= now else { continue }
            if now.timeIntervalSince(next) <= catchUp { due.append(t.id) } else { skipped.append(t.id) }
        }
        if now > last { last = now }
        return Result(due: due, skipped: skipped)
    }
}

// MARK: Devices

/// Turns lists of connected devices into connect and disconnect events. The first list for each kind
/// of device is what was there at launch, so it doesn't count as connecting.
public final class DeviceChangeTracker: @unchecked Sendable {
    private var known: [SystemEventInput.Device: [String: Int]] = [:]
    private let lock = NSLock()

    public init() {}

    /// Events for what changed since the last list of this kind. Two devices with one name count separately.
    public func update(_ device: SystemEventInput.Device, names: [String]) -> [InputEvent] {
        lock.lock(); defer { lock.unlock() }
        var now: [String: Int] = [:]
        for n in names { now[n, default: 0] += 1 }
        guard let before = known[device] else { known[device] = now; return [] }
        known[device] = now
        var out: [InputEvent] = []
        for name in Set(before.keys).union(now.keys).sorted() {
            let diff = (now[name] ?? 0) - (before[name] ?? 0)
            let kind: SystemEventInput.Kind = diff > 0 ? .deviceConnected : .deviceDisconnected
            for _ in 0..<abs(diff) { out.append(.system(kind: kind, device: device, name: name)) }
        }
        return out
    }

    private var knownSerials: [SystemEventInput.Device: [String: String]] = [:]

    /// Like `update(_:names:)` for devices with serial numbers: events carry the serial, so a trigger can
    /// name one of two identical Stream Decks.
    public func update(_ device: SystemEventInput.Device, devices: [(name: String, serial: String)]) -> [InputEvent] {
        lock.lock(); defer { lock.unlock() }
        let now = Dictionary(devices.map { ($0.serial, $0.name) }, uniquingKeysWith: { a, _ in a })
        guard let before = knownSerials[device] else { knownSerials[device] = now; return [] }
        knownSerials[device] = now
        var out: [InputEvent] = []
        for (serial, name) in now.sorted(by: { $0.key < $1.key }) where before[serial] == nil {
            out.append(.system(kind: .deviceConnected, device: device, name: name, serial: serial))
        }
        for (serial, name) in before.sorted(by: { $0.key < $1.key }) where now[serial] == nil {
            out.append(.system(kind: .deviceDisconnected, device: device, name: name, serial: serial))
        }
        return out
    }
}

// MARK: Files

/// Polls the folders that file triggers watch and reports files that arrived and stopped growing.
/// Files already there when a folder is first seen don't count.
public final class FileArrivalWatcher: @unchecked Sendable {
    private struct FolderState { var known: [String: Int64] = [:]; var pending: [String: Int64] = [:] }
    private var folders: [String: FolderState] = [:]
    private let lock = NSLock()

    public init() {}

    /// Looks at each folder once. Returns full paths of files that finished arriving since the last look.
    public func poll(folders urls: [URL]) -> [String] {
        lock.lock(); defer { lock.unlock() }
        var arrived: [String] = []
        let wanted = Set(urls.map { $0.standardizedFileURL.path })
        folders = folders.filter { wanted.contains($0.key) }
        for path in wanted.sorted() {
            let sizes = Self.sizes(in: path)
            guard var state = folders[path] else {
                folders[path] = FolderState(known: sizes)
                continue
            }
            var nextPending: [String: Int64] = [:]
            for (name, size) in sizes where state.known[name] == nil {
                if let before = state.pending[name], before == size, size > 0 {
                    state.known[name] = size
                    arrived.append(URL(fileURLWithPath: path).appendingPathComponent(name).path)
                } else {
                    nextPending[name] = size
                }
            }
            // Forget files that went away, so the same name arriving again counts again.
            state.known = state.known.filter { sizes[$0.key] != nil }
            state.pending = nextPending
            folders[path] = state
        }
        return arrived
    }

    static func sizes(in folder: String) -> [String: Int64] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder) else { return [:] }
        var out: [String: Int64] = [:]
        for n in names where !n.hasPrefix(".") {
            let full = (folder as NSString).appendingPathComponent(n)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: full, isDirectory: &isDir), !isDir.boolValue else { continue }
            out[n] = (try? fm.attributesOfItem(atPath: full)[.size] as? NSNumber)?.int64Value ?? 0
        }
        return out
    }
}

// MARK: Windows

/// Turns successive lists of an app's window titles into opened and closed events.
/// The Mac side reads the titles through Accessibility; this part is plain bookkeeping.
public final class WindowTracker: @unchecked Sendable {
    private var seen: [String: [String]] = [:]
    private let lock = NSLock()

    public init() {}

    /// The first look at an app only records its windows.
    public func update(bundleID: String, titles: [String]) -> [InputEvent] {
        lock.lock(); defer { lock.unlock() }
        guard let before = seen[bundleID] else { seen[bundleID] = titles; return [] }
        seen[bundleID] = titles
        var remaining = before
        var opened: [String] = []
        for t in titles {
            if let i = remaining.firstIndex(of: t) { remaining.remove(at: i) } else { opened.append(t) }
        }
        return opened.map { .app(kind: .windowOpened, bundleID: bundleID, windowTitle: $0) }
            + remaining.map { .app(kind: .windowClosed, bundleID: bundleID, windowTitle: $0) }
    }

    /// Call when an app quits, so its windows aren't reported closed one by one.
    public func forget(bundleID: String) { lock.lock(); seen[bundleID] = nil; lock.unlock() }
}

extension TriggerRouter {
    /// Folders that enabled file triggers watch.
    public var watchedFolders: [URL] {
        Array(Set(triggers.compactMap { t -> URL? in
            guard t.enabled, case .fileAdded(let f) = t.input else { return nil }
            return f.folderURL
        })).sorted { $0.path < $1.path }
    }

    /// Apps that enabled window triggers watch.
    public var watchedWindowApps: Set<String> {
        Set(triggers.compactMap { t -> String? in
            guard t.enabled, case .appEvent(let e) = t.input, e.kind.isWindow else { return nil }
            return e.bundleID
        })
    }
}

/// Runs the schedule clock and the file watcher on a timer and feeds the router.
/// Portable, so the CLI's `serve` gets schedules and file triggers too.
public final class EventSources: @unchecked Sendable {
    public let router: TriggerRouter
    public let clock: ScheduleClock
    public let files = FileArrivalWatcher()
    /// Called for schedule times missed while the Mac was asleep or the app was closed.
    public var onSkipped: (@Sendable (Trigger) -> Void)?
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "sonicflow.eventsources")

    public init(router: TriggerRouter, clock: ScheduleClock = ScheduleClock()) {
        self.router = router; self.clock = clock
    }

    public func start(interval: TimeInterval = 2) {
        stop()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + interval, repeating: interval)
        t.setEventHandler { [weak self] in self?.tick(now: Date()) }
        t.resume()
        timer = t
    }

    public func stop() { timer?.cancel(); timer = nil }

    /// One pass: schedules first, then folders. Public for tests.
    public func tick(now: Date) {
        let list = router.triggers
        let result = clock.tick(now: now, triggers: list)
        for id in result.due { router.handle(.schedule(triggerID: id), now: now) }
        for id in result.skipped { if let t = list.first(where: { $0.id == id }) { onSkipped?(t) } }
        for path in files.poll(folders: router.watchedFolders) { router.handle(.file(path: path), now: now) }
    }
}
