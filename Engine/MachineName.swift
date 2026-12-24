import Foundation
#if canImport(SystemConfiguration)
import SystemConfiguration
#endif

/// This Mac's names, read from its own settings. `ProcessInfo.hostName` asks the network instead, and on a first
/// start macOS holds that question until someone answers its local network prompt, so the app would hang behind it.
public enum MachineName {
    /// The name other devices reach it by, such as "Studio-Mac.local".
    public static let network: String = {
        #if canImport(SystemConfiguration)
        if let name = SCDynamicStoreCopyLocalHostName(nil) as String?, !name.isEmpty { return name + ".local" }
        #endif
        var buffer = [CChar](repeating: 0, count: 256)
        guard gethostname(&buffer, buffer.count - 1) == 0 else { return "localhost" }
        let name = String(cString: buffer)
        return name.isEmpty ? "localhost" : name
    }()

    /// The name in System Settings > General > Sharing, such as "Studio Mac".
    public static let computer: String = {
        #if canImport(SystemConfiguration)
        if let name = SCDynamicStoreCopyComputerName(nil, nil) as String?, !name.isEmpty { return name }
        #endif
        return network
    }()
}
