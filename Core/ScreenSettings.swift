import Foundation
import CoreGraphics

public extension Settings {
    static let betterGIDrops: Set<String> = {
        guard let url = Bundle.module.url(forResource: "BetterGIDrops", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let names = try? JSONDecoder().decode(Set<String>.self, from: data) else { return [] }
        return names
    }()

    /// Keep the two upstream modes separate. Some materials intentionally belong
    /// to both lists, so a global subtraction would change existing whitelists.
    static let betterGIDeny: Set<String> = {
        guard let url = Bundle.module.url(forResource: "BetterGIDeny", withExtension: "json"),
              let data = try? Data(contentsOf:url), let list = try? JSONDecoder().decode([String].self,from:data)
        else { return [] }
        return Set(list.map(Detector.clean))
    }()

    static let betterGIFuzzy: [String:String] = {
        guard let url = Bundle.module.url(forResource: "BetterGIFuzzy", withExtension: "json"),
              let data = try? Data(contentsOf:url), let source = try? JSONDecoder().decode([String:String].self,from:data)
        else { return [:] }
        return Dictionary(uniqueKeysWithValues: source.map { (Detector.clean($0.key), Detector.clean($0.value)) })
    }()

    /// Each 〇 must represent exactly one character. Ambiguous and disallowed names stay excluded.
    static func fuzzyDrop(_ name:String, allowed:Set<String>) -> String? {
        guard !name.isEmpty, !betterGIDeny.contains(name), !betterGIDrops.contains(name) else { return nil }
        var matched: String?
        for (pattern, canonical) in betterGIFuzzy where pattern.count == name.count && allowed.contains(canonical) {
            guard zip(pattern,name).allSatisfy({ $0 == "〇" || $0 == $1 }) else { continue }
            if matched != nil && matched != canonical { return nil }
            matched = canonical
        }
        return matched
    }

    /// 老版本已自定义过名单的用户保留原范围。内置名单可独立关闭，绝不改写个人条目。
    var useBetterGIDrops: Bool {
        get { betterGIDropsEnabled ?? (allowedItems == Layout.standard.defaultItems) }
        set { betterGIDropsEnabled = newValue }
    }

    mutating func resolvePickupDefaults() {
        if betterGIDropsEnabled == nil { betterGIDropsEnabled = useBetterGIDrops }
    }

    var pickupNames: Set<String> {
        var result = useBetterGIDrops ? Self.betterGIDrops : []
        result.formUnion(allowedItems.map(Detector.clean))
        result.subtract(basics.excludedItems.map(Detector.clean))
        return result
    }

    var useCloudWorld: Bool {
        get { cloudWorldEnabled ?? true }
        set { cloudWorldEnabled = newValue }
    }

    func cloudWorldAvailable(on screen: CGSize) -> Bool {
        guard Layout.supportsDuoDialogue(screen) else { return false }
        #if targetEnvironment(simulator)
        if region == .fixture { return true }
        #endif
        return region == .chinaCloud
    }

    func manualAnchor(_ role: AnchorRole, for size: CGSize) -> Anchor? {
        if let recent = anchors[role], recent.supports(size) { return recent }
        return otherAnchors?.first { $0.role == role && $0.supports(size) }
    }

    func usesPreset(_ role: AnchorRole, for size: CGSize) -> Bool {
        switch role {
        case .world:
            return useCloudWorld && cloudWorldAvailable(on: size) && manualAnchor(.world, for: size) == nil
        case .dialogue, .choice:
            return innerScreenPreset && Layout.supportsDuoDialogue(size)
        }
    }

    func hasMarker(_ role: AnchorRole, for size: CGSize) -> Bool {
        usesPreset(role, for: size) || manualAnchor(role, for: size) != nil
    }

    mutating func saveAnchor(_ anchor: Anchor) {
        let role = anchor.role
        let size = CGSize(width: anchor.aspect, height: 1)
        var saved = otherAnchors ?? []
        saved.removeAll { $0.role == role && $0.supports(size) }
        if let previous = anchors[role], !previous.supports(size) { saved.append(previous) }
        anchors[role] = anchor
        otherAnchors = saved.isEmpty ? nil : saved
    }

    mutating func removeAnchor(_ role: AnchorRole, for size: CGSize) {
        var saved = otherAnchors ?? []
        saved.removeAll { $0.role == role && $0.supports(size) }
        if anchors[role]?.supports(size) == true {
            anchors[role] = nil
            if let index = saved.firstIndex(where: { $0.role == role }) {
                anchors[role] = saved.remove(at: index)
            }
        }
        otherAnchors = saved.isEmpty ? nil : saved
    }

    mutating func clearAnchors() {
        anchors.removeAll()
        otherAnchors = nil
        tools.learned.removeAll()
    }
}
