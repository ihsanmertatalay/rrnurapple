import XCTest
#if canImport(NurRadyoCore)
@testable import NurRadyoCore
#else
@testable import NurRadyo
#endif

final class SocketProtocolTests: XCTestCase {
    func testOpenPacket() {
        let packet = SocketPacket.parse(#"0{"sid":"abc","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":1000000}"#)
        XCTAssertEqual(packet, .open(pingIntervalMs: 25_000, pingTimeoutMs: 20_000))
        XCTAssertEqual(SocketPacket.parse("0"), .open(pingIntervalMs: 25_000, pingTimeoutMs: 20_000))
        XCTAssertEqual(SocketPacket.parse(#"0{"pingInterval":10000,"pingTimeout":5000}"#),
                       .open(pingIntervalMs: 10_000, pingTimeoutMs: 5_000))
    }

    func testControlPackets() {
        XCTAssertEqual(SocketPacket.parse("2"), .ping)
        XCTAssertEqual(SocketPacket.parse("1"), .closed)
        XCTAssertEqual(SocketPacket.parse(#"40{"sid":"xyz"}"#), .connected)
        XCTAssertEqual(SocketPacket.parse("41"), .closed)
        XCTAssertEqual(SocketPacket.parse(#"44{"message":"Invalid namespace"}"#), .closed)
        XCTAssertEqual(SocketPacket.parse(""), .ignored)
        XCTAssertEqual(SocketPacket.parse("6"), .ignored)
        XCTAssertEqual(SocketPacket.parse("43[]"), .ignored)
    }

    func testEventPacket() throws {
        let packet = SocketPacket.parse(#"42["radio-state",{"isPlaying":true,"listeners":5,"serverTime":1700000000000}]"#)
        guard case let .event(name, payload) = packet else { return XCTFail("olay bekleniyordu") }
        XCTAssertEqual(name, "radio-state")
        let state = try JSONDecoder().decode(RadioState.self, from: XCTUnwrap(payload))
        XCTAssertTrue(state.isPlaying)
        XCTAssertEqual(state.listeners, 5)
    }

    func testEventWithArrayAndNoPayload() throws {
        guard case let .event(name, payload) = SocketPacket.parse(#"42["notice-texts",[{"id":"1","text":"Merhaba [test]"}]]"#)
        else { return XCTFail("olay bekleniyordu") }
        XCTAssertEqual(name, "notice-texts")
        let notices = try JSONDecoder().decode(LossyArray<NoticeText>.self, from: XCTUnwrap(payload)).elements
        XCTAssertEqual(notices.first?.text, "Merhaba [test]")

        XCTAssertEqual(SocketPacket.parse(#"42["tek"]"#), .event(name: "tek", payload: nil))
        XCTAssertEqual(SocketPacket.parse("42[bozuk"), .ignored)
        XCTAssertEqual(SocketPacket.parse("42[1,2]"), .ignored)
    }

    func testBackoff() {
        XCTAssertEqual(Backoff.socketDelay(attempt: 1, jitter: 0.5), 1.0, accuracy: 0.0001)
        XCTAssertEqual(Backoff.socketDelay(attempt: 1, jitter: 0), 0.5, accuracy: 0.0001)
        XCTAssertEqual(Backoff.socketDelay(attempt: 3, jitter: 0.5), 4.0, accuracy: 0.0001)
        XCTAssertEqual(Backoff.socketDelay(attempt: 30, jitter: 1), 10.0, accuracy: 0.0001)

        XCTAssertEqual(Backoff.streamDelay(attempt: 1, online: true), 0.5, accuracy: 0.0001)
        XCTAssertEqual(Backoff.streamDelay(attempt: 2, online: true), 0.75, accuracy: 0.0001)
        XCTAssertEqual(Backoff.streamDelay(attempt: 50, online: true), 5.0, accuracy: 0.0001)
        XCTAssertEqual(Backoff.streamDelay(attempt: 1, online: false), 3.0, accuracy: 0.0001)
    }
}
