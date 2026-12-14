import Foundation

/// Sunucunun Socket.IO (v4, Engine.IO 4) yayınına WebSocket üzerinden bağlanan küçük istemci.
/// Yalnızca dinleyici ekranının ihtiyacı olanı yapar: olayları almak, ping'e cevap vermek ve
/// bağlantı koptuğunda (1 sn → 10 sn arası artan, rastgeleleştirilmiş beklemeyle) sınırsız yeniden bağlanmak.
@MainActor
final class RadioSocket {
    private let url: URL
    private let session: URLSession
    private let onConnected: () -> Void
    private let onEvent: (String, Data?) -> Void

    private(set) var isConnected = false

    private var task: URLSessionWebSocketTask?
    /// Her yeni bağlantıda artar; eski bağlantıdan geç gelen yanıtlar yok sayılır.
    private var generation = 0
    private var wanted = false
    private var attempt = 0
    private var reconnectTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var heartbeatTimeout: TimeInterval = SocketTiming.defaultHeartbeat

    init(
        url: URL,
        onConnected: @escaping () -> Void,
        onEvent: @escaping (String, Data?) -> Void
    ) {
        self.url = url
        self.onConnected = onConnected
        self.onEvent = onEvent
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func connect() {
        guard !wanted else { return }
        wanted = true
        attempt = 0
        open()
    }

    func disconnect() {
        wanted = false
        reconnectTask?.cancel()
        reconnectTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        closeCurrent()
        isConnected = false
    }

    /// İnternet geri geldi: beklemeden hemen bağlanmayı dene.
    func reconnectNow() {
        guard wanted, !isConnected else { return }
        reconnectTask?.cancel()
        reconnectTask = nil
        attempt = 0
        open()
    }

    // MARK: Bağlantı

    private func open() {
        closeCurrent()
        let current = generation
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let task = session.webSocketTask(with: request)
        self.task = task
        task.resume()
        receive(from: task, generation: current)
        // Sunucudan "open" paketi gelmezse bağlantı kurulamamış sayılır
        armHeartbeat(timeout: SocketTiming.connectTimeout)
    }

    private func closeCurrent() {
        generation += 1
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    private func receive(from task: URLSessionWebSocketTask, generation current: Int) {
        task.receive { [weak self] result in
            var text: String?
            var failed = false
            switch result {
            case let .success(message):
                if case let .string(value) = message { text = value }
            case .failure:
                failed = true
            }
            Task { @MainActor [weak self] in
                guard let self, self.generation == current else { return }
                if failed {
                    self.dropped()
                    return
                }
                if let text { self.handle(text, task: task) }
                // handle() bağlantıyı düşürmüş olabilir
                if self.generation == current { self.receive(from: task, generation: current) }
            }
        }
    }

    private func handle(_ text: String, task: URLSessionWebSocketTask) {
        switch SocketPacket.parse(text) {
        case let .open(pingIntervalMs, pingTimeoutMs):
            heartbeatTimeout = (pingIntervalMs + pingTimeoutMs) / 1000 + 5
            send(SocketPacket.connectRequest, on: task)
            armHeartbeat(timeout: heartbeatTimeout)
        case .ping:
            send(SocketPacket.pong, on: task)
            armHeartbeat(timeout: heartbeatTimeout)
        case .closed:
            dropped()
        case .connected:
            attempt = 0
            isConnected = true
            onConnected()
        case let .event(name, payload):
            onEvent(name, payload)
        case .ignored:
            break
        }
    }

    private func send(_ text: String, on task: URLSessionWebSocketTask) {
        let current = generation
        task.send(.string(text)) { [weak self] error in
            guard error != nil else { return }
            Task { @MainActor [weak self] in
                guard let self, self.generation == current else { return }
                self.dropped()
            }
        }
    }

    /// Sunucudan belirli süre ping gelmezse bağlantı ölü sayılır.
    private func armHeartbeat(timeout: TimeInterval) {
        heartbeatTask?.cancel()
        let current = generation
        heartbeatTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            guard !Task.isCancelled, let self, self.generation == current else { return }
            self.dropped()
        }
    }

    private func dropped() {
        isConnected = false
        heartbeatTask?.cancel()
        heartbeatTask = nil
        closeCurrent()
        guard wanted else { return }
        reconnectTask?.cancel()
        attempt += 1
        let delay = Backoff.socketDelay(attempt: attempt, jitter: Double.random(in: 0...1))
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, let self, self.wanted else { return }
            self.reconnectTask = nil
            self.open()
        }
    }
}

private enum SocketTiming {
    static let defaultHeartbeat: TimeInterval = 50
    static let connectTimeout: TimeInterval = 20
}
