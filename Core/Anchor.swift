import Foundation
import CoreGraphics

/// 只保存灰度图标块、横屏比例和标记中心。截图不会写入应用目录。
public struct Anchor: Codable, Sendable {
    public let role: AnchorRole
    public let center: CGPoint
    public let aspect: Double
    let patch: [Float]

    func supports(_ size: CGSize) -> Bool {
        let shorter = min(size.width, size.height)
        return shorter > 0 && abs(max(size.width, size.height) / shorter / aspect - 1) < 0.02
    }

    public init(role: AnchorRole, center: CGPoint, image: CGImage, layout: Layout = .standard) throws {
        let raster = try GrayScreen(image)
        guard layout.area(role).contains(center) else { throw TouchError.outsideArea }
        guard let patch = raster.patch(at: center, fraction: layout.anchorHeight) else { throw TouchError.flatPatch }
        self.role = role
        self.center = center
        self.aspect = Double(image.width) / Double(image.height)
        self.patch = patch
    }
}

struct GrayScreen {
    let data: [UInt8]
    let width, height: Int

    init(_ image: CGImage) throws {
        guard image.width > image.height else { throw TouchError.portrait }
        let height = 400
        let width = Int((Double(image.width) / Double(image.height) * Double(height)).rounded())
        guard width <= height * 3 else { throw TouchError.unsupportedAspect }
        var pixels = [UInt8](repeating: 0, count: width * height)
        try pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                           bitsPerComponent: 8, bytesPerRow: width,
                                           space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { throw TouchError.invalidImage }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        self.data = pixels
        self.width = width
        self.height = height
    }

    func patch(at center: CGPoint, fraction: Double) -> [Float]? {
        let radius = Int((fraction * Double(height) / 2).rounded())
        let x = Int((center.x * Double(width)).rounded())
        let y = Int((center.y * Double(height)).rounded())
        guard x >= radius, x + radius <= width, y >= radius, y + radius <= height else { return nil }
        var values = [Float]()
        values.reserveCapacity(4 * radius * radius)
        for row in (y - radius)..<(y + radius) {
            let start = row * width + x - radius
            for i in start..<(start + radius * 2) { values.append(Float(data[i])) }
        }
        let avg = values.reduce(0, +) / Float(values.count)
        let energy = values.reduce(Float(0)) { $0 + ($1 - avg) * ($1 - avg) }.squareRoot()
        guard energy > Float(values.count).squareRoot() * 16 else { return nil }
        return values.map { ($0 - avg) / energy }
    }

    func supports(_ anchor: Anchor) -> Bool {
        anchor.supports(CGSize(width: width, height: height))
    }

    func match(_ anchor: Anchor, layout: Layout, near: Double? = nil) throws -> Bool {
        guard supports(anchor) else {
            throw TouchError.unsupportedAspect
        }
        // 同一台设备固定控件只在小范围内偏移。选项在竖直方向另行搜索。
        let cy = Int(((near ?? anchor.center.y) * Double(height)).rounded())
        let tolerance = near == nil ? 3 : 7
        let yrange = (cy - tolerance)...(cy + tolerance)
        let xTolerance = anchor.role == .dialogue ? 12 : 3
        for y in yrange {
            for dx in -xTolerance...xTolerance {
                let center = CGPoint(x: anchor.center.x + Double(dx) / Double(width), y: Double(y) / Double(height))
                guard let pixels = patch(at: center, fraction: layout.anchorHeight),
                      pixels.count == anchor.patch.count else { continue }
                var score: Float = 0
                for i in pixels.indices { score += pixels[i] * anchor.patch[i] }
                if Double(score) >= layout.anchorThreshold { return true }
            }
        }
        return false
    }
}

extension GrayScreen {
    /// 只比较小块稳定区域。用亮度归一化互相关适应剧情背景变化。
    func score(_ pattern: [UInt8], x: Int, y: Int, tolerance: Int = 1) -> Float {
        bestMatch(pattern, x: x, y: y, tolerance: tolerance).score
    }

    func bestMatch(_ pattern: [UInt8], x: Int, y: Int, tolerance: Int, columns: Int? = nil) -> (score: Float, x: Int, y: Int) {
        let edge = columns ?? Int(Double(pattern.count).squareRoot())
        let rows = pattern.count / edge
        let n = Float(pattern.count)
        let avg = pattern.reduce(Float(0)) { $0 + Float($1) } / n
        let centered = pattern.map { Float($0) - avg }
        let templateNorm = centered.reduce(Float(0)) { $0 + $1 * $1 }
        var best: (score: Float, x: Int, y: Int) = (-1, x, y)
        for top in (y - rows / 2 - tolerance)...(y - rows / 2 + tolerance) {
            for left in (x - edge / 2 - tolerance)...(x - edge / 2 + tolerance) {
                guard top >= 0, left >= 0, top + rows <= height, left + edge <= width else { continue }
                var sum: Float = 0, sum2: Float = 0, dot: Float = 0
                for row in 0..<rows {
                    for col in 0..<edge {
                        let pixel = Float(data[(top + row) * width + left + col])
                        sum += pixel
                        sum2 += pixel * pixel
                        dot += pixel * centered[row * edge + col]
                    }
                }
                let norm = sum2 - sum * sum / n
                if norm > 64 * n {
                    let score = dot / (templateNorm * norm).squareRoot()
                    if score > best.score { best = (score, left + edge / 2, top + rows / 2) }
                }
            }
        }
        return best
    }

    func captionSignature(in rect: CGRect) -> String? {
        let area = rect.scaled(to: CGSize(width: width, height: height)).integral
        var counts = [Int](repeating: 0, count: 16)
        let startX = Int(area.minX)
        for y in max(2, Int(area.minY))..<min(height - 2, Int(area.maxY)) {
            for x in max(2, startX)..<min(width - 2, Int(area.maxX)) {
                // 白字的细笔画横向或纵向都有深色描边。过滤服装、灯光等大块亮色。
                let index = y * width + x
                let value = data[index]
                guard value > 175 else { continue }
                let horizontal = max(data[index - 2], data[index + 2])
                let vertical = max(data[index - 2 * width], data[index + 2 * width])
                if min(horizontal, vertical) < value - 60 {
                    counts[(x - startX) * 16 / Int(area.width)] += 1
                }
            }
        }
        // 只挡住全空的转场。首批笔画即可推进，不等字幕打完或两帧内容相同。
        guard counts.reduce(0, +) >= 12 else { return nil }
        return counts.map { String($0 / 24) }.joined(separator: "-")
    }
}

extension GrayScreen {
    func iconRows(_ pattern: [UInt8], column: Int, area: CGRect, threshold: Float) -> [CGPoint] {
        var rows: [CGPoint] = []
        let lower = Int(area.minY * CGFloat(height)), upper = Int(area.maxY * CGFloat(height))
        for y in stride(from: lower, through: upper, by: 3) {
            if let last = rows.last, CGFloat(y) - last.y * CGFloat(height) < 14 { continue }
            // 先找浅色笔画，再完整匹配气泡或交互图标。
            let offset = (y - 3) * width + column
            guard data[offset - 2] > 155 || data[offset] > 155 || data[offset + 2] > 155 else { continue }
            let hit = bestMatch(pattern, x: column, y: y, tolerance: 3)
            if hit.score >= threshold {
                rows.append(CGPoint(x: CGFloat(hit.x) / CGFloat(width), y: CGFloat(hit.y) / CGFloat(height)))
            }
        }
        return rows
    }
}

extension GrayScreen {
    /// 先用局部对比度排除没有字形的区域。白底深字与深底白字都保留。
    func hasEdges(in area: CGRect) -> Bool {
        let rect = area.scaled(to: CGSize(width: width, height: height)).integral
        var edges = 0
        for y in max(1, Int(rect.minY))..<min(height-1, Int(rect.maxY)) {
            for x in max(1, Int(rect.minX))..<min(width-1, Int(rect.maxX)) {
                let i = y * width + x
                if abs(Int(data[i-1]) - Int(data[i+1])) > 38 ||
                    abs(Int(data[i-width]) - Int(data[i+width])) > 38 {
                    edges += 1
                    if edges >= 16 { return true }
                }
            }
        }
        return false
    }
}
