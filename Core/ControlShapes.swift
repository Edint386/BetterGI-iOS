import CoreGraphics
import Foundation

extension GrayScreen {
    /// Two diagonals in an otherwise clear square. Only used on a titled story panel.
    func closeCross() -> Label? {
        var hits: [CGPoint] = []
        for y in stride(from: 12, through: 55, by: 2) {
            for x in stride(from: Int(Double(width) * 0.84), through: width - 10, by: 2) {
                let i = y * width + x
                guard data[i] > 164 else { continue }
                for radius in [5, 7, 9] {
                    var bright = 0
                    var clear = 0
                    for offset in -radius...radius where abs(offset) > 1 {
                        let a = i + offset * width
                        let b = i + offset
                        if max(data[a + offset - 1], data[a + offset], data[a + offset + 1]) > 163 { bright += 1 }
                        if max(data[a - offset - 1], data[a - offset], data[a - offset + 1]) > 163 { bright += 1 }
                        if data[a] < 140 { clear += 1 }
                        if data[b] < 140 { clear += 1 }
                    }
                    let n = (radius - 1) * 4
                    guard bright >= n * 9 / 10, clear >= n * 2 / 3 else { continue }
                    if hits.contains(where: { abs($0.x - CGFloat(x)) < 8 && abs($0.y - CGFloat(y)) < 8 }) { continue }
                    hits.append(CGPoint(x: x, y: y))
                    if hits.count > 1 { return nil }
                }
            }
        }
        guard let position = hits.first else { return nil }
        return Label("关闭", 0.91, normalized(x: Int(position.x), y: Int(position.y), columns: 14, lines: 14))
    }

    /// Envelopes have a rectangular outline and a shallow V from the two upper corners.
    /// Scan only the left toolbar after a confirmed tap on the Paimon menu.
    func mailEnvelope() -> Label? {
        var hits: [CGPoint] = []
        for y in 60...361 {
            for x in 13...Int(Double(width) * 0.112) {
                let i = y * width + x
                for r in [6, 8, 10] {
                    let h = Int((Double(r) * 0.66).rounded())
                    guard data[i - h * width] > 140 || data[i + h * width] > 140 else { continue }
                    func on(_ x: Int, _ y: Int) -> Bool {
                        let k = i + y * width + x
                        return max(data[k - width], data[k], data[k + width]) > 155
                    }
                    var border = 0
                    var vee = 0
                    var gap = 0
                    for dx in -r...r {
                        if on(dx, -h) { border += 1 }
                        if on(dx, h) { border += 1 }
                        let slope = 1 - Int((Double(h) * Double(abs(dx)) / Double(r)).rounded())
                        if on(dx, slope) { vee += 1 }
                        if abs(dx) < r - 1 && data[i + (h - 2) * width + dx] < 140 { gap += 1 }
                    }
                    guard border >= (2 * r + 1) * 18 / 10, vee >= (2 * r + 1) * 9 / 10, gap >= r,
                        on(-r, 0), on(r, 0)
                    else { continue }
                    if !hits.contains(where: { abs($0.x - CGFloat(x)) < 10 && abs($0.y - CGFloat(y)) < 9 }) {
                        hits.append(CGPoint(x: x, y: y))
                    }
                    if hits.count > 1 { return nil }
                }
            }
        }
        guard let first = hits.first else { return nil }
        return Label("邮件", 0.90, normalized(x: Int(first.x), y: Int(first.y), columns: 16, lines: 12))
    }
}

struct CookLock: Equatable, Sendable {
    let control: Label
    private let header: CGPoint
    private let first, second: [UInt8]

    init?(_ gray: GrayScreen, title: Label, control: Label) {
        func tile(at point: CGPoint) -> [UInt8]? {
            let x = Int((point.x * CGFloat(gray.width)).rounded())
            let y = Int((point.y * CGFloat(gray.height)).rounded())
            guard x >= 10, y >= 10, x + 10 < gray.width, y + 10 < gray.height else { return nil }
            var pixels = [UInt8]()
            for j in y - 10..<y + 10 {
                let left = j * gray.width + x - 10
                pixels.append(contentsOf: gray.data[left..<(left + 20)])
            }
            return pixels
        }
        guard let a = tile(at: title.rect.middle), let b = tile(at: control.rect.middle) else { return nil }
        header = title.rect.middle
        first = a
        second = b
        self.control = control
    }

    func matches(_ g: GrayScreen) -> Bool {
        func match(_ p: CGPoint, _ bytes: [UInt8]) -> Bool {
            g.score(
                bytes, x: Int((p.x * CGFloat(g.width)).rounded()), y: Int((p.y * CGFloat(g.height)).rounded()),
                tolerance: 1) > 0.87
        }
        return match(header, first) && match(control.rect.middle, second)
    }
}
