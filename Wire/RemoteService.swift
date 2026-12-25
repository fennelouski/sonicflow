import Foundation

/// How the iPhone and iPad app finds a Mac on the network, over Bonjour.
public enum RemoteService {
    public static let type = "_sonicflow._tcp"
    /// Keys of the service's TXT record. The certificate's is also the name of its part of a pairing link.
    public static let hostKey = "host"
    public static let portKey = "port"
    public static let certificateKey = "cert"
}
