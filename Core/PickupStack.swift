import CoreGraphics
import Foundation

/// Distance above the first label's center, expressed as a fraction of the measured row pitch.
public enum PickupHeight: String, Codable, CaseIterable, Sendable {
    case near, normal, high

    public var title: String {
        switch self {
        case .near: "靠近首行"
        case .normal: "标准"
        case .high: "再高一点"
        }
    }

    var fraction: CGFloat {
        switch self {
        case .near: 0.61
        case .normal: 0.75
        case .high: 0.96
        }
    }
}

extension Settings {
    public var canPickAll: Bool {
        pickupEnabled && tools.lootMode == .batch && basics.excludedItems.isEmpty
    }
}

/// Touch-only shortcut on a centered list. A row must be a known drop, have a verified
/// pickup button and name, or match the colored-loot rule. OCR text on its own is insufficient.
struct PickupStack: Sendable {
    let rows: [Label]
    let pitch: CGFloat
    let trusted: Bool

    private init(rows: [Label], pitch: CGFloat, trusted: Bool) {
        self.rows = rows
        self.pitch = pitch
        self.trusted = trusted
    }

    static func detect(_ obs: Observation, gray: GrayScreen) -> Self? {
        guard obs.hasWorldAnchor, !obs.hasDialogueAnchor, obs.page == nil, !obs.hasIntertitle,
              !obs.interactionIconVisible, (2...6).contains(obs.items.count) else { return nil }
        let rows = obs.items.sorted { $0.rect.midY < $1.rect.midY }
        let top = rows[0].rect.midY
        let bottom = rows[rows.count - 1].rect.midY
        let pitch = (bottom - top) / CGFloat(rows.count - 1)
        // Missing the top (or bottom) row moves the apparent center by half a row.
        guard abs((top + bottom) / 2 - 0.5) < 0.015, (0.059...0.077).contains(pitch),
              !gray.hasPickupButton(at: top - pitch), !gray.hasPickupButton(at: bottom + pitch)
        else { return nil }
        var trusted = true
        for (index, row) in rows.enumerated() {
            guard abs(row.rect.midY - (top + CGFloat(index) * pitch)) < 0.009,
                  (0.610...0.651).contains(row.rect.minX),
                  (0.014...0.050).contains(row.rect.height),
                  row.rect.maxX < 0.812 else { return nil }
            if !obs.verifiedWorldRows.contains(row) {
                guard obs.visibleDrops.contains(row) || obs.immediateLoot.contains(row) else { return nil }
                trusted = false
            }
        }
        return Self(rows: rows, pitch: pitch, trusted: trusted)
    }

    func analysis(_ obs: Observation, height: PickupHeight) -> Analysis {
        let first = rows[0].rect
        let x = min(first.midX, 0.715)
        let y = first.midY - pitch * height.fraction
        let target = CGRect(x: x - 0.020, y: y - 0.006, width: 0.040, height: 0.012)
        let key = rows.map(\.text).joined(separator: "\u{1F}")
        let action = Suggestion(.pickupAll, label: "全拾取 · \(rows.count) 行", point: target.middle,
                                rect: target, identity: key)
        return Analysis(observation: obs, action: action, reason: "已核对连续掉落行，点首行上方一次")
    }
}
