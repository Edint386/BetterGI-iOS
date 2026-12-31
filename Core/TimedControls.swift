import CoreGraphics
import Foundation

struct CookSample: Equatable, Sendable {
    let count: Int
    let pointer: Bool
    let region: CGRect
}

extension ScreenColor {
    /// Count only the connected horizontal band of gold pixels beside the yellow cooking arc.
    /// The pointer must obscure a previously stable band. A standalone gold button is insufficient.
    func cookingBand() -> CookSample? {
        var column = [Int](repeating: 0, count: width)
        var count = 0
        var yellow = 0
        var top = 400
        var bottom = 0
        let x0 = Int(Double(width) * 0.30)
        let x1 = Int(Double(width) * 0.70)
        for y in 210...322 {
            for x in x0...x1 {
                let (r, g, b) = rgb(x, y)
                if r > 209 && (145...215).contains(g) && (24...116).contains(b) && r - g >= 33 && g - b >= 69 {
                    count += 1
                    column[x] += 1
                    top = min(y, top)
                    bottom = max(y, bottom)
                } else if r > 195 && g > 171 && b < 155 && abs(r - g) < 40 {
                    yellow += 1
                }
            }
        }
        guard (30...1750).contains(count), yellow >= 15, (2...43).contains(bottom - top),
            let left = column.firstIndex(where: { $0 >= 2 }), let right = column.lastIndex(where: { $0 >= 2 }),
            (6...116).contains(right - left), column.filter({ $0 > 0 }).count * 2 > right - left
        else { return nil }
        var white = 0
        for y in top - 2...bottom + 2 {
            for x in left...right {
                let (r, g, b) = rgb(x, y)
                if min(r, g, b) >= 210 && max(r, g, b) - min(r, g, b) < 29 { white += 1 }
            }
        }
        return CookSample(
            count: count, pointer: white >= 5,
            region: CGRect(
                x: CGFloat(left) / CGFloat(width), y: CGFloat(top) / 400,
                width: CGFloat(right - left + 1) / CGFloat(width), height: CGFloat(bottom - top + 1) / 400))
    }
}

struct CookHistory: Sendable {
    private var previous: CookSample?
    private var peak = 0
    private var streak = 0
    private var at: Double?
    var active: Bool { streak >= 2 }

    mutating func reset() { self = Self() }

    mutating func triggered(_ sample: CookSample, time: Double) -> Bool {
        defer {
            previous = sample
            at = time
        }
        guard let old = previous, let at, time > at, time - at < 0.85,
            abs(old.region.midX - sample.region.midX) < 0.028,
            abs(old.region.midY - sample.region.midY) < 0.022
        else {
            peak = sample.count
            streak = 1
            return false
        }
        if active && sample.pointer && sample.count < peak - max(4, peak / 20) && sample.count * 2 > peak {
            streak = 0
            peak = 0
            return true
        }
        if abs(sample.count - old.count) <= max(4, old.count / 20) {
            peak = max(sample.count, old.count)
            streak += 1
        } else {
            peak = sample.count
            streak = 1
        }
        return false
    }
}

public struct SkillReading: Equatable, Sendable {
    public let skill: Double?
    public let burst: Double?
    public init(skill: Double?, burst: Double?) {
        self.skill = skill
        self.burst = burst
    }

    static func read(_ image: CGImage) throws -> Self {
        let area = CGRect(x: 0.59, y: 0.836, width: 0.18, height: 0.135)
        // Vision's fast model merges the two timers and drops the decimal point on
        // small labels. Read the narrow strip with the accurate model at most every 720 ms.
        let candidates = try Detector.read(image, in: area)
        return parse(candidates)
    }

    static func parse(_ labels: [Label]) -> Self {
        func seconds(x: CGFloat, y: CGFloat) -> Double? {
            let valid = labels.compactMap { label -> Double? in
                let box = label.rect
                let t = Detector.clean(label.text).replacingOccurrences(of: ",", with: ".")
                guard label.confidence >= 0.65, abs(box.midX - x) < 0.027, abs(box.midY - y) < 0.030,
                    (0.010...0.050).contains(box.height), box.width < 0.072,
                    t.range(of: #"^[0-9]{1,2}(\.[0-9])?$"#, options: .regularExpression) != nil,
                    let n = Double(t), (0.1...90).contains(n)
                else { return nil }
                return n
            }
            return valid.count == 1 ? valid.first : nil
        }
        return Self(skill: seconds(x: 0.731, y: 0.891), burst: seconds(x: 0.645, y: 0.913))
    }
}

/// Two compatible observations are required. End times are monotonic timestamps, not game state.
public struct SkillClock: Sendable {
    public private(set) var skillEnd: Double?
    public private(set) var burstEnd: Double?
    private var prior: (SkillReading, Double)?
    public init() {}
    public mutating func clear() { self = Self() }

    public mutating func read(_ sample: SkillReading, at time: Double) {
        defer { prior = (sample, time) }
        guard let (old, t) = prior, time > t, time - t <= 2.5 else {
            skillEnd = nil
            burstEnd = nil
            return
        }
        func update(_ seconds: Double?, _ previous: Double?, _ active: Double?) -> Double? {
            guard let value = seconds, let previous, abs((previous + t) - (time + value)) < 1.05,
                value <= previous + 0.2
            else { return nil }
            if let active, abs(active - (value + time)) < 1.0 { return active }
            return time + value
        }
        skillEnd = update(sample.skill, old.skill, skillEnd)
        burstEnd = update(sample.burst, old.burst, burstEnd)
    }
}
