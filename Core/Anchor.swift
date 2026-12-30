import Foundation
import CoreGraphics

/// 只保存灰度图标块、横屏比例和标记中心。截图不会写入应用目录。
public struct Anchor: Codable, Sendable {
    public let role: AnchorRole
    public let center: CGPoint
    public let aspect: Double
    let patch: [Float]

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

    func match(_ anchor: Anchor, layout: Layout, near: Double? = nil) throws -> Bool {
        guard abs(Double(width) / Double(height) / anchor.aspect - 1) < 0.02 else {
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
        let edge = Int(Double(pattern.count).squareRoot())
        let n = Float(pattern.count)
        let avg = pattern.reduce(Float(0)) { $0 + Float($1) } / n
        let centered = pattern.map { Float($0) - avg }
        let templateNorm = centered.reduce(Float(0)) { $0 + $1 * $1 }
        var best: Float = -1
        for top in (y - edge / 2 - tolerance)...(y - edge / 2 + tolerance) {
            for left in (x - edge / 2 - tolerance)...(x - edge / 2 + tolerance) {
                guard top >= 0, left >= 0, top + edge <= height, left + edge <= width else { continue }
                var sum: Float = 0, sum2: Float = 0, dot: Float = 0
                for row in 0..<edge {
                    for col in 0..<edge {
                        let pixel = Float(data[(top + row) * width + left + col])
                        sum += pixel
                        sum2 += pixel * pixel
                        dot += pixel * centered[row * edge + col]
                    }
                }
                let norm = sum2 - sum * sum / n
                if norm > 64 * n { best = max(best, dot / (templateNorm * norm).squareRoot()) }
            }
        }
        return best
    }

    func captionSignature(in rect: CGRect) -> String? {
        let area = rect.scaled(to: CGSize(width: width, height: height)).integral
        var counts = [Int](repeating: 0, count: 16)
        let startX = Int(area.minX)
        for y in Int(area.minY)..<Int(area.maxY) {
            for x in startX..<Int(area.maxX) where data[y * width + x] > 185 {
                counts[(x - startX) * 16 / Int(area.width)] += 1
            }
        }
        guard counts.reduce(0, +) > 45, counts.filter({ $0 > 3 }).count >= 2 else { return nil }
        return counts.map { String($0 / 24) }.joined(separator: "-")
    }
}

extension GrayScreen {
    func bubbleRows(_ pattern: [UInt8], column: Int, area: CGRect, threshold: Float) -> [CGFloat] {
        var rows: [CGFloat] = []
        let lower = Int(area.minY * CGFloat(height)), upper = Int(area.maxY * CGFloat(height))
        for y in stride(from: lower, through: upper, by: 3) {
            if let last = rows.last, CGFloat(y) - last * CGFloat(height) < 14 { continue }
            // 气泡上缘为浅色。先过滤暗背景，余下的位置再比较完整图案。
            guard data[(y - 3) * width + column] > 165 else { continue }
            if score(pattern, x: column, y: y, tolerance: 2) >= threshold {
                rows.append(CGFloat(y) / CGFloat(height))
            }
        }
        return rows
    }
}
