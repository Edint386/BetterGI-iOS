import Accelerate
import CoreGraphics
import Foundation

/// A negative preflight for expensive hangout OCR. A hit only permits a text read.
/// The per-line marker, vocabulary, ambiguity and policy checks are still required.
struct MarkerSearch {
    struct Filter {
        let width, height: Int
        let samples: [UInt8]
        let kernel: [Float]
        let minimumDot: Float
        let minimumInk: Int

        init?(_ mark: Hangout.Mark) {
            let w = mark.width
            guard w > 0, !mark.pixels.isEmpty, mark.pixels.count.isMultiple(of: w) else { return nil }
            let h = mark.pixels.count / w
            let n = Float(mark.pixels.count)
            let mean = mark.pixels.reduce(Float.zero) { $0 + Float($1) } / n
            let centered = mark.pixels.map { Float($0) - mean }
            let norm = centered.reduce(Float.zero) { $0 + $1 * $1 }.squareRoot()
            guard norm > 0 else { return nil }
            // vDSP_imgfir requires odd kernel dimensions. Pad on the right and bottom
            // so the center convention agrees with GrayScreen.bestMatch.
            var values = [Float](repeating: 0, count: (w | 1) * (h | 1))
            for y in 0..<h {
                for x in 0..<w { values[y * (w | 1) + x] = centered[y * w + x] / norm }
            }
            samples = mark.pixels
            width = w
            height = h
            kernel = values
            minimumDot = 0.72 * 8 * n.squareRoot()
            minimumInk = mark.pixels.filter { $0 > 130 }.count / 3
        }
    }

    /// Returns true if the band could contain an icon accepted by the final 0.76 match.
    /// Use a lower threshold so that rounding never excludes a borderline candidate.
    static func possible(
        _ filters: [Filter], in gray: GrayScreen, area: CGRect,
        ignoring verified: [CGPoint] = []
    ) -> Bool {
        // Include the full line search tolerance, including icons just outside the OCR box.
        let frame = area.scaled(to: CGSize(width: gray.width, height: gray.height))
        let band = Int(frame.minY.rounded(.down)) - 4...Int(frame.maxY.rounded(.up)) + 4
        let sideMargin = (filters.map(\.width).max() ?? 0) / 2 + 17
        let minX = Int(frame.minX) - sideMargin
        let maxX = Int(frame.maxX) + sideMargin
        guard !filters.isEmpty else { return false }
        let margin = (filters.map(\.height).max() ?? 0) / 2
        let start = max(0, band.lowerBound - margin)
        let end = min(gray.height, band.upperBound + margin + 1)
        guard start < end else { return false }
        let cols = (gray.width + 4) & ~3
        let lines = end - start + 1
        let stride = cols + 1
        var sums = [SIMD2<Double>](repeating: .zero, count: stride * (lines + 1))
        var pixels = [Float](repeating: 0, count: cols * lines)
        var dots = pixels
        for y in 0..<(lines - 1) {
            var running = SIMD2<Double>.zero
            for x in 0..<gray.width {
                let v = Double(gray.data[(y + start) * gray.width + x])
                running += SIMD2(v, v * v)
                let offset = (y + 1) * stride + x + 1
                sums[offset] = sums[offset - stride] + running
                pixels[y * cols + x] = Float(v)
            }
        }
        for filter in filters {
            let w = filter.width
            let h = filter.height
            guard w <= gray.width && h < lines else { continue }
            vDSP_imgfir(
                pixels, vDSP_Length(lines), vDSP_Length(cols), filter.kernel, &dots,
                vDSP_Length(h | 1), vDSP_Length(w | 1))
            let count = Double(w * h)
            let top = max(0, band.lowerBound - start - h / 2)
            let bottom = min(lines - 1 - h, band.upperBound - start - h / 2)
            guard top <= bottom else { continue }
            let left = max(0, minX - w / 2)
            let right = min(gray.width - w, maxX - w / 2)
            guard left <= right else { continue }
            for y in top...bottom {
                let first = (y + h / 2) * cols + w / 2
                for x in left...right {
                    let dot = dots[first + x]
                    guard dot >= filter.minimumDot else { continue }
                    let a = y * stride + x
                    let b = a + h * stride
                    let s = (sums[b + w] - sums[b]) - (sums[a + w] - sums[a])
                    let energy = s.y - s.x * s.x / count
                    guard Double(dot * dot) >= 0.72 * 0.72 * energy else { continue }
                    let cx = x + w / 2
                    let cy = start + y + h / 2
                    let hit = gray.bestMatch(filter.samples, x: cx, y: cy, tolerance: 0, columns: w)
                    guard hit.score > 0.76 else { continue }
                    // InnerScreen already reads the complete text beside these exact bubbles.
                    if verified.contains(where: {
                        abs($0.x * CGFloat(gray.width) - CGFloat(cx)) <= 3
                            && abs($0.y * CGFloat(gray.height) - CGFloat(cy)) <= 3
                    }) { continue }
                    // Dark scenery can correlate with the silhouette of a faint check mark.
                    // When an ordinary bubble is already certain, a second, borderline
                    // match also needs some of the icon's light ink to justify a full scan.
                    if !verified.isEmpty && hit.score < 0.80 {
                        var ink = 0
                        for line in 0..<h {
                            let start = (y + line) * cols + x
                            for i in start..<(start+w) where pixels[i] > 130 { ink += 1 }
                        }
                        if ink < filter.minimumInk { continue }
                    }
                    return true
                }
            }
        }
        return false
    }
}
