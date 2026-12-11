import Foundation
import Engine
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Receives OSC messages over UDP. Bundles are unpacked into their messages.
public final class OSCListener: @unchecked Sendable {
    public let port: UInt16
    public private(set) var boundPort: UInt16 = 0
    private var fd: Int32 = -1
    private var running = false
    private let onMessage: @Sendable (OSCMessage, String) -> Void

    /// `onMessage` gets each message and the sender's address. Called on the listener's thread.
    public init(port: UInt16, onMessage: @escaping @Sendable (OSCMessage, String) -> Void) {
        self.port = port
        self.onMessage = onMessage
    }

    public func start(bindAddress: String = "0.0.0.0") throws {
        #if canImport(Glibc)
        fd = socket(AF_INET, Int32(SOCK_DGRAM.rawValue), 0)
        #else
        fd = socket(AF_INET, SOCK_DGRAM, 0)
        #endif
        guard fd >= 0 else { throw AutomationError.actionFailed("Couldn't open a UDP socket for OSC.") }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        // Wake up regularly so stop() takes effect.
        var tv = timeval(tv_sec: 0, tv_usec: 250_000)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, bindAddress, &addr.sin_addr)
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard ok == 0 else { close(fd); fd = -1; throw AutomationError.actionFailed("OSC port \(port) is in use. Pick another port in Settings, Devices.") }
        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &bound) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &len) } }
        boundPort = UInt16(bigEndian: bound.sin_port)
        running = true
        let t = Thread { [weak self] in self?.loop() }
        t.name = "OSCListener"
        t.start()
    }

    public func stop() {
        running = false
        if fd >= 0 { close(fd); fd = -1 }
    }

    private func loop() {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while running {
            var peer = sockaddr_in()
            var len = socklen_t(MemoryLayout<sockaddr_in>.size)
            let n = withUnsafeMutablePointer(to: &peer) { p in
                p.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &buffer, buffer.count, 0, $0, &len) }
            }
            guard n > 0 else { continue }
            var ip = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            inet_ntop(AF_INET, &peer.sin_addr, &ip, socklen_t(INET_ADDRSTRLEN))
            let sender = String(cString: ip)
            for m in Self.messages(in: Data(buffer[0..<n])) { onMessage(m, sender) }
        }
    }

    /// Unpacks a packet: one message, or a "#bundle" of messages and nested bundles.
    public static func messages(in data: Data) -> [OSCMessage] {
        let bytes = [UInt8](data)
        let tag = Array("#bundle".utf8) + [0]
        guard bytes.count >= 16, Array(bytes[0..<8]) == tag else { return OSCMessage.decode(data).map { [$0] } ?? [] }
        var out: [OSCMessage] = []
        var i = 16 // tag + 8-byte time tag
        while i + 4 <= bytes.count {
            let size = Int(bytes[i]) << 24 | Int(bytes[i + 1]) << 16 | Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
            i += 4
            guard size > 0, i + size <= bytes.count else { break }
            out += messages(in: Data(bytes[i..<(i + size)]))
            i += size
        }
        return out
    }
}
