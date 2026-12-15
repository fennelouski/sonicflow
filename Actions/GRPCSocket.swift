import Foundation
import Engine
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Carries one unary gRPC call over a plain TCP connection, such as to Pro Tools' scripting SDK on this Mac.
public enum GRPCSocket {
    public struct Unreachable: Error, LocalizedError, Sendable {
        public let host: String, port: Int
        public var errorDescription: String? { "Nothing is listening on \(host):\(port)." }
    }

    public static func call(host: String = "127.0.0.1", port: Int, path: String, message: [UInt8], timeoutMs: Int = 30_000) throws -> [UInt8] {
        var hints = addrinfo()
        hints.ai_family = AF_INET
        #if canImport(Glibc)
        hints.ai_socktype = Int32(SOCK_STREAM.rawValue)
        #else
        hints.ai_socktype = SOCK_STREAM
        #endif
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &res) == 0, let info = res else { throw Unreachable(host: host, port: port) }
        defer { freeaddrinfo(res) }
        let fd = socket(info.pointee.ai_family, info.pointee.ai_socktype, 0)
        guard fd >= 0 else { throw AutomationError.actionFailed("Couldn't open a socket.") }
        defer { close(fd) }
        var one: Int32 = 1
        setsockopt(fd, Int32(IPPROTO_TCP), TCP_NODELAY, &one, socklen_t(MemoryLayout<Int32>.size))
        #if canImport(Darwin)
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        #endif
        guard connect(fd, info.pointee.ai_addr, info.pointee.ai_addrlen) == 0 else { throw Unreachable(host: host, port: port) }

        var call = GRPCUnaryCall(authority: "\(host):\(port)", path: path, message: message, timeoutMs: timeoutMs)
        try write(fd, try call.opening())
        let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000)
        var buf = [UInt8](repeating: 0, count: 65_536)
        while !call.finished {
            let left = Int(deadline.timeIntervalSinceNow * 1000)
            guard left > 0 else { throw AutomationError.timedOut(ms: timeoutMs) }
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&p, 1, Int32(min(left, 1000)))
            if ready < 0 && errno != EINTR { throw GRPCError.closed }
            guard ready > 0 else { continue }
            let n = recv(fd, &buf, buf.count, 0)
            guard n > 0 else { throw GRPCError.closed }
            let reply = try call.receive(Array(buf[0..<n]))
            if !reply.isEmpty { try write(fd, reply) }
        }
        return try call.response()
    }

    static func write(_ fd: Int32, _ bytes: [UInt8]) throws {
        var sent = 0
        while sent < bytes.count {
            #if canImport(Glibc)
            let flags = Int32(MSG_NOSIGNAL)
            #else
            let flags: Int32 = 0
            #endif
            let n = bytes[sent...].withUnsafeBytes { send(fd, $0.baseAddress, $0.count, flags) }
            guard n > 0 else { throw GRPCError.closed }
            sent += n
        }
    }
}
