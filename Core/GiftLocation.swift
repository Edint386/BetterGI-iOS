import CoreGraphics
import Foundation

public extension Settings {
    func giftReady(on screen: CGSize) -> Bool {
        guard min(screen.width, screen.height) > 0 else { return false }
        let ratio = Double(max(screen.width, screen.height) / min(screen.width, screen.height))
        return tools.learned.contains { mark in
            mark.supports(ratio) && mark.boundPage.map(tools.giftPages.contains) == true
        }
    }
}

/// Only a marked column on an explicitly named free-reward page. No gesture
/// scrolls into new content and a receipt is not reused on another page.
struct GiftLocation: Sendable, Equatable {
    static let limit = 30
    static let minimumScore = 0.93
    let page: String
    let point: CGPoint

    func matches(_ current: String, _ candidate: CGPoint) -> Bool {
        page == current && abs(point.x - candidate.x) <= 0.02 && abs(point.y - candidate.y) <= 0.03
    }

    static func find(in gray: GrayScreen, words: [Label], settings: Settings,
                     context: ScanContext, layout: Layout) -> [Label] {
        let f = settings.tools
        guard f.claimAll, f.claimGifts, context.claimedGifts.count < limit else { return [] }
        let pages = Set(f.giftPages)
        let titles = words.filter { DailyPanels.header.contains($0.rect.middle) && pages.contains($0.text) }
        guard titles.count == 1, let title = titles.first, title.confidence >= layout.minConfidence else { return [] }
        let marks = f.learned.filter {
            $0.boundPage == title.text && $0.supports(Double(gray.width)/Double(gray.height))
        }
        let area = ControlRole.claimGift.region
        guard marks.count == 1, let mark = marks.first, area.contains(mark.center), mark.pixels.count == 400
        else { return [] }
        let x = Int((mark.center.x * CGFloat(gray.width)).rounded())
        let range = Int(area.minY * CGFloat(gray.height))...Int(area.maxY * CGFloat(gray.height))
        let hits = gray.columnHits(mark.pixels, columns: 20, column: x, range: range, threshold: Float(minimumScore))
        return hits.compactMap { spot in
            let rect = gray.normalized(x:spot.x, y:spot.y, columns:20, lines:20)
            guard area.contains(rect.middle),
                  !context.claimedGifts.contains(where: { $0.matches(title.text,rect.middle) }),
                  !words.contains(where: {
                      $0.rect.intersects(rect) || (abs($0.rect.midY - rect.midY) < 0.035 &&
                        Detector.containsAny($0.text, ["已领取","不可领取","预览","未完成","已完成领取","明日"]))
                  }) else { return nil }
            return Label(mark.role.title, min(1,Double(spot.score)), rect)
        }.sorted { $0.rect.midY < $1.rect.midY }
    }
}
