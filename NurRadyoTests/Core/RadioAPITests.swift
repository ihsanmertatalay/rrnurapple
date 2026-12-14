import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(NurRadyoCore)
@testable import NurRadyoCore
#else
@testable import NurRadyo
#endif

private final class MockTransport: HTTPTransport, @unchecked Sendable {
    var requests: [URLRequest] = []
    var status = 200
    var body = "{}"

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (Data(body.utf8), response)
    }
}

final class RadioAPITests: XCTestCase {
    private func makeAPI() -> (RadioAPI, MockTransport) {
        let transport = MockTransport()
        let api = RadioAPI(baseURL: URL(string: "https://api.nurradyo.com")!, transport: transport, userAgent: "NurRadyo-iOS/test")
        return (api, transport)
    }

    func testURLs() {
        let (api, _) = makeAPI()
        XCTAssertEqual(api.streamURL(nowMs: 123).absoluteString, "https://api.nurradyo.com/stream?t=123")
        XCTAssertEqual(api.socketURL.absoluteString, "wss://api.nurradyo.com/socket.io/?EIO=4&transport=websocket")
        XCTAssertEqual(api.slideURL(filename: "a b/ç.jpg").absoluteString, "https://api.nurradyo.com/slides/a%20b%2F%C3%A7.jpg")
        XCTAssertEqual(api.iconURL(filename: "86a40fcb.png").absoluteString, "https://api.nurradyo.com/icons/86a40fcb.png")
    }

    func testRadioStateRequest() async throws {
        let (api, transport) = makeAPI()
        transport.body = #"{"isPlaying":true,"listeners":3}"#
        let state = try await api.radioState(nowMs: 42)
        XCTAssertTrue(state.isPlaying)
        XCTAssertEqual(state.listeners, 3)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "https://api.nurradyo.com/api/radio/state?t=42")
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "NurRadyo-iOS/test")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Cache-Control"), "no-cache")
    }

    func testListsSkipBrokenItems() async throws {
        let (api, transport) = makeAPI()
        transport.body = #"[{"id":"1","name":"A"},5,{"id":"2","name":"B","description":"x"}]"#
        let readers = try await api.readers()
        XCTAssertEqual(readers.map(\.name), ["A", "B"])
        XCTAssertEqual(transport.requests.first?.url?.path, "/api/readers")
    }

    func testAbout() async throws {
        let (api, transport) = makeAPI()
        transport.body = #"{"text":"Radyo hakkında"}"#
        let text = try await api.about()
        XCTAssertEqual(text, "Radyo hakkında")
    }

    func testContactPostsJSON() async throws {
        let (api, transport) = makeAPI()
        transport.body = #"{"success":true}"#
        try await api.sendContact(ContactRequest(name: "Ali", email: "a@b.co", phone: "", message: "Merhaba", openedAt: 99))
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/contact")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json; charset=utf-8")
        let object = try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
        XCTAssertEqual(object?["message"] as? String, "Merhaba")
        XCTAssertEqual(object?["website"] as? String, "")
    }

    func testServerErrorMessageIsSurfaced() async {
        let (api, transport) = makeAPI()
        transport.status = 429
        transport.body = #"{"error":"Çok fazla mesaj gönderdiniz. Lütfen daha sonra tekrar deneyin."}"#
        do {
            try await api.sendContact(ContactRequest(name: "", email: "", phone: "", message: "Merhaba", openedAt: 1))
            XCTFail("hata bekleniyordu")
        } catch let error as APIError {
            XCTAssertEqual(error.statusCode, 429)
            XCTAssertEqual(error.serverMessage, "Çok fazla mesaj gönderdiniz. Lütfen daha sonra tekrar deneyin.")
        } catch {
            XCTFail("beklenmeyen hata: \(error)")
        }
    }

    func testServerErrorWithoutBody() async {
        let (api, transport) = makeAPI()
        transport.status = 502
        transport.body = "<html>Bad Gateway</html>"
        do {
            _ = try await api.links()
            XCTFail("hata bekleniyordu")
        } catch let error as APIError {
            XCTAssertEqual(error, APIError(statusCode: 502, serverMessage: nil))
        } catch {
            XCTFail("beklenmeyen hata: \(error)")
        }
    }
}
