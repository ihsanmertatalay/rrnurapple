import XCTest
#if canImport(NurRadyoCore)
@testable import NurRadyoCore
#else
@testable import NurRadyo
#endif

final class SVGPathTests: XCTestCase {
    func testBasicCommands() {
        let commands = SVGPath.parse("M1,2L3,4C5,6 7,8 9,10Z")
        XCTAssertEqual(commands, [
            .move(.init(x: 1, y: 2)),
            .line(.init(x: 3, y: 4)),
            .cubic(control1: .init(x: 5, y: 6), control2: .init(x: 7, y: 8), end: .init(x: 9, y: 10)),
            .close,
        ])
    }

    func testRelativeAndImplicitCommands() {
        let commands = SVGPath.parse("m 1 1 2 0 l0-.5 h3 V7 z")
        XCTAssertEqual(commands, [
            .move(.init(x: 1, y: 1)),
            .line(.init(x: 3, y: 1)),
            .line(.init(x: 3, y: 0.5)),
            .line(.init(x: 6, y: 0.5)),
            .line(.init(x: 6, y: 7)),
            .close,
        ])
    }

    func testQuarterArcBecomesOneCubicEndingAtTarget() {
        // (1,0) → (0,1), yarıçap 1, saat yönünde (ekran koordinatlarında sweep=1)
        let commands = SVGPath.parse("M1,0A1,1 0 0 1 0,1")
        XCTAssertEqual(commands.count, 2)
        guard case let .cubic(c1, c2, end) = commands[1] else { return XCTFail("kübik bekleniyordu") }
        XCTAssertEqual(end, .init(x: 0, y: 1))
        let k = 0.5522847498
        XCTAssertEqual(c1.x, 1, accuracy: 1e-6)
        XCTAssertEqual(c1.y, k, accuracy: 1e-6)
        XCTAssertEqual(c2.x, k, accuracy: 1e-6)
        XCTAssertEqual(c2.y, 1, accuracy: 1e-6)
    }

    func testLargeArcIsSplitAndStaysOnCircle() {
        // Tam daireye yakın büyük yay: merkez (0,0), yarıçap 2
        let commands = SVGPath.parse("M2,0A2,2 0 1 1 0,-2")
        let cubics = commands.dropFirst()
        XCTAssertEqual(cubics.count, 3)
        for command in cubics {
            guard case let .cubic(_, _, end) = command else { return XCTFail("kübik bekleniyordu") }
            XCTAssertEqual((end.x * end.x + end.y * end.y).squareRoot(), 2, accuracy: 1e-6)
        }
    }

    func testDegenerateArcs() {
        XCTAssertEqual(SVGPath.arc(from: .init(x: 1, y: 1), rx: 1, ry: 1, rotationDegrees: 0, largeArc: false, sweep: true, to: .init(x: 1, y: 1)), [])
        XCTAssertEqual(SVGPath.arc(from: .init(x: 0, y: 0), rx: 0, ry: 1, rotationDegrees: 0, largeArc: false, sweep: true, to: .init(x: 1, y: 1)),
                       [.line(.init(x: 1, y: 1))])
        // Yarıçap yetersizse büyütülür: yarım daire olur
        let scaled = SVGPath.arc(from: .init(x: 0, y: 0), rx: 1, ry: 1, rotationDegrees: 0, largeArc: false, sweep: true, to: .init(x: 10, y: 0))
        XCTAssertEqual(scaled.count, 2)
    }

    func testEveryBrandIconParsesCompletely() {
        XCTAssertGreaterThanOrEqual(BrandIconData.specs.count, 16)
        for spec in BrandIconData.specs {
            XCTAssertFalse(spec.layers.isEmpty, spec.id)
            for layer in spec.layers {
                let commands = SVGPath.parse(layer.path)
                XCTAssertGreaterThan(commands.count, 3, spec.id)
                guard case .move = commands.first else { return XCTFail("\(spec.id): M ile başlamalı") }
                // Bütün veri tüketilmiş olmalı: komut sayısı yol verisindeki harf sayısından az olamaz
                let letters = layer.path.filter { $0.isLetter }.count
                XCTAssertGreaterThanOrEqual(commands.count, letters, spec.id)
                for command in commands {
                    switch command {
                    case let .move(p), let .line(p):
                        XCTAssertTrue((-2...27).contains(p.x) && (-2...27).contains(p.y), "\(spec.id): \(p)")
                    case let .cubic(_, _, end):
                        XCTAssertTrue((-2...27).contains(end.x) && (-2...27).contains(end.y), "\(spec.id): \(end)")
                    case .close:
                        break
                    }
                }
            }
        }
        XCTAssertEqual(BrandIconData.spec(for: "youtube").id, "youtube")
        XCTAssertEqual(BrandIconData.spec(for: nil).id, "other")
        XCTAssertEqual(BrandIconData.spec(for: "bilinmeyen").id, "other")
    }
}
