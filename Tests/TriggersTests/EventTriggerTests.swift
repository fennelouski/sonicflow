import XCTest
@testable import Triggers
import Engine

final class EventTriggerTests: XCTestCase {
    var utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    func date(_ s: String) -> Date {
        let f = ISO8601DateFormatter()
        return f.date(from: s)!
    }

    // MARK: Schedule

    func testScheduleParsingAndDisplay() {
        XCTAssertEqual(Schedule(parsing: "02:00")?.display, "Every day at 02:00")
        XCTAssertEqual(Schedule(parsing: "every day at 2:05")?.display, "Every day at 02:05")
        XCTAssertEqual(Schedule(parsing: "weekdays 9:30")?.display, "Weekdays at 09:30")
        XCTAssertEqual(Schedule(parsing: "weekends 10:00")?.display, "Weekends at 10:00")
        XCTAssertEqual(Schedule(parsing: "mon,thu 21:00")?.display, "Mon, Thu at 21:00")
        XCTAssertEqual(Schedule(parsing: "2026-12-24 03:00")?.display, "Once on 2026-12-24 at 03:00")
        XCTAssertNil(Schedule(parsing: "25:00"))
        XCTAssertNil(Schedule(parsing: "someday 02:00"))
        XCTAssertNil(Schedule(parsing: ""))
        for text in ["every day 02:00", "weekdays 09:30", "mon,thu 21:00", "2026-12-24 03:00"] {
            XCTAssertEqual(Schedule(parsing: text)?.text, text)
        }
    }

    func testNextFire() {
        let daily = Schedule(hour: 2, minute: 0)
        XCTAssertEqual(daily.nextFire(after: date("2026-12-13T01:00:00Z"), calendar: utc), date("2026-12-13T02:00:00Z"))
        XCTAssertEqual(daily.nextFire(after: date("2026-12-13T02:00:00Z"), calendar: utc), date("2026-12-14T02:00:00Z"))
        // 13 Dec 2026 is a Sunday. Weekdays skip to Monday.
        let weekdays = Schedule(parsing: "weekdays 02:00")!
        XCTAssertEqual(weekdays.nextFire(after: date("2026-12-12T03:00:00Z"), calendar: utc), date("2026-12-14T02:00:00Z"))
        let once = Schedule(parsing: "2026-12-24 03:00")!
        XCTAssertEqual(once.nextFire(after: date("2026-12-13T00:00:00Z"), calendar: utc), date("2026-12-24T03:00:00Z"))
        XCTAssertNil(once.nextFire(after: date("2026-12-25T00:00:00Z"), calendar: utc))
    }

    func testClockFiresDueAndSkipsLongMissed() {
        let t = Trigger(id: "nightly", input: .schedule(Schedule(hour: 2, minute: 0)), commandID: "bounce")
        let clock = ScheduleClock(start: date("2026-12-13T01:59:00Z"), catchUp: 15 * 60, calendar: utc)
        XCTAssertEqual(clock.tick(now: date("2026-12-13T01:59:30Z"), triggers: [t]).due, [])
        XCTAssertEqual(clock.tick(now: date("2026-12-13T02:00:10Z"), triggers: [t]).due, ["nightly"])
        // Doesn't fire twice for the same time.
        XCTAssertEqual(clock.tick(now: date("2026-12-13T02:00:40Z"), triggers: [t]).due, [])
        // Asleep from before 02:00 until 09:00 the next day: skipped, not run late.
        let late = clock.tick(now: date("2026-12-14T09:00:00Z"), triggers: [t])
        XCTAssertEqual(late.due, [])
        XCTAssertEqual(late.skipped, ["nightly"])
        var off = t; off.enabled = false
        XCTAssertEqual(clock.tick(now: date("2026-12-15T02:00:05Z"), triggers: [off]).due, [])
    }

    // MARK: Files

    func testFileArrivesOnceItStopsGrowing() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sf-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data("old".utf8).write(to: dir.appendingPathComponent("old.wav"))
        let w = FileArrivalWatcher()
        XCTAssertEqual(w.poll(folders: [dir]), [], "files already there don't count")
        let mix = dir.appendingPathComponent("Mix v2.wav")
        try Data(count: 10).write(to: mix)
        XCTAssertEqual(w.poll(folders: [dir]), [], "first sighting waits for the size to settle")
        try Data(count: 20).write(to: mix)
        XCTAssertEqual(w.poll(folders: [dir]), [], "still growing")
        XCTAssertEqual(w.poll(folders: [dir]), [mix.standardizedFileURL.path])
        XCTAssertEqual(w.poll(folders: [dir]), [], "reported once")
    }

    func testFileInputMatching() {
        let f = FileArrivalInput(folder: "/tmp/Bounces", pattern: "*.wav")
        XCTAssertTrue(f.matches(path: "/tmp/Bounces/Song.wav"))
        XCTAssertTrue(f.matches(path: "/tmp/Bounces/SONG.WAV"))
        XCTAssertFalse(f.matches(path: "/tmp/Bounces/Song.mp3"))
        XCTAssertFalse(f.matches(path: "/tmp/Bounces/sub/Song.wav"))
        XCTAssertEqual(f.display, "New *.wav in Bounces")
    }

    // MARK: Windows and apps

    func testWindowTracker() {
        let w = WindowTracker()
        XCTAssertEqual(w.update(bundleID: "com.avid.ProTools", titles: ["Edit: Song"]), [])
        let events = w.update(bundleID: "com.avid.ProTools", titles: ["Edit: Song", "Bounce Mix"])
        XCTAssertEqual(events, [.app(kind: .windowOpened, bundleID: "com.avid.ProTools", windowTitle: "Bounce Mix")])
        XCTAssertEqual(w.update(bundleID: "com.avid.ProTools", titles: ["Edit: Song"]),
                       [.app(kind: .windowClosed, bundleID: "com.avid.ProTools", windowTitle: "Bounce Mix")])
    }

    func testRouterFiresEveryMatchingEventTriggerAndIgnoresScope() {
        let launch1 = Trigger(id: "a", input: .appEvent(AppEventInput(kind: .launched, bundleID: "com.avid.ProTools")), commandID: "one")
        let launch2 = Trigger(id: "b", input: .appEvent(AppEventInput(kind: .launched, bundleID: "com.avid.ProTools")), commandID: "two",
                              scope: .app(bundleID: "com.other"))
        let window = Trigger(id: "c", input: .appEvent(AppEventInput(kind: .windowOpened, bundleID: "com.avid.ProTools", titlePattern: "Bounce*")), commandID: "three")
        let sched = Trigger(id: "d", input: .schedule(Schedule()), commandID: "four")
        let fired = Locked<[String]>([])
        let router = TriggerRouter(fire: { t, _ in fired.mutate { $0.append(t.commandID) } })
        router.triggers = [launch1, launch2, window, sched]
        XCTAssertTrue(router.handle(.app(kind: .launched, bundleID: "com.avid.ProTools", windowTitle: nil)))
        XCTAssertEqual(fired.value.sorted(), ["one", "two"])
        XCTAssertFalse(router.handle(.app(kind: .windowOpened, bundleID: "com.avid.ProTools", windowTitle: "Edit: Song")))
        XCTAssertTrue(router.handle(.app(kind: .windowOpened, bundleID: "com.avid.ProTools", windowTitle: "Bounce Mix")))
        XCTAssertTrue(router.handle(.schedule(triggerID: "d")))
        XCTAssertFalse(router.handle(.schedule(triggerID: "a")), "a schedule event only fires its own schedule trigger")
        XCTAssertEqual(fired.value.count, 4)
    }

    // MARK: Wake and devices

    func testDeviceTrackerReportsChangesAfterTheFirstList() {
        let t = DeviceChangeTracker()
        XCTAssertEqual(t.update(.midi, names: ["nanoKONTROL2"]), [], "what's there at launch doesn't count")
        XCTAssertEqual(t.update(.midi, names: ["nanoKONTROL2", "Faderport"]), [.system(kind: .deviceConnected, device: .midi, name: "Faderport")])
        XCTAssertEqual(t.update(.midi, names: ["Faderport"]), [.system(kind: .deviceDisconnected, device: .midi, name: "nanoKONTROL2")])
        XCTAssertEqual(t.update(.streamDeck, names: []), [])
        XCTAssertEqual(t.update(.streamDeck, names: ["Stream Deck XL", "Stream Deck XL"]).count, 2, "two of one model count twice")
        XCTAssertEqual(t.update(.streamDeck, names: ["Stream Deck XL"]), [.system(kind: .deviceDisconnected, device: .streamDeck, name: "Stream Deck XL")])
    }

    func testTwoStreamDecksOfOneModelAreToldApartBySerial() {
        let t = DeviceChangeTracker()
        XCTAssertEqual(t.update(.streamDeck, devices: [(name: "Stream Deck XL", serial: "A1")]), [])
        let both = t.update(.streamDeck, devices: [(name: "Stream Deck XL", serial: "A1"), (name: "Stream Deck XL", serial: "B2")])
        XCTAssertEqual(both, [.system(kind: .deviceConnected, device: .streamDeck, name: "Stream Deck XL", serial: "B2")])
        let left = SystemEventInput(kind: .deviceConnected, device: .streamDeck, namePattern: "B2")
        XCTAssertTrue(left.matches(kind: .deviceConnected, device: .streamDeck, name: "Stream Deck XL", serial: "B2"))
        XCTAssertFalse(left.matches(kind: .deviceConnected, device: .streamDeck, name: "Stream Deck XL", serial: "A1"))
        XCTAssertEqual(t.update(.streamDeck, devices: [(name: "Stream Deck XL", serial: "B2")]),
                       [.system(kind: .deviceDisconnected, device: .streamDeck, name: "Stream Deck XL", serial: "A1")])
    }

    func testSystemTriggersMatchKindDeviceAndName() {
        let wake = Trigger(id: "w", input: .system(SystemEventInput(kind: .wake)), commandID: "wake")
        let anyDeck = Trigger(id: "d", input: .system(SystemEventInput(kind: .deviceConnected, device: .streamDeck)), commandID: "deck")
        let xl = Trigger(id: "x", input: .system(SystemEventInput(kind: .deviceConnected, device: .any, namePattern: "*XL")), commandID: "xl")
        let gone = Trigger(id: "g", input: .system(SystemEventInput(kind: .deviceDisconnected, device: .phone)), commandID: "gone")
        let fired = Locked<[String]>([])
        let router = TriggerRouter(fire: { t, _ in fired.mutate { $0.append(t.commandID) } })
        router.triggers = [wake, anyDeck, xl, gone]
        XCTAssertTrue(router.handle(.system(kind: .wake, device: nil, name: nil)))
        XCTAssertTrue(router.handle(.system(kind: .deviceConnected, device: .streamDeck, name: "Stream Deck XL")))
        XCTAssertTrue(router.handle(.system(kind: .deviceConnected, device: .streamDeck, name: "Stream Deck Mini")))
        XCTAssertFalse(router.handle(.system(kind: .deviceConnected, device: .phone, name: "iPad")))
        XCTAssertTrue(router.handle(.system(kind: .deviceDisconnected, device: .phone, name: "iPad")))
        XCTAssertEqual(fired.value, ["wake", "deck", "xl", "deck", "gone"])
        XCTAssertEqual(SystemEventInput(kind: .wake).display, "This Mac wakes")
        XCTAssertEqual(SystemEventInput(kind: .deviceConnected, device: .streamDeck).display, "Stream Deck connects")
        XCTAssertEqual(SystemEventInput(kind: .deviceDisconnected, device: .midi, namePattern: "nano*").display, "MIDI \"nano*\" disconnects")
        XCTAssertTrue(TriggerInput.system(SystemEventInput(kind: .wake)).isEvent)
    }

    func testKeypadConnectsByModelName() {
        let xk24 = Trigger(id: "k", input: .system(SystemEventInput(kind: .deviceConnected, device: .keypad, namePattern: "*XK-24")), commandID: "pt-layout")
        let fired = Locked<[String]>([])
        let router = TriggerRouter(fire: { t, _ in fired.mutate { $0.append(t.commandID) } })
        router.triggers = [xk24]
        let tracker = DeviceChangeTracker()
        XCTAssertEqual(tracker.update(.keypad, names: ["X-keys XK-24"]).count, 0, "what was there at launch doesn't count")
        XCTAssertEqual(tracker.update(.keypad, names: []).count, 1)
        for e in tracker.update(.keypad, names: ["X-keys XK-24", "X-keys foot pedal"]) { router.handle(e) }
        XCTAssertEqual(fired.value, ["pt-layout"], "the pedal is another model")
        XCTAssertEqual(SystemEventInput(kind: .deviceConnected, device: .keypad).display, "X-keys connects")
    }

    func testEventsDontFeedLearnModeOrMatchInputs() {
        let key = Trigger(input: .hotkey(KeyChord(parsing: "ctrl+1")!), commandID: "k")
        let router = TriggerRouter(fire: { _, _ in })
        router.triggers = [key]
        let learned = Locked<Int>(0)
        router.learn { _ in learned.mutate { $0 += 1 } }
        router.handle(.app(kind: .activated, bundleID: "com.apple.finder", windowTitle: nil))
        XCTAssertTrue(router.isLearning)
        XCTAssertEqual(learned.value, 0)
    }

    func testEventSourcesTick() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sf-src-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let fired = Locked<[String]>([])
        let router = TriggerRouter(fire: { t, _ in fired.mutate { $0.append(t.commandID) } })
        router.triggers = [
            Trigger(id: "s", input: .schedule(Schedule(hour: 2, minute: 0)), commandID: "nightly"),
            Trigger(id: "f", input: .fileAdded(FileArrivalInput(folder: dir.path, pattern: "*.wav")), commandID: "file"),
        ]
        let sources = EventSources(router: router, clock: ScheduleClock(start: date("2026-12-13T01:59:00Z"), calendar: utc))
        sources.tick(now: date("2026-12-13T01:59:30Z"))
        try Data(count: 5).write(to: dir.appendingPathComponent("a.wav"))
        try Data(count: 5).write(to: dir.appendingPathComponent("a.txt"))
        sources.tick(now: date("2026-12-13T02:00:01Z"))
        sources.tick(now: date("2026-12-13T02:00:03Z"))
        XCTAssertEqual(fired.value, ["nightly", "file"])
    }

    func testCodableRoundTrip() throws {
        let list = [
            Trigger(input: .appEvent(AppEventInput(kind: .windowOpened, bundleID: "com.apple.logic10", titlePattern: "Bounce*")), commandID: "x"),
            Trigger(input: .fileAdded(FileArrivalInput(folder: "~/Music/Bounces", pattern: "*.wav")), commandID: "y"),
            Trigger(input: .schedule(Schedule(parsing: "weekdays 09:30")!), commandID: "z"),
        ]
        let data = try JSONEncoder().encode(list)
        XCTAssertEqual(try JSONDecoder().decode([Trigger].self, from: data), list)
        XCTAssertEqual(list.map { $0.input.kindName }, ["App", "File", "Schedule"])
        XCTAssertTrue(list.allSatisfy { $0.input.isEvent })
    }
}

final class Locked<T>: @unchecked Sendable {
    private var v: T
    private let lock = NSLock()
    init(_ v: T) { self.v = v }
    var value: T { lock.lock(); defer { lock.unlock() }; return v }
    func mutate(_ f: (inout T) -> Void) { lock.lock(); f(&v); lock.unlock() }
}
