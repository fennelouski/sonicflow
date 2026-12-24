import Foundation
import Network
import Observation
import Remote
import SurfaceWire

/// Macs running SonicFlow on this network.
@MainActor @Observable
final class MacBrowser {
    private(set) var macs: [DiscoveredMac] = []
    /// iOS is keeping the app off the local network until Local Network is switched on in Settings.
    private(set) var blocked = false
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored var onChange: (([DiscoveredMac]) -> Void)?

    func start() {
        guard browser == nil else { return }
        #if DEBUG
        // A simulator given its Mac's address needn't look for one, and looking makes macOS ask for Local Network.
        if ProcessInfo.processInfo.arguments.contains("-pair") { return }
        #endif
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: RemoteService.type, domain: nil), using: .tcp)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            let found = results.compactMap { r -> DiscoveredMac? in
                guard case .service(let name, _, _, _) = r.endpoint, case .bonjour(let txt) = r.metadata else { return nil }
                return DiscoveredMac(name: name, record: txt.dictionary)
            }
            // One Mac can answer on Wi-Fi and Ethernet.
            var seen = Set<String>()
            let once = found.sorted { $0.name < $1.name }.filter { seen.insert($0.id).inserted }
            MainActor.assumeIsolated { self?.macs = once; self?.onChange?(once) }
        }
        b.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .waiting: self?.blocked = true
                case .ready: self?.blocked = false
                case .failed: self?.stop()
                default: break
                }
            }
        }
        b.start(queue: .main)
        browser = b
    }

    func stop() { browser?.cancel(); browser = nil }
}
