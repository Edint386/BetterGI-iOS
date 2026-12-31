import CoreGraphics
import CoreText
import Foundation

/// A second look at an existing interaction row, never a search for clickable
/// text in the scene. The caller still checks the world HUD, mode and item list.
enum WorldText {
    private static let decorations = Set("•·●○◆◇▸►,")
    private static let cell = 20

    static func refine(
        _ labels: [Label], in image: CGImage, settings: Settings, layout: Layout,
        chestRows: [CGPoint]? = nil
    ) throws -> [Label] {
        var result = labels
        for (i, line) in labels.enumerated() {
            let rect = line.rect
            guard (0.014...0.062).contains(rect.height),
                  layout.rect(layout.pickup).contains(rect.middle),
                  !Detector.containsAny(line.text, layout.sensitiveTerms),
                  !labels.enumerated().contains(where: {
                      $0.offset != i && abs($0.element.rect.midY - rect.midY) < rect.height / 2
                  }) else { continue }
            if settings.basics.chests,
               line.confidence < layout.minConfidence || !layout.chestNames.contains(line.text),
               chestRows?.contains(where: { abs($0.y - rect.midY) < 0.02 }) ?? true,
               let confirmed = chest(line, in: image, layout: layout) {
                result[i] = confirmed
                continue
            }
            // Vision sometimes reads the left-hand item icon as a bullet. Only an
            // actual gap in the pixels may separate it from a whitelisted item.
            guard (settings.pickupEnabled || settings.basics.investigate), chestRows == nil,
                  let first = line.text.first, decorations.contains(first) else { continue }
            let name = String(line.text.dropFirst())
            let investigate = name == "调查" && settings.basics.investigate
            let item = settings.pickupEnabled && name.count >= 2 && settings.pickupNames.contains(name) &&
                !Detector.containsAny(name, layout.excludedInteractions)
            guard (investigate || item),
                  let ink = Ink(image, rect: rect), let piece = ink.separatedName(),
                  piece.minX > rect.minX, piece.midX >= rect.midX,
                  abs(piece.midY - rect.midY) < rect.height * 0.35 else { continue }
            let area = piece.insetBy(dx: -0.003, dy: -0.009).intersection(layout.rect(layout.pickup))
            let again = try Detector.read(image, in: area, vocabulary: [name], verifyButton: true)
            if again.count == 1, let match = again.first, match.confidence >= layout.minConfidence,
               match.text == name, match.rect.contains(piece.middle), piece.contains(match.rect.middle) {
                result[i] = match
            }
        }
        return result
    }

    /// OCR must supply the chest type and the start of the word 宝箱. An uncertain
    /// last character alone does not qualify. Check all glyphs against the image.
    static func chest(_ line: Label, in image: CGImage, layout: Layout) -> Label? {
        let raw = line.text
        guard (3...5).contains(raw.count), raw.contains("宝"),
              let ink = Ink(image, rect: line.rect, missingEnd: raw.hasSuffix("宝")),
              let word = ink.wholeWord() else { return nil }
        let names = layout.chestNames.filter { name in
            let prefix = String(name.prefix(2))
            return [prefix + "宝",prefix + "的宝"].contains { prefix in
                raw.hasPrefix(prefix) && raw.count - prefix.count <= 1
            }
        }
        let matches = names.compactMap { name -> Label? in
            guard let score = score(word, name: name), score >= 0.70 else { return nil }
            return Label(name, score, ink.normalized(word))
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private static let templates: [String: [[Float]]] = {
        var result: [String: [[Float]]] = [:]
        for name in Layout.standard.chestNames {
            for face in ["PingFangSC-Medium", "PingFangSC-Semibold"] {
                let font = CTFontCreateWithName(face as CFString, 44, nil)
                let attrs: [NSAttributedString.Key: Any] = [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
                ]
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: name, attributes: attrs))
                let w = 44 * name.count + 16
                guard let ctx = CGContext(data: nil, width: w, height: 64, bitsPerComponent: 8, bytesPerRow: w,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { continue }
                ctx.textPosition = CGPoint(x: 8, y: 16)
                CTLineDraw(line, ctx)
                guard let image = ctx.makeImage(),
                      let ink = Ink(image, rect: CGRect(x: 0, y: 0, width: 1, height: 1)),
                      let word = ink.wholeWord(), let sample = signature(word, count: name.count) else { continue }
                result[name, default: []].append(sample)
            }
        }
        return result
    }()

    private static func signature(_ word: CGImage, count: Int) -> [Float]? {
        let width = cell * count
        guard let ctx = CGContext(data: nil, width: width, height: cell, bitsPerComponent: 8, bytesPerRow: width,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let bytes = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(word, in: CGRect(x: 0, y: 0, width: width, height: cell))
        var vector = [Float]()
        vector.reserveCapacity(width * cell)
        for glyph in 0..<count {
            let start = vector.count
            for row in 0..<cell {
                let p = row * width + glyph * cell
                for x in 0..<cell { vector.append(Float(bytes[p+x])) }
            }
            let mean = vector[start...].reduce(0, +) / Float(cell * cell)
            let length = vector[start...].reduce(Float.zero) { $0 + ($1 - mean) * ($1 - mean) }.squareRoot()
            guard length > Float(18 * cell) else { return nil }
            for i in start..<vector.count { vector[i] = (vector[i] - mean) / length }
        }
        return vector
    }

    private static func score(_ word: CGImage, name: String) -> Double? {
        let count = name.count
        let aspect = Double(word.width) / Double(count * word.height)
        guard (0.60...1.30).contains(aspect), let sample = signature(word, count: count) else { return nil }
        return templates[name]?.map { reference in
            var weakest: Float = 1
            for i in 0..<count {
                let start = i * cell * cell
                var dot: Float = 0
                for k in start..<(start + cell * cell) { dot += sample[k] * reference[k] }
                weakest = min(weakest, dot)
            }
            return Double(weakest)
        }.max()
    }

    private struct Ink {
        let crop: CGImage
        let region, bounds: CGRect
        let size: CGSize
        let columns: [Int]

        init?(_ source: CGImage, rect: CGRect, missingEnd: Bool = false) {
            size = CGSize(width: source.width, height: source.height)
            var box = rect.scaled(to: size)
            if missingEnd { box.size.width += box.height }
            let padded = box.insetBy(dx: -box.height * 0.45, dy: -box.height * 0.15).integral
                .intersection(CGRect(origin: .zero, size: size))
            guard padded.width >= 12, padded.height >= 10,
                  let pic = source.cropping(to: padded) else { return nil }
            let w = pic.width, h = pic.height
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
                  let bytes = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            ctx.draw(pic, in: CGRect(x: 0, y: 0, width: w, height: h))
            var counts = [Int](repeating: 0, count: w)
            var top = h, bottom = -1
            for y in 0..<h {
                var count = 0
                for x in 0..<w where bytes[y*w+x] >= 150 { counts[x] += 1; count += 1 }
                if count >= 2 { top = min(top,y); bottom = y }
            }
            guard bottom - top >= 8,
                  let left = counts.firstIndex(where: { $0 >= 2 }),
                  let right = counts.lastIndex(where: { $0 >= 2 }),
                  left > 0, right < w - 1, right > left else { return nil }
            bounds = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
            region = padded
            crop = pic
            columns = counts
        }

        func wholeWord() -> CGImage? { crop.cropping(to: bounds) }
        func normalized(_ word: CGImage) -> CGRect {
            CGRect(x: (region.minX + bounds.minX) / size.width, y: (region.minY + bounds.minY) / size.height,
                   width: CGFloat(word.width) / size.width, height: CGFloat(word.height) / size.height)
        }

        func separatedName() -> CGRect? {
            var gap = 0
            let left = Int(bounds.minX)
            for x in left..<Int(bounds.maxX) {
                if columns[x] <= 1 { gap += 1; continue }
                if CGFloat(gap) >= bounds.height * 0.30 {
                    guard CGFloat(x - gap - left) <= bounds.height * 1.2,
                          bounds.maxX - CGFloat(x) > bounds.height * 1.2 else { return nil }
                    return CGRect(x: (region.minX + CGFloat(x)) / size.width, y: (region.minY + bounds.minY) / size.height,
                                  width: (bounds.maxX - CGFloat(x)) / size.width, height: bounds.height / size.height)
                }
                gap = 0
            }
            return nil
        }
    }
}
