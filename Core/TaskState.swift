import CoreGraphics
import Foundation

/// Carries only confirmed, short-lived steps into the next scan. A preview is never proof of delivery.
public struct ScanContext: Equatable, Sendable {
    var preceding: ActionKind?
    var subject = ""
    var recentDialogue = false
    var menuTried = false
    var passTried = false
    var bagTried = false
    var potBagTried = false
    var potUsed = false
    var claimedGifts = [GiftLocation]()
    var chestMoves = 0
    var triedPickupAll = false
    var foodReady = true
    var recoveryReady = true
    var blockedMembers = Set<String>()
    var cookLock: CookLock?
    var readSkills = false
    public init() {}
}

public enum SpeechState: Sendable { case unavailable, speaking, quiet }

struct TaskState: Sendable {
    private var lastStep: (kind: ActionKind, name: String, at: Double)?
    private var recentStory = -Double.infinity
    private var opened = Set<ActionKind>()
    private var usedMembers = Set<String>()
    private var lastFood = -Double.infinity
    private var lastDaily = -Double.infinity
    private var lastMovement = -Double.infinity
    private var pickupAllAt: Double?
    private var emptyWorldFrames = 0
    private var moves = 0
    private var lastCook = -Double.infinity
    private var awaitingCast = false
    private var idleFishingFrames = 0
    private var submitted = Set<String>()
    private var claimedGifts = [GiftLocation]()
    private var steps: [ActionKind: Double] = [:]
    var cooking = CookHistory()
    private var cookLock: CookLock?
    private var lastSkillRead = -Double.infinity

    init(lastFoodTime: TimeInterval = -.infinity) { lastFood = lastFoodTime }

    mutating func interrupt() {
        recentStory = -.infinity
        lastStep = nil
        breakSequence()
    }

    mutating func breakSequence() {
        // A long OCR operation is not an application switch. Delivered actions keep their
        // individual expiry. interrupt() still discards them on every genuine context change.
        cooking.reset()
        idleFishingFrames = 0
        emptyWorldFrames = 0
        cookLock = nil
        lastSkillRead = -.infinity
    }

    func context(at time: Double, settings: Settings) -> ScanContext {
        var view = ScanContext()
        if let lastStep, (0..<15).contains(time - lastStep.at) {
            view.preceding = lastStep.kind
            view.subject = lastStep.name
        }
        view.recentDialogue = (0..<12).contains(time - recentStory)
        view.menuTried = opened.contains(.openMenu)
        view.passTried = opened.contains(.openPass)
        view.bagTried = opened.contains(.openBag)
        view.potBagTried = opened.contains(.openPotBag)
        view.potUsed = opened.contains(.potTravel)
        view.claimedGifts = claimedGifts
        view.chestMoves = moves
        view.triedPickupAll = pickupAllAt != nil
        view.foodReady = time - lastFood >= 60 * Double(max(1, settings.tools.foodMinutes))
        view.recoveryReady = time - lastFood >= Double(max(10, settings.tools.recoverySeconds))
        view.blockedMembers = usedMembers
        view.cookLock = cookLock
        view.readSkills = settings.tools.cooldowns && time - lastSkillRead >= 0.72
        return view
    }

    func pickupRefreshDelay(at time: Double) -> Double {
        guard let sent = pickupAllAt else { return 0 }
        return max(0, sent + 0.45 - time)
    }

    mutating func observe(_ obs: Observation, at time: Double) {
        if awaitingCast {
            idleFishingFrames = obs.fishingIdle ? idleFishingFrames + 1 : 0
            if idleFishingFrames >= 2 { awaitingCast = false }
        }
        if pickupAllAt != nil {
            // Only re-arm after the whole list actually disappears from the world.
            // An app switch or a single frame of a fading list is not enough.
            if obs.hasWorldAnchor && !obs.interactionIconVisible && obs.items.isEmpty {
                emptyWorldFrames += 1
                if emptyWorldFrames >= 2 { pickupAllAt = nil; emptyWorldFrames = 0 }
            } else {
                emptyWorldFrames = 0
            }
        }
        if obs.cooldowns != nil { lastSkillRead = time }
        cookLock = obs.cookLock
        if obs.hasDialogueAnchor || obs.hasIntertitle { recentStory = time }
        if obs.hasWorldAnchor {
            recentStory = -.infinity
            if let action = lastStep, ![.openMenu, .openBag, .openPass, .openPotBag].contains(action.kind) || time - action.at > 2.0
            {
                lastStep = nil
            }
        } else if obs.hasDialogueAnchor {
            lastStep = nil
        }
        if obs.gauge == nil { cooking.reset() }
    }

    mutating func delivered(_ action: Suggestion, at time: Double) {
        steps[action.kind] = time
        lastStep = (action.kind, action.identity, time)
        switch action.kind {
        case .liftRod:
            awaitingCast = true
            idleFishingFrames = 0
        case .pickupAll:
            pickupAllAt = time
            emptyWorldFrames = 0
        case .daily: lastDaily = time
        case .claimGift:
            claimedGifts.append(GiftLocation(page: action.identity, point: action.point))
        case .openMenu, .openPass, .openBag, .openPotBag, .potTravel: opened.insert(action.kind)
        case .mail, .openMail: opened.insert(.openMenu)
        case .battlePass: opened.insert(.openPass)
        case .member: usedMembers.insert(action.identity)
        case .submitMaterial: submitted.insert(action.identity)
        case .useFood:
            lastFood = time
            opened.insert(.openBag)
        case .recovery: lastFood = time
        case .walkChest:
            lastMovement = time
            moves += 1
        case .cook:
            lastCook = time
            cooking.reset()
            cookLock = nil
        default: break
        }
    }

    func reasonToHold(_ action: Suggestion, settings: Settings, now: Double) -> String? {
        let hints = context(at: now, settings: settings)
        if hints.triedPickupAll && action.kind == .pickupAll { return "已点过上方，等待检查剩余物品" }
        switch action.kind {
        case .liftRod where awaitingCast || now - (steps[.liftRod] ?? -.infinity) < 3:
            return "已提竿，等待下一次抛竿"
        case .openPotBag where hints.potBagTried || hints.potUsed: return "本轮已尝试过尘歌壶"
        case .potTravel where hints.potUsed: return "本轮已操作过尘歌壶"
        case .claimGift where claimedGifts.count >= GiftLocation.limit ||
            claimedGifts.contains(where: { $0.matches(action.identity, action.point) }):
            return "本轮已处理该礼物，等待页面更新"
        case .gadgetsTab where hints.preceding != .openPotBag: return "等待本轮背包打开"
        case .selectPot where ![.openPotBag, .gadgetsTab].contains(hints.preceding): return "等待本轮小道具页"
        case .placePot where !SereniteaPot.bagActions.contains(where: { $0 == hints.preceding }):
            return "本轮尚未确认尘歌壶详情"
        case .daily where now - lastDaily < 60: return "本轮已点过每日委托，等领取结果"
        case .cook where now - lastCook < 2.5: return "等待下次手动烹饪"
        case .walkChest where moves >= 2 || now - lastMovement < 1.5: return "已限制靠近次数，等待手动调整"
        case .openMenu where hints.menuTried, .openPass where hints.passTried, .openBag where hints.bagTried:
            return "本轮已尝试进入该页面"
        case .openMail where hints.preceding != .openMenu: return "请从本轮派蒙菜单进入邮件"
        case .useFood where !hints.foodReady: return "食物使用间隔未到"
        case .recovery where !hints.recoveryReady: return "营养袋使用间隔未到"
        case .member where hints.blockedMembers.contains(action.identity): return "已尝试过这个角色"
        case .submitMaterial where submitted.contains(action.identity): return "本轮已交付过这件物品"
        case .placeMaterial where hints.preceding != .selectMaterial || hints.subject != action.identity:
            return "请先核对指定物品"
        case .submitMaterial where hints.preceding != .placeMaterial || hints.subject != action.identity:
            return "本轮尚未放入该物品"
        case .sendExpedition where hints.preceding != .member || hints.subject != action.identity:
            return "本轮尚未选择该角色"
        case .closePage where !hints.recentDialogue: return "没有近期剧情记录"
        default: break
        }
        if [
            .rewardButton, .claimGift, .selectMaterial, .placeMaterial, .duration, .member, .foodTab, .selectFood,
            .expeditionSlot, .sendExpedition, .closePage,
        ].contains(action.kind),
            now - (steps[action.kind] ?? -.infinity) < 1.2
        {
            return "等待页面更新"
        }
        return nil
    }

    func verified(_ action: Suggestion, obs: Observation, settings: Settings, now: Double,
                  layout: Layout = .standard) -> Bool {
        guard obs.taskProof == action, !obs.hasIntertitle, !obs.hasDialogueAnchor,
            reasonToHold(action, settings: settings, now: now) == nil
        else { return false }
        let f = settings.tools
        let world = obs.hasWorldAnchor && obs.page == nil
        let ctx = context(at: now, settings: settings)
        switch action.kind {
        case .openPotBag:
            return world && settings.placesPot && !obs.interactionIconVisible && obs.items.isEmpty &&
                !ctx.potUsed && !ctx.potBagTried && action.identity == "尘歌壶"
        case .gadgetsTab, .selectPot, .placePot:
            return !world && settings.placesPot && ctx.potBagTried && !ctx.potUsed && action.identity == "尘歌壶"
        case .potTravel:
            return world && !ctx.potUsed && SereniteaPot.travel(obs, settings: settings, layout: layout)?.action == action
        case .walkChest: return world && settings.basics.chests && f.walkToChest && action.dragEnd != nil
        case .openMenu: return world && settings.opensMail
        case .openPass: return world && settings.opensPass
        case .openBag: return world && f.foodEnabled && f.openBag && ctx.foodReady
        case .recovery:
            return world && f.lowHealth && ctx.recoveryReady && ControlRole.recovery.region.contains(action.point)
                && f.learned.contains {
                    $0.role == .recovery && abs($0.center.x - action.point.x) < 0.015
                        && abs($0.center.y - action.point.y) < 0.018
                }
        case .openMail: return !world && settings.opensMail && ctx.preceding == .openMenu
        case .rewardButton: return !world && f.claimAll
        case .claimGift:
            return !world && f.claimAll && f.claimGifts && f.giftPages.contains(action.identity) &&
                obs.pageLabels.count == 1 && obs.pageLabels[0].text == action.identity &&
                obs.controls.count == 1 && obs.controls[0].rect == action.rect &&
                obs.controls[0].confidence >= GiftLocation.minimumScore &&
                ControlRole.claimGift.region.contains(action.point) &&
                f.learned.contains { $0.boundPage == action.identity && abs($0.center.x - action.point.x) < 0.015 }
        case .closePage: return !world && f.closePages && ctx.recentDialogue
        case .selectMaterial, .placeMaterial, .submitMaterial:
            return !world && f.materialEnabled && f.turnInItems.map(Detector.clean).contains(action.identity)
        case .duration, .expeditionSlot, .member, .sendExpedition:
            return !world && settings.plansExpeditions
        case .foodTab, .selectFood, .useFood:
            return !world && f.foodEnabled && ctx.foodReady && action.identity == f.foodName
        case .cook: return !world && f.cook && obs.gauge != nil
        default: return false
        }
    }
}

extension Analysis {
    static func task(
        _ base: Observation, _ kind: ActionKind, _ target: Label,
        _ reason: String, identity: String? = nil, drag: CGPoint? = nil
    ) -> Self {
        var obs = base
        let suggestion = Suggestion(
            kind, label: target.text, point: target.rect.middle,
            rect: target.rect, identity: identity, dragEnd: drag)
        obs.taskProof = suggestion
        return Self(observation: obs, action: suggestion, reason: reason)
    }
}
