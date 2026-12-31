#if os(macOS)
import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import CoreMIDI
import IOKit.hid
import Engine

// MARK: Frontmost app and window

public enum Frontmost {
    /// The app and focused window title, for trigger scopes and deck switching.
    public static func context() -> InputContext {
        guard let app = NSWorkspace.shared.frontmostApplication else { return InputContext() }
        var title: String?
        if AXIsProcessTrusted() {
            let ax = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(ax, 0.25)
            var w: CFTypeRef?
            if AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &w) == .success, let w, CFGetTypeID(w) == AXUIElementGetTypeID() {
                var t: CFTypeRef?
                if AXUIElementCopyAttributeValue(w as! AXUIElement, kAXTitleAttribute as CFString, &t) == .success { title = t as? String }
            }
        }
        return InputContext(bundleID: AppFamily.canonical(optional: app.bundleIdentifier), windowTitle: title)
    }

    /// Whether the focused control takes typing: a text field, text area, search field or combo box,
    /// or editable web content. Asked only for single-key shortcuts, with a short timeout so a busy
    /// app can't hold up the keyboard.
    public static func isTyping() -> Bool {
        guard AXIsProcessTrusted() else { return false }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.1)
        var f: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &f) == .success, let f,
              CFGetTypeID(f) == AXUIElementGetTypeID() else { return false }
        let el = f as! AXUIElement
        AXUIElementSetMessagingTimeout(el, 0.1)
        func string(_ name: String) -> String? {
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v as? String : nil
        }
        var ancestor: CFTypeRef?
        let editable = AXUIElementCopyAttributeValue(el, "AXEditableAncestor" as CFString, &ancestor) == .success && ancestor != nil
        return TypingGuard.isTextInput(role: string(kAXRoleAttribute), subrole: string(kAXSubroleAttribute), editableAncestor: editable)
    }
}

// MARK: Keyboard shortcuts

/// A session event tap that swallows bound shortcuts and passes everything else through.
/// Needs Input Monitoring (listen) or Accessibility (filter) permission.
public final class HotkeyTap: @unchecked Sendable {
    /// Matches SyntheticInput.eventTag, so commands don't trigger themselves.
    public static let ownEventTag: Int64 = 0x5042_4159

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// Return true to swallow the key.
    public var onKey: (KeyChord) -> Bool
    /// Maps a virtual key code to a key name, such as "n" or "f5".
    public var keyName: (Int) -> String?
    public private(set) var isRunning = false

    public init(keyName: @escaping (Int) -> String?, onKey: @escaping (KeyChord) -> Bool) {
        self.keyName = keyName
        self.onKey = onKey
    }

    public func start() -> Bool {
        guard tap == nil else { return true }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<HotkeyTap>.fromOpaque(refcon).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            return me.handle(event) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: me) else { return false }
        tap = t
        source = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        isRunning = true
        return true
    }

    public func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil; source = nil; isRunning = false
    }

    private func handle(_ event: CGEvent) -> Bool {
        if event.getIntegerValueField(.eventSourceUserData) == Self.ownEventTag { return false }
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return false }
        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        guard let name = keyName(code) else { return false }
        var mods = Set<KeyChord.Modifier>()
        let f = event.flags
        if f.contains(.maskCommand) { mods.insert(.cmd) }
        if f.contains(.maskShift) { mods.insert(.shift) }
        if f.contains(.maskAlternate) { mods.insert(.opt) }
        if f.contains(.maskControl) { mods.insert(.ctrl) }
        return onKey(KeyChord(name, mods))
    }
}

// MARK: MIDI input

/// Listens to every MIDI source and reports presses. New devices are picked up when plugged in.
public final class MIDIInputMonitor: @unchecked Sendable {
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private var connected: Set<MIDIEndpointRef> = []
    public var onEvent: @Sendable (InputEvent) -> Void
    public var onDevicesChanged: @Sendable ([String]) -> Void = { _ in }

    public init(onEvent: @escaping @Sendable (InputEvent) -> Void) { self.onEvent = onEvent }

    public func start() -> Bool {
        let status = MIDIClientCreateWithBlock("\(AppInfo.displayName) input" as CFString, &client) { [weak self] note in
            if note.pointee.messageID == .msgSetupChanged { DispatchQueue.main.async { self?.connectAll() } }
        }
        guard status == 0 else { return false }
        let ok = MIDIInputPortCreateWithProtocol(client, "in" as CFString, ._1_0, &port) { [weak self] list, srcRef in
            let name = srcRef.map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
            self?.receive(list, source: name)
        }
        guard ok == 0 else { return false }
        connectAll()
        return true
    }

    public static func sourceNames() -> [String] {
        (0..<MIDIGetNumberOfSources()).compactMap { name(MIDIGetSource($0)) }
    }

    static func name(_ e: MIDIEndpointRef) -> String? {
        var cf: Unmanaged<CFString>?
        guard MIDIObjectGetStringProperty(e, kMIDIPropertyDisplayName, &cf) == 0, let s = cf?.takeRetainedValue() else { return nil }
        return s as String
    }

    func connectAll() {
        var names: [String] = []
        for i in 0..<MIDIGetNumberOfSources() {
            let src = MIDIGetSource(i)
            guard let n = Self.name(src) else { continue }
            // Skip our own virtual output so sent notes don't loop back.
            if n == AppInfo.displayName { continue }
            names.append(n)
            if connected.contains(src) { continue }
            // The connection's refCon carries the source name to the read block.
            let ref = Unmanaged.passRetained(n as CFString).toOpaque()
            if MIDIPortConnectSource(port, src, ref) == 0 { connected.insert(src) }
        }
        onDevicesChanged(names)
    }

    private func receive(_ list: UnsafePointer<MIDIEventList>, source: String?) {
        for p in list.unsafeSequence() {
            let count = Int(p.pointee.wordCount)
            let words = withUnsafeBytes(of: p.pointee.words) { Array($0.bindMemory(to: UInt32.self).prefix(count)) }
            for w in words { if let e = MIDIParser.event(umpWord: w, source: source) { onEvent(e) } }
        }
    }
}

// MARK: Stream Deck

/// Talks to Stream Decks directly over HID. The Elgato app must be closed, since only one app can own the device.
public final class StreamDeckManager: @unchecked Sendable {
    public final class Device: @unchecked Sendable, Identifiable {
        public let id: String
        public let model: StreamDeckModel
        let device: IOHIDDevice
        var tracker = StreamDeckKeyTracker()
        var dialTracker = DialPressTracker()
        var reportBuffer: UnsafeMutablePointer<UInt8>
        init(device: IOHIDDevice, model: StreamDeckModel, serial: String) {
            self.device = device; self.model = model; self.id = serial
            reportBuffer = .allocate(capacity: 1024)
        }
        deinit { reportBuffer.deallocate() }

        public func setBrightness(_ percent: Int) { if model.hasDisplay { send(feature: model.brightnessReport(percent)) } }
        public func reset() { if model.hasDisplay { send(feature: model.resetReport) } }

        /// Sends a JPEG (v2 models), already sized and rotated for the device.
        public func setImage(key: Int, jpeg: Data) {
            for r in model.imageReports(key: key, jpeg: jpeg) {
                r.withUnsafeBytes { buf in
                    _ = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(buf[0]), buf.bindMemory(to: UInt8.self).baseAddress!, buf.count)
                }
            }
        }

        /// Sends a JPEG for a part of the touch strip of a Stream Deck +, as tall as the strip.
        public func setTouchStrip(jpeg: Data, x: Int, width: Int) {
            guard let size = model.touchStripSize else { return }
            for r in model.touchStripReports(jpeg: jpeg, x: x, width: width, height: size.height) {
                r.withUnsafeBytes { buf in
                    _ = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(buf[0]), buf.bindMemory(to: UInt8.self).baseAddress!, buf.count)
                }
            }
        }

        func send(feature: Data) {
            feature.withUnsafeBytes { buf in
                _ = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(buf[0]), buf.bindMemory(to: UInt8.self).baseAddress!, buf.count)
            }
        }
    }

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    public private(set) var devices: [Device] = []
    /// Device serial and key index, zero-based, on press.
    public var onKey: (Device, Int) -> Void = { _, _ in }
    /// The same, when the key comes back up.
    public var onKeyUp: (Device, Int) -> Void = { _, _ in }
    /// Device and dial event: turns, presses (on press down only) and touch strip taps.
    public var onDial: (Device, DialEvent) -> Void = { _, _ in }
    public var onChange: ([Device]) -> Void = { _ in }

    public init() {}

    public func start() {
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: StreamDeckModel.vendorID] as CFDictionary)
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            guard let ctx else { return }
            Unmanaged<StreamDeckManager>.fromOpaque(ctx).takeUnretainedValue().attach(device)
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, device in
            guard let ctx else { return }
            Unmanaged<StreamDeckManager>.fromOpaque(ctx).takeUnretainedValue().detach(device)
        }, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    public func stop() {
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        devices = []
    }

    private func attach(_ device: IOHIDDevice) {
        guard let pid = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int,
              let model = StreamDeckModel.model(productID: pid) else { return }
        let serial = (IOHIDDeviceGetProperty(device, kIOHIDSerialNumberKey as CFString) as? String) ?? "\(pid)-\(devices.count)"
        let d = Device(device: device, model: model, serial: serial)
        devices.append(d)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(device, d.reportBuffer, 1024, { ctx, _, sender, _, _, report, length in
            guard let ctx, let sender else { return }
            let me = Unmanaged<StreamDeckManager>.fromOpaque(ctx).takeUnretainedValue()
            let dev = Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue()
            me.input(from: dev, Array(UnsafeBufferPointer(start: report, count: length)))
        }, ctx)
        onChange(devices)
    }

    private func detach(_ device: IOHIDDevice) {
        devices.removeAll { $0.device === device }
        onChange(devices)
    }

    private func input(from device: IOHIDDevice, _ report: [UInt8]) {
        guard let d = devices.first(where: { $0.device === device }), let parsed = d.model.parse(report) else { return }
        switch parsed {
        case .keys(let states):
            let keys = d.tracker.update(states)
            for k in keys.down { onKey(d, k) }
            for k in keys.up { onKeyUp(d, k) }
        case .dialTurn(let dial, let delta):
            onDial(d, .turn(dial: dial, delta: delta))
        case .dialPress(let states):
            for change in d.dialTracker.update(states) {
                switch change {
                case .down(let i): onDial(d, .press(dial: i))
                case .up(let i, let held): onDial(d, .release(dial: i, heldFor: held))
                }
            }
        case .touch(let x, _):
            onDial(d, .touch(x: x))
        case .longTouch(let x, _):
            onDial(d, .longTouch(x: x))
        case .swipe(let from, let to):
            onDial(d, .swipe(fromX: from, toX: to))
        }
    }
}

/// X-keys keypads and the X-keys foot pedal, through their data interface. Each report is the whole key state, so
/// presses come from comparing with the last. Written from P.I. Engineering's documentation; not yet tried on hardware.
public final class XKeysManager: @unchecked Sendable {
    public final class Device: @unchecked Sendable {
        public let model: XKeysModel
        let device: IOHIDDevice
        var tracker = XKeysKeyTracker()
        var reportBuffer: UnsafeMutablePointer<UInt8>
        init(device: IOHIDDevice, model: XKeysModel) {
            self.device = device; self.model = model
            reportBuffer = .allocate(capacity: 64)
        }
        deinit { reportBuffer.deallocate() }

        func send(_ report: [UInt8]) {
            report.withUnsafeBufferPointer { buf in
                // The first byte is the report ID, 0; IOHIDDeviceSetReport takes the ID and then the whole report.
                _ = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(buf[0]), buf.baseAddress!, buf.count)
            }
        }

        public func setLight(key: Int, _ light: XKeysModel.Light, secondColor: Bool = false) {
            if let r = model.backlightReport(key: key, light, secondColor: secondColor) { send(r) }
        }

        /// What the backlights show now, after the last `show`; nil until the first, so it sends every key.
        public private(set) var lights: XKeysLights?

        /// Sets the backlights, sending only the lights that changed.
        public func show(_ new: XKeysLights) {
            for r in new.reports(from: lights) { send(r) }
            lights = new
        }
    }

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    public private(set) var devices: [Device] = []
    /// A key went down: the keypad and the key's index.
    public var onKey: (Device, Int) -> Void = { _, _ in }
    /// A keypad connected or went away.
    public var onChange: ([Device]) -> Void = { _ in }
    /// A keypad in Hardware Mode, which types its own stored keys and sends SonicFlow nothing: its model name.
    public var onHardwareMode: (String) -> Void = { _ in }

    public init() {}

    public func start() {
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: XKeysModel.vendorID,
                                                kIOHIDPrimaryUsagePageKey: XKeysModel.usagePage,
                                                kIOHIDPrimaryUsageKey: XKeysModel.usage] as CFDictionary)
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            guard let ctx else { return }
            Unmanaged<XKeysManager>.fromOpaque(ctx).takeUnretainedValue().attach(device)
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, device in
            guard let ctx else { return }
            Unmanaged<XKeysManager>.fromOpaque(ctx).takeUnretainedValue().detach(device)
        }, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    public func stop() {
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        devices = []
    }

    private func attach(_ device: IOHIDDevice) {
        guard let pid = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int,
              let found = XKeysModel.model(productID: pid) else { return }
        if found.hardwareMode { onHardwareMode(found.model.name); return }
        let d = Device(device: device, model: found.model)
        devices.append(d)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(device, d.reportBuffer, 64, { ctx, _, sender, _, _, report, length in
            guard let ctx, let sender else { return }
            let me = Unmanaged<XKeysManager>.fromOpaque(ctx).takeUnretainedValue()
            let dev = Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue()
            me.input(from: dev, Array(UnsafeBufferPointer(start: report, count: length)))
        }, ctx)
        // Ask for the current state, so keys already held down aren't read as presses later.
        d.send(XKeysModel.generateDataReport)
        onChange(devices)
    }

    private func detach(_ device: IOHIDDevice) {
        devices.removeAll { $0.device === device }
        onChange(devices)
    }

    private func input(from device: IOHIDDevice, _ report: [UInt8]) {
        guard let d = devices.first(where: { $0.device === device }), let keys = d.model.pressedKeys(report) else { return }
        // Program switch 2 or 3 is the reply to Generate Data: the state now, not presses.
        let r = report.count >= 33 ? Array(report.dropFirst()) : report
        let pressed = d.tracker.update(keys).pressed
        if r.count > 1, r[1] >= 2 { return }
        for k in pressed { onKey(d, k) }
    }
}

// MARK: Button images

public enum ButtonRenderer {
    /// Draws a deck button for a Stream Deck key: color, icon and label. Icons follow the deck editor:
    /// "sf:name" is an SF Symbol, one or two characters are an emoji, anything else is an image file
    /// (relative paths are read from `iconBase`, the library folder).
    public static func image(label: String, background: String?, textColor: String?, icon: String? = nil, iconBase: URL? = nil,
                             size: Int) -> CGImage? {
        let s = CGFloat(size)
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(color(background ?? "#22252A"))
        ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
        let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ns
        let fg = NSColor(cgColor: color(textColor ?? "#F2F3F4")) ?? .white
        // A symbol on a key without a color of its own sits on a tile in the symbol's color, as in the app.
        let hue = background == nil ? icon.flatMap { $0.hasPrefix("sf:") ? SymbolHue.of($0) : nil } : nil
        if let hue, let glow = NSColor(cgColor: color(hue.top)) {
            // Its icon lights the key from within, as in the app.
            NSGradient(starting: glow.withAlphaComponent(0.34), ending: glow.withAlphaComponent(0))?
                .draw(fromCenter: CGPoint(x: s / 2, y: s * 0.7), radius: 0, toCenter: CGPoint(x: s / 2, y: s * 0.7), radius: s * 0.62, options: [])
        }
        let image = icon.flatMap { iconImage($0, base: iconBase, pointSize: s * (label.isEmpty ? 0.42 : 0.3), color: hue == nil ? fg : .white) }
        let (text, bounds) = labelText(label, size: s, underIcon: image != nil, color: fg)
        if let image {
            // Icon in the upper part, label underneath; the icon alone is centred.
            var box = label.isEmpty ? s * 0.5 : s * 0.38
            var bottom = label.isEmpty ? (s - box) / 2 : s * 0.52
            if let hue {
                let side = label.isEmpty ? s * 0.62 : s * 0.42
                let tile = CGRect(x: (s - side) / 2, y: label.isEmpty ? (s - side) / 2 : s * 0.5, width: side, height: side)
                if let top = NSColor(cgColor: color(hue.top)), let low = NSColor(cgColor: color(hue.bottom)) {
                    NSGradient(starting: low, ending: top)?.draw(in: NSBezierPath(roundedRect: tile, xRadius: side * 0.28, yRadius: side * 0.28), angle: 90)
                }
                box = side * 0.6
                bottom = tile.midY - box / 2
            }
            let fit = min(box / max(image.size.width, 1), box / max(image.size.height, 1))
            let w = image.size.width * fit, h = image.size.height * fit
            let top = hue != nil || label.isEmpty ? bottom + (box - h) / 2 : bottom
            image.draw(in: CGRect(x: (s - w) / 2, y: top, width: w, height: h))
            if !label.isEmpty {
                // In the middle of the room under the icon, whether it's one line or three.
                // It stays clear of the light that runs round the key.
                let room = CGRect(x: s * 0.09, y: s * 0.1, width: s * 0.82, height: labelRoom(s))
                let h = min(bounds.height, room.height)
                text.draw(with: CGRect(x: room.minX, y: room.midY - h / 2, width: room.width, height: h), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            }
        } else {
            text.draw(with: CGRect(x: s * 0.09, y: (s - bounds.height) / 2, width: s * 0.82, height: bounds.height), options: [.usesLineFragmentOrigin])
        }
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    /// How tall a label under an icon can be before its end is cut off.
    static func labelRoom(_ s: CGFloat) -> CGFloat { s * 0.385 }

    /// A key's label in the size it's drawn in, and the space it takes.
    static func labelText(_ label: String, size s: CGFloat, underIcon: Bool, color: NSColor = .white) -> (NSAttributedString, CGRect) {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byWordWrapping
        func text(_ part: CGFloat) -> (NSAttributedString, CGRect) {
            let t = NSAttributedString(string: label, attributes: [
                .font: NSFont.systemFont(ofSize: s * part, weight: .semibold), .foregroundColor: color, .paragraphStyle: para,
            ])
            return (t, t.boundingRect(with: CGSize(width: s * 0.82, height: s), options: [.usesLineFragmentOrigin]))
        }
        let full = text(underIcon ? 0.14 : 0.17)
        // Three lines or more under an icon: smaller, so the end isn't cut off. Line heights are whole pixels, so at 0.105
        // three lines were too tall for `labelRoom` on 96-pixel keys (Stream Deck XL and Neo).
        return underIcon && full.1.height > s * 0.37 ? text(0.1) : full
    }

    /// An SF Symbol (`sf:mic.fill`) as a square PNG for phones: black in the alpha channel, so the page can use
    /// it as a mask and draw it in the key's text color. Nil if macOS has no symbol by that name.
    public static func symbolPNG(_ name: String, size: Int = 96) -> Data? {
        guard name.hasPrefix("sf:"),
              let image = iconImage(name, base: nil, pointSize: CGFloat(size) * 0.6, color: .black),
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let s = image.size, side = CGFloat(size)
        let scale = min(side * 0.8 / max(s.width, 1), side * 0.8 / max(s.height, 1))
        let w = s.width * scale, h = s.height * scale
        image.draw(in: NSRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    static func iconImage(_ name: String, base: URL?, pointSize: CGFloat, color: NSColor) -> NSImage? {
        if name.hasPrefix("sf:") {
            let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold).applying(.init(paletteColors: [color]))
            return NSImage(systemSymbolName: SFSymbols.drawn(String(name.dropFirst(3))), accessibilityDescription: nil)?.withSymbolConfiguration(config)
        }
        if name.count <= 2 {
            let str = NSAttributedString(string: name, attributes: [.font: NSFont.systemFont(ofSize: pointSize)])
            let size = str.size()
            guard size.width > 0 else { return nil }
            let img = NSImage(size: size)
            img.lockFocus(); str.draw(at: .zero); img.unlockFocus()
            return img
        }
        let path = name.hasPrefix("/") ? name : (base?.appendingPathComponent(name).path ?? name)
        return NSImage(contentsOfFile: path)
    }

    /// Draws the touch strip of a Stream Deck +: one panel per dial with its label, divided by thin lines.
    /// With more than one page of dials, dots along the bottom show which page this is.
    public static func touchStripImage(dials: [DeckDial?], width: Int, height: Int, page: Int = 0, pages: Int = 1) -> CGImage? {
        guard !dials.isEmpty, let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let w = CGFloat(width) / CGFloat(dials.count), h = CGFloat(height)
        ctx.setFillColor(color("#141517"))
        ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: h))
        let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ns
        for (i, dial) in dials.enumerated() {
            let rect = CGRect(x: CGFloat(i) * w, y: 0, width: w, height: h)
            if let c = dial?.color { ctx.setFillColor(color(c)); ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 4, dy: 4), cornerWidth: 14, cornerHeight: 14, transform: nil)); ctx.fillPath() }
            if i > 0 { ctx.setFillColor(color("#33373D")); ctx.fill(CGRect(x: rect.minX, y: 10, width: 1, height: h - 20)) }
            let para = NSMutableParagraphStyle(); para.alignment = .center
            let text = NSAttributedString(string: dial?.label ?? "", attributes: [
                .font: NSFont.systemFont(ofSize: 20, weight: .semibold), .foregroundColor: NSColor.white, .paragraphStyle: para])
            let tb = text.boundingRect(with: CGSize(width: w - 16, height: h), options: [.usesLineFragmentOrigin])
            text.draw(with: CGRect(x: rect.minX + 8, y: (h - tb.height) / 2, width: w - 16, height: tb.height), options: [.usesLineFragmentOrigin])
        }
        if pages > 1 {
            let dot: CGFloat = 6, gap: CGFloat = 8
            let total = CGFloat(pages) * dot + CGFloat(pages - 1) * gap
            for i in 0..<pages {
                ctx.setFillColor(color(i == page ? "#FFFFFF" : "#55595F"))
                ctx.fillEllipse(in: CGRect(x: (CGFloat(width) - total) / 2 + CGFloat(i) * (dot + gap), y: 6, width: dot, height: dot))
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    static func color(_ hex: String) -> CGColor {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s.prefix(6), radix: 16) ?? 0x22252A
        return CGColor(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
#endif
