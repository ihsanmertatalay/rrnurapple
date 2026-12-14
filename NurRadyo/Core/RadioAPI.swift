import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sunucu bir hata koduyla yanıt verdiğinde fırlatılır (ör. 429 "Çok fazla mesaj gönderdiniz").
struct APIError: Error, Equatable {
    let statusCode: Int
    let serverMessage: String?
}

/// Ağ katmanı; testlerde sahtesiyle değiştirilebilir.
protocol HTTPTransport {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

struct URLSessionTransport: HTTPTransport {
    let session: URLSession

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let box = CancellableTaskBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(Data, HTTPURLResponse), Error>) in
                let task = session.dataTask(with: request) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let http = response as? HTTPURLResponse {
                        continuation.resume(returning: (data ?? Data(), http))
                    } else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                    }
                }
                box.set(task)
                task.resume()
            }
        } onCancel: {
            box.cancel()
        }
    }
}

/// İptal, istek oluşturulmadan önce gelse bile kaybolmaz.
private final class CancellableTaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionTask?
    private var cancelled = false

    func set(_ task: URLSessionTask) {
        lock.lock()
        self.task = task
        let shouldCancel = cancelled
        lock.unlock()
        if shouldCancel { task.cancel() }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let current = task
        lock.unlock()
        current?.cancel()
    }
}

final class RadioAPI {
    let baseURL: URL
    private let transport: HTTPTransport
    private let userAgent: String

    init(baseURL: URL, transport: HTTPTransport, userAgent: String) {
        self.baseURL = baseURL
        self.transport = transport
        self.userAgent = userAgent
    }

    // MARK: Adresler

    /// Önbelleğe takılmamak için her bağlantıda farklı adres (web'deki `?t=` gibi).
    func streamURL(nowMs: Int64) -> URL {
        endpoint("/stream", query: [URLQueryItem(name: "t", value: String(nowMs))])
    }

    func slideURL(filename: String) -> URL {
        endpoint("/slides/" + Self.encodePathSegment(filename))
    }

    func iconURL(filename: String) -> URL {
        endpoint("/icons/" + Self.encodePathSegment(filename))
    }

    /// Socket.IO (Engine.IO 4) WebSocket adresi.
    var socketURL: URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) ?? URLComponents()
        components.scheme = (components.scheme == "http") ? "ws" : "wss"
        components.percentEncodedPath = "/socket.io/"
        components.queryItems = [
            URLQueryItem(name: "EIO", value: "4"),
            URLQueryItem(name: "transport", value: "websocket"),
        ]
        return components.url ?? baseURL
    }

    static func encodePathSegment(_ text: String) -> String {
        var allowed = CharacterSet()
        allowed.insert(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
    }

    // MARK: İstekler

    func radioState(nowMs: Int64) async throws -> RadioState {
        try await get("/api/radio/state", query: [URLQueryItem(name: "t", value: String(nowMs))])
    }

    func links() async throws -> [LinkItem] {
        try await getList("/api/links")
    }

    func readers() async throws -> [Reader] {
        try await getList("/api/readers")
    }

    func about() async throws -> String {
        let response: AboutResponse = try await get("/api/about")
        return response.text
    }

    func noticeTexts() async throws -> [NoticeText] {
        try await getList("/api/notice-texts")
    }

    func slides() async throws -> [Slide] {
        try await getList("/api/slides")
    }

    func sendContact(_ contact: ContactRequest) async throws {
        var request = URLRequest(url: endpoint("/api/contact"))
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(contact)
        _ = try await execute(request)
    }

    // MARK: Yardımcılar

    private func endpoint(_ path: String, query: [URLQueryItem] = []) -> URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) ?? URLComponents()
        components.percentEncodedPath = path
        components.queryItems = query.isEmpty ? nil : query
        return components.url ?? baseURL
    }

    private func getList<T: Decodable>(_ path: String) async throws -> [T] {
        let list: LossyArray<T> = try await get(path)
        return list.elements
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        var request = URLRequest(url: endpoint(path, query: query))
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let data = try await execute(request)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func execute(_ request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 20
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await transport.send(request)
        guard (200..<300).contains(response.statusCode) else {
            let message = (try? JSONDecoder().decode(ErrorResponse.self, from: data))?.error
            throw APIError(statusCode: response.statusCode, serverMessage: message.trimmedNonEmpty)
        }
        return data
    }
}
