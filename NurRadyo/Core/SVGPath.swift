import Foundation

/// SVG yol verisini ("M12,2C6.48,2 ...") çizim komutlarına çevirir. Marka ikonları için kullanılır.
/// Yaylar (A) kübik eğrilere dönüştürülür; böylece çizen taraf yalnızca dört komut bilir.
enum SVGPath {
    struct Point: Equatable {
        var x: Double
        var y: Double
    }

    enum Command: Equatable {
        case move(Point)
        case line(Point)
        case cubic(control1: Point, control2: Point, end: Point)
        case close
    }

    static func parse(_ data: String) -> [Command] {
        var scanner = Scanner(data)
        var commands: [Command] = []
        var current = Point(x: 0, y: 0)
        var subpathStart = current
        var command: Character = " "

        while true {
            scanner.skipSeparators()
            if scanner.isAtEnd { break }
            if let letter = scanner.readCommand() {
                command = letter
                if letter == "Z" || letter == "z" {
                    commands.append(.close)
                    current = subpathStart
                    continue
                }
            } else if command == " " || command == "Z" || command == "z" {
                break // komutsuz sayı: bozuk veri
            }

            let relative = command.isLowercase
            func point(_ x: Double, _ y: Double) -> Point {
                relative ? Point(x: current.x + x, y: current.y + y) : Point(x: x, y: y)
            }

            switch command {
            case "M", "m":
                guard let x = scanner.readNumber(), let y = scanner.readNumber() else { return commands }
                current = point(x, y)
                subpathStart = current
                commands.append(.move(current))
                // Aynı komutun devamındaki çiftler çizgi sayılır
                command = relative ? "l" : "L"
            case "L", "l":
                guard let x = scanner.readNumber(), let y = scanner.readNumber() else { return commands }
                current = point(x, y)
                commands.append(.line(current))
            case "H", "h":
                guard let x = scanner.readNumber() else { return commands }
                current = Point(x: relative ? current.x + x : x, y: current.y)
                commands.append(.line(current))
            case "V", "v":
                guard let y = scanner.readNumber() else { return commands }
                current = Point(x: current.x, y: relative ? current.y + y : y)
                commands.append(.line(current))
            case "C", "c":
                guard let x1 = scanner.readNumber(), let y1 = scanner.readNumber(),
                      let x2 = scanner.readNumber(), let y2 = scanner.readNumber(),
                      let x = scanner.readNumber(), let y = scanner.readNumber()
                else { return commands }
                let end = point(x, y)
                commands.append(.cubic(control1: point(x1, y1), control2: point(x2, y2), end: end))
                current = end
            case "Q", "q":
                guard let x1 = scanner.readNumber(), let y1 = scanner.readNumber(),
                      let x = scanner.readNumber(), let y = scanner.readNumber()
                else { return commands }
                let control = point(x1, y1)
                let end = point(x, y)
                // İkinci dereceden eğri → kübik
                let c1 = Point(x: current.x + 2.0 / 3.0 * (control.x - current.x),
                               y: current.y + 2.0 / 3.0 * (control.y - current.y))
                let c2 = Point(x: end.x + 2.0 / 3.0 * (control.x - end.x),
                               y: end.y + 2.0 / 3.0 * (control.y - end.y))
                commands.append(.cubic(control1: c1, control2: c2, end: end))
                current = end
            case "A", "a":
                guard let rx = scanner.readNumber(), let ry = scanner.readNumber(),
                      let rotation = scanner.readNumber(),
                      let largeArc = scanner.readFlag(), let sweep = scanner.readFlag(),
                      let x = scanner.readNumber(), let y = scanner.readNumber()
                else { return commands }
                let end = point(x, y)
                commands.append(contentsOf: arc(from: current, rx: rx, ry: ry, rotationDegrees: rotation,
                                                largeArc: largeArc, sweep: sweep, to: end))
                current = end
            default:
                return commands // desteklenmeyen komut
            }
        }
        return commands
    }

    /// Uç nokta gösterimindeki eliptik yayı (SVG 1.1, F.6.5) en fazla 90°'lik kübik eğrilere böler.
    static func arc(
        from p0: Point, rx rxIn: Double, ry ryIn: Double, rotationDegrees: Double,
        largeArc: Bool, sweep: Bool, to p1: Point
    ) -> [Command] {
        if p0 == p1 { return [] }
        var rx = abs(rxIn)
        var ry = abs(ryIn)
        if rx < 1e-9 || ry < 1e-9 { return [.line(p1)] }

        let phi = rotationDegrees * .pi / 180
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)
        let dx = (p0.x - p1.x) / 2
        let dy = (p0.y - p1.y) / 2
        let x1p = cosPhi * dx + sinPhi * dy
        let y1p = -sinPhi * dx + cosPhi * dy

        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 {
            let scale = lambda.squareRoot()
            rx *= scale
            ry *= scale
        }

        let numerator = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
        let denominator = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        var coefficient = denominator == 0 ? 0 : (max(0, numerator / denominator)).squareRoot()
        if largeArc == sweep { coefficient = -coefficient }
        let cxp = coefficient * (rx * y1p / ry)
        let cyp = coefficient * -(ry * x1p / rx)
        let cx = cosPhi * cxp - sinPhi * cyp + (p0.x + p1.x) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (p0.y + p1.y) / 2

        func angle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        }
        let startX = (x1p - cxp) / rx
        let startY = (y1p - cyp) / ry
        let theta1 = angle(1, 0, startX, startY)
        var delta = angle(startX, startY, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
        if !sweep, delta > 0 { delta -= 2 * .pi } else if sweep, delta < 0 { delta += 2 * .pi }

        let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / Double(segments)
        let t = 4.0 / 3.0 * tan(step / 4)

        func map(_ x: Double, _ y: Double) -> Point {
            Point(x: cx + cosPhi * rx * x - sinPhi * ry * y, y: cy + sinPhi * rx * x + cosPhi * ry * y)
        }

        var result: [Command] = []
        for index in 0..<segments {
            let a1 = theta1 + Double(index) * step
            let a2 = a1 + step
            let c1 = map(cos(a1) - t * sin(a1), sin(a1) + t * cos(a1))
            let c2 = map(cos(a2) + t * sin(a2), sin(a2) - t * cos(a2))
            let end = index == segments - 1 ? p1 : map(cos(a2), sin(a2))
            result.append(.cubic(control1: c1, control2: c2, end: end))
        }
        return result
    }

    private struct Scanner {
        private let characters: [Character]
        private var index = 0

        init(_ text: String) {
            characters = Array(text)
        }

        var isAtEnd: Bool { index >= characters.count }

        mutating func skipSeparators() {
            while index < characters.count, characters[index] == "," || characters[index].isWhitespace {
                index += 1
            }
        }

        mutating func readCommand() -> Character? {
            skipSeparators()
            guard index < characters.count, characters[index].isLetter, characters[index] != "e", characters[index] != "E"
            else { return nil }
            defer { index += 1 }
            return characters[index]
        }

        /// Yay bayrakları tek hanelidir ve bitişik yazılabilir ("01").
        mutating func readFlag() -> Bool? {
            skipSeparators()
            guard index < characters.count, characters[index] == "0" || characters[index] == "1" else { return nil }
            defer { index += 1 }
            return characters[index] == "1"
        }

        mutating func readNumber() -> Double? {
            skipSeparators()
            let start = index
            if index < characters.count, characters[index] == "-" || characters[index] == "+" { index += 1 }
            var sawDigit = false
            var sawDot = false
            while index < characters.count {
                let ch = characters[index]
                if ch.isASCII, ch.isNumber {
                    sawDigit = true
                    index += 1
                } else if ch == ".", !sawDot {
                    sawDot = true
                    index += 1
                } else {
                    break
                }
            }
            if sawDigit, index < characters.count, characters[index] == "e" || characters[index] == "E" {
                var probe = index + 1
                if probe < characters.count, characters[probe] == "-" || characters[probe] == "+" { probe += 1 }
                if probe < characters.count, characters[probe].isASCII, characters[probe].isNumber {
                    while probe < characters.count, characters[probe].isASCII, characters[probe].isNumber { probe += 1 }
                    index = probe
                }
            }
            guard sawDigit, let value = Double(String(characters[start..<index])) else {
                index = start
                return nil
            }
            return value
        }
    }
}
