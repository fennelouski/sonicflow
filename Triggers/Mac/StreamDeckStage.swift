#if os(macOS)
import AppKit
import Engine

/// What each connected Stream Deck shows, key by key, and how it moves: presses, running commands, how they ended,
/// and new decks coming in. Dials on a Stream Deck + answer on their part of the touch strip.
/// Used from the main thread, as `AppModel` is.
public final class StreamDeckStage {
    /// What a key shows. Equal contents aren't drawn again.
    public struct Content: Hashable, Sendable {
        public var label = "", icon: String?, background: String?, textColor: String?
        /// The command whose runs show on this key.
        public var commandID: String?
        public init(label: String = "", icon: String? = nil, background: String? = nil, textColor: String? = nil, commandID: String? = nil) {
            self.label = label; self.icon = icon; self.background = background; self.textColor = textColor; self.commandID = commandID
        }
        public static let empty = Content(background: "#000000")
    }

    /// One key, or one dial's part of the touch strip.
    private struct Spot {
        var content: AnyHashable?
        var commands: Set<String> = []
        var place = MarkPlace.corner
        var picture: CGImage?
        /// Counts pictures, to tell what was last sent.
        var version = 0
        var motion: KeyMotion
        var moving = false
        var sent: Sent?
    }
    private struct Sent: Equatable { var version: Int; var frame: KeyFrame }
    /// Only the main thread changes it; its queue only reads `device`.
    private final class Screen: @unchecked Sendable {
        let device: StreamDeckManager.Device
        /// All pictures go out here, one at a time, so slow USB never holds up the app.
        let queue: DispatchQueue
        var spots: [Int: Spot] = [:]
        var scene: String?
        var pressed: Int?
        var busy = false
        init(_ device: StreamDeckManager.Device) {
            self.device = device
            queue = DispatchQueue(label: "Stream Deck \(device.id)", qos: .userInteractive)
        }
    }

    private var screens: [String: Screen] = [:]
    private var running: Set<String> = []
    private var timer: Timer?
    private static let fps = 24.0
    /// Dials' spots, numbered after any key.
    private static let dial = 1000

    public init() {}

    private var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // MARK: What it shows

    /// Forgets Stream Decks that were unplugged. One plugged in again starts empty, as its keys do.
    public func connected(_ devices: [StreamDeckManager.Device]) {
        for (id, s) in screens where !devices.contains(where: { $0 === s.device }) { screens[id] = nil }
    }

    /// Shows these keys. When `scene` differs from the last, as with another deck or page, they come in from the
    /// key that was pressed; otherwise only what changed is drawn again.
    public func show(_ keys: [Content], scene: String, iconBase: URL?, on device: StreamDeckManager.Device) {
        let screen = screen(device), size = device.model.imageSize, now = Date()
        let isNew = screen.scene != nil && screen.scene != scene
        for (i, content) in keys.enumerated() {
            var spot = screen.spots[i] ?? Spot(motion: KeyMotion(calm: calm))
            if spot.content != AnyHashable(content) {
                spot.picture = ButtonRenderer.image(label: content.label, background: content.background, textColor: content.textColor,
                                                    icon: content.icon, iconBase: iconBase, size: size)
                spot.content = AnyHashable(content); spot.version += 1
                spot.place = content.label.isEmpty ? .middle : content.icon == nil ? .corner : .icon
            }
            spot.commands = content.commandID.map { [CommandRef($0).commandID] } ?? []
            if isNew { spot.motion.arrive(at: now, delay: KeyMotion.delay(for: i, from: screen.pressed, columns: device.model.columns)); spot.moving = true }
            if (isNew || spot.sent == nil), !spot.commands.isDisjoint(with: running) { spot.motion.start(at: now); spot.moving = true }
            screen.spots[i] = spot
        }
        screen.scene = scene
        if isNew { screen.pressed = nil }
        draw()
    }

    /// Shows the touch strip, one part for each dial.
    public func showStrip(dials: [DeckDial?], page: Int, pages: Int, on device: StreamDeckManager.Device) {
        guard let size = device.model.touchStripSize, !dials.isEmpty else { return }
        let screen = screen(device), now = Date()
        struct Look: Hashable { var dials: [DeckDial?], page: Int, pages: Int }
        let look = AnyHashable(Look(dials: dials, page: page, pages: pages))
        let isNew = screen.spots[Self.dial]?.content != look
        let strip = isNew ? ButtonRenderer.touchStripImage(dials: dials, width: size.width, height: size.height, page: page, pages: pages) : nil
        let w = size.width / dials.count
        for (i, dial) in dials.enumerated() {
            var spot = screen.spots[Self.dial + i] ?? Spot(motion: KeyMotion(calm: calm))
            if isNew {
                spot.picture = strip?.cropping(to: CGRect(x: i * w, y: 0, width: w, height: size.height))
                spot.content = look; spot.version += 1
                if spot.version > 1 { spot.motion.arrive(at: now, delay: Double(i) * 0.03); spot.moving = true }
            }
            spot.commands = Set([dial?.left, dial?.right, dial?.press, dial?.hold, dial?.touch].compactMap { $0.map { CommandRef($0).commandID } })
            screen.spots[Self.dial + i] = spot
        }
        draw()
    }

    // MARK: What happens

    public func press(_ key: Int, on device: StreamDeckManager.Device) {
        screens[device.id]?.pressed = key
        change(device, key) { $0.press(at: $1) }
    }
    public func release(_ key: Int, on device: StreamDeckManager.Device) { change(device, key) { $0.release(at: $1) } }

    /// Answers a dial or the strip on that dial's part of the strip.
    public func answer(_ event: DialEvent, on device: StreamDeckManager.Device) {
        switch event {
        case .turn(let i, let delta): change(device, Self.dial + i) { $0.nudge(delta < 0 ? -1 : 1, at: $1) }
        case .press(let i): change(device, Self.dial + i) { $0.press(at: $1) }
        case .release(let i, _): change(device, Self.dial + i) { $0.release(at: $1) }
        case .touch(let x), .longTouch(let x):
            guard let size = device.model.touchStripSize, device.model.dials > 0 else { return }
            let i = min(device.model.dials - 1, max(0, x * device.model.dials / size.width))
            change(device, Self.dial + i) { $0.press(at: $1); $0.release(at: $1) }
        case .swipe: break // The new page comes in.
        }
    }

    /// A command started, whatever started it: its keys show that it's running.
    public func started(_ commandID: String) {
        running.insert(commandID)
        each(commandID) { $0.start(at: $1) }
    }
    public func ended(_ commandID: String, _ how: KeyFrame.Mark) {
        running.remove(commandID)
        each(commandID) { $0.end(how, at: $1) }
    }

    // MARK: Drawing

    private func screen(_ device: StreamDeckManager.Device) -> Screen {
        if let s = screens[device.id], s.device === device { return s }
        let s = Screen(device)
        screens[device.id] = s
        return s
    }

    private func change(_ device: StreamDeckManager.Device, _ spot: Int, _ body: (inout KeyMotion, Date) -> Void) {
        guard let screen = screens[device.id], screen.spots[spot] != nil else { return }
        screen.spots[spot]!.motion.calm = calm
        body(&screen.spots[spot]!.motion, Date())
        screen.spots[spot]!.moving = true
        draw()
    }

    private func each(_ commandID: String, _ body: (inout KeyMotion, Date) -> Void) {
        let now = Date()
        for screen in screens.values {
            for i in screen.spots.keys where screen.spots[i]!.commands.contains(commandID) {
                screen.spots[i]!.motion.calm = calm
                body(&screen.spots[i]!.motion, now)
                screen.spots[i]!.moving = true
            }
        }
        draw()
    }

    /// Sends every spot that looks different now. A Stream Deck still busy with the last pictures is left for the next
    /// round, so a slow one drops pictures and never falls behind.
    private func draw() {
        let now = Date()
        var again = false
        for screen in screens.values {
            if screen.busy { again = true; continue }
            var out: [(spot: Int, picture: CGImage, frame: KeyFrame, place: MarkPlace)] = []
            for (i, spot) in screen.spots {
                guard let picture = spot.picture else { continue }
                let over = !spot.moving || spot.motion.isOver(at: now)
                // A held key is over too, but stays down.
                var frame = spot.moving ? spot.motion.frame(at: now) : spot.sent?.frame ?? .still
                if over, abs(frame.scale - 1) < 0.02 { frame = .still }
                let sent = Sent(version: spot.version, frame: frame)
                if spot.sent != sent { out.append((i, picture, frame, spot.place)); screen.spots[i]!.sent = sent }
                if over { screen.spots[i]!.moving = false } else { again = true }
            }
            guard !out.isEmpty else { continue }
            screen.busy = true
            let device = screen.device, pictures = out.sorted { $0.spot < $1.spot }
            screen.queue.async {
                for o in pictures {
                    guard let jpeg = ButtonRenderer.jpeg(o.picture, frame: o.frame, mark: o.place, rotate180: o.spot < Self.dial && device.model.rotate180) else { continue }
                    if o.spot < Self.dial { device.setImage(key: o.spot, jpeg: jpeg) }
                    else { device.setTouchStrip(jpeg: jpeg, x: (o.spot - Self.dial) * o.picture.width, width: o.picture.width) }
                }
                DispatchQueue.main.async { screen.busy = false }
            }
        }
        if again {
            guard timer == nil else { return }
            let t = Timer(timeInterval: 1 / Self.fps, repeats: true) { [weak self] _ in self?.draw() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else {
            timer?.invalidate(); timer = nil
        }
    }
}

/// Where the mark for how a command ended goes, so a key's label can still be read.
public enum MarkPlace: Sendable {
    /// Over the icon, above the label.
    case icon
    /// The top right corner, on a key with only a label and on the touch strip.
    case corner
    case middle
}

extension ButtonRenderer {
    /// A key's picture as it looks at one moment, as a JPEG turned the way the device wants it.
    public nonisolated static func jpeg(_ picture: CGImage, frame f: KeyFrame, mark place: MarkPlace = .middle, rotate180: Bool) -> Data? {
        guard f != .still || rotate180 else { return jpeg(picture) }
        let w = CGFloat(picture.width), h = CGFloat(picture.height), side = min(w, h)
        guard let ctx = CGContext(data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        if rotate180 { ctx.translateBy(x: w, y: h); ctx.rotate(by: .pi) }
        let all = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1)); ctx.fill(all)

        ctx.saveGState()
        ctx.translateBy(x: w / 2 + f.shift * w, y: h / 2); ctx.scaleBy(x: f.scale, y: f.scale); ctx.translateBy(x: -w / 2, y: -h / 2)
        if f.scale < 0.995 || f.shift != 0 {
            ctx.addPath(CGPath(roundedRect: all, cornerWidth: side * 0.16, cornerHeight: side * 0.16, transform: nil)); ctx.clip()
        }
        ctx.setAlpha(f.opacity); ctx.draw(picture, in: all); ctx.setAlpha(1)
        if f.light > 0 { ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: f.light)); ctx.fill(all) }
        ctx.restoreGState()

        if f.ring > 0 {
            let line = side * 0.05, r = side * 0.16, box = all.insetBy(dx: line * 0.8, dy: line * 0.8)
            let around = 2 * (box.width + box.height) - 8 * r + 2 * .pi * r
            ctx.addPath(CGPath(roundedRect: box, cornerWidth: r, cornerHeight: r, transform: nil))
            // A dark track under the light, so amber shows on an amber key too.
            ctx.setLineWidth(line * 1.6); ctx.setLineCap(.round)
            ctx.setStrokeColor(tone("#10171D", f.ring * 0.75)); ctx.strokePath()
            ctx.setLineWidth(line)
            ctx.addPath(CGPath(roundedRect: box, cornerWidth: r, cornerHeight: r, transform: nil))
            // The path runs against the clock, so the light's place is counted back.
            ctx.setLineDash(phase: around * f.turn, lengths: [around * 0.3, around * 0.7])
            ctx.setStrokeColor(tone("#F2A93B", f.ring)); ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
        }

        if let mark = f.mark, f.markOpacity > 0 {
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.2 * f.markOpacity)); ctx.fill(all)
            let size, x, y: CGFloat
            switch place {
            case .icon: (size, x, y) = (0.23, w / 2, h * 0.71)
            case .corner: (size, x, y) = (0.15, w - side * 0.2, h - side * 0.2)
            case .middle: (size, x, y) = (0.32, w / 2, h / 2)
            }
            let r = side * size * f.markScale, u = r * 0.42
            ctx.translateBy(x: x + f.shift * w, y: y)
            // A dark rim, so the mark stands off a key of any color.
            ctx.setFillColor(tone("#10171D", f.markOpacity)); ctx.fillEllipse(in: CGRect(x: -r * 1.14, y: -r * 1.14, width: 2.28 * r, height: 2.28 * r))
            ctx.setFillColor(tone(mark.color, f.markOpacity)); ctx.fillEllipse(in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
            let ink = tone("#10171D", f.markOpacity)
            ctx.setStrokeColor(ink); ctx.setFillColor(ink)
            ctx.setLineWidth(r * 0.24); ctx.setLineCap(.round); ctx.setLineJoin(.round)
            switch mark {
            case .done: ctx.addLines(between: [CGPoint(x: -u, y: 0), CGPoint(x: -u * 0.25, y: -u * 0.8), CGPoint(x: u * 1.05, y: u * 0.8)]); ctx.strokePath()
            case .failed:
                ctx.strokeLineSegments(between: [CGPoint(x: -u * 0.8, y: -u * 0.8), CGPoint(x: u * 0.8, y: u * 0.8), CGPoint(x: -u * 0.8, y: u * 0.8), CGPoint(x: u * 0.8, y: -u * 0.8)])
            case .warned:
                ctx.strokeLineSegments(between: [CGPoint(x: 0, y: u * 1.1), CGPoint(x: 0, y: -u * 0.1), CGPoint(x: 0, y: -u * 1.05), CGPoint(x: 0, y: -u * 1.05)])
            case .stopped: ctx.fill(CGRect(x: -u * 0.75, y: -u * 0.75, width: u * 1.5, height: u * 1.5))
            }
        }
        return ctx.makeImage().flatMap(jpeg)
    }

    nonisolated static func jpeg(_ image: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.9])
    }

    private nonisolated static func tone(_ hex: String, _ alpha: Double) -> CGColor {
        color(hex).copy(alpha: alpha) ?? color(hex)
    }
}

private extension KeyFrame.Mark {
    var color: String {
        switch self {
        case .done: "#4FD1B5"
        case .warned: "#F2A93B"
        case .failed: "#FF7A6B"
        case .stopped: "#A4B1BC"
        }
    }
}
#endif
