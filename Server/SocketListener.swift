import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// A plain TCP listener on BSD sockets, one thread per connection. Used by the CLI, by tests, and by the Mac
/// app when the user turns HTTPS off. The Mac app's default listener adds TLS (see Mac/TLSListener.swift).
public final class SocketListener: @unchecked Sendable {
    public let port: UInt16
    private var fd: Int32 = -1
    private var running = false
    private let handler: (ByteStream) -> Void

    public init(port: UInt16, handler: @escaping (ByteStream) -> Void) {
        self.port = port
        self.handler = handler
    }

    /// Port 0 picks a free port; read `boundPort` after start.
    public private(set) var boundPort: UInt16 = 0

    public func start(bindAddress: String = "0.0.0.0") throws {
        #if canImport(Glibc)
        fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        fd = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        guard fd >= 0 else { throw ServerError.badRequest("socket() failed") }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, bindAddress, &addr.sin_addr)
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard ok == 0, listen(fd, 32) == 0 else { close(fd); throw ServerError.badRequest("Port \(port) is in use.") }
        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &bound) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &len) } }
        boundPort = UInt16(bigEndian: bound.sin_port)
        running = true
        let t = Thread { [weak self] in self?.acceptLoop() }
        t.name = "SurfaceServer.accept"
        t.start()
    }

    public func stop() {
        running = false
        if fd >= 0 { shutdown(fd, Int32(SHUT_RDWR)); close(fd); fd = -1 }
    }

    private func acceptLoop() {
        while running {
            var peer = sockaddr_in()
            var len = socklen_t(MemoryLayout<sockaddr_in>.size)
            let client = withUnsafeMutablePointer(to: &peer) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { accept(fd, $0, &len) } }
            guard client >= 0 else { if running { continue } else { return } }
            var nosig: Int32 = 1
            #if canImport(Darwin)
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &nosig, socklen_t(MemoryLayout<Int32>.size))
            #endif
            _ = nosig
            var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            inet_ntop(AF_INET, &peer.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN))
            let stream = SocketStream(fd: client, peer: String(cString: buf))
            let handler = self.handler
            let t = Thread { handler(stream) }
            t.name = "SurfaceServer.conn"
            t.start()
        }
    }
}

final class SocketStream: ByteStream, @unchecked Sendable {
    let fd: Int32
    let peerAddress: String
    private let writeLock = NSLock()
    private var closed = false

    init(fd: Int32, peer: String) { self.fd = fd; self.peerAddress = peer }

    func read() -> Data? {
        var buf = [UInt8](repeating: 0, count: 16 * 1024)
        let n = recv(fd, &buf, buf.count, 0)
        return n > 0 ? Data(buf[0..<n]) : nil
    }

    func write(_ data: Data) {
        writeLock.lock(); defer { writeLock.unlock() }
        guard !closed else { return }
        var sent = 0
        data.withUnsafeBytes { raw in
            while sent < data.count {
                #if canImport(Glibc)
                let n = send(fd, raw.baseAddress! + sent, data.count - sent, Int32(MSG_NOSIGNAL))
                #else
                let n = send(fd, raw.baseAddress! + sent, data.count - sent, 0)
                #endif
                if n <= 0 { return }
                sent += n
            }
        }
    }

    func close() {
        writeLock.lock(); defer { writeLock.unlock() }
        guard !closed else { return }
        closed = true
        shutdown(fd, Int32(SHUT_RDWR))
        #if canImport(Glibc)
        Glibc.close(fd)
        #else
        Darwin.close(fd)
        #endif
    }
}
