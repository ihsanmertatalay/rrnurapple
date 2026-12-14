import Combine
import Foundation
import Network

/// İnternet bağlantısını izler. Yalnızca ipucudur: bazı ağlarda (VPN vb.) bağlantı varken "yok"
/// görünebilir; bu yüzden oynatıcı çevrimdışı görünse de aralıklarla bağlanmayı dener.
@MainActor
final class NetworkMonitor: ObservableObject {
    @Published private(set) var isOnline = true

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.nurradyo.network-monitor")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self, self.isOnline != online else { return }
                self.isOnline = online
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}
