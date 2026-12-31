import Foundation

/// Short-lived diagnostic samples. Deliberately no game text, absolute dates, screenshots or device IDs.
public struct ResponseHistory: Sendable {
    public struct Entry: Identifiable, Equatable, Sendable {
        public let id: Int
        public let kind: ActionKind
        public let readMS: Int
        public let analysisMS: Int
        public let deliveryMS: Int?
        public let reused: Bool
        public var totalMS: Int { readMS + analysisMS + (deliveryMS ?? 0) }
    }

    public private(set) var entries: [Entry] = []
    public private(set) var reusedFrames = 0
    private var serial = 0
    public init() {}

    public mutating func reusedFrame() { reusedFrames += 1 }

    /// Use boundaries from a single frame. Subtract the rounded endpoints so the
    /// individual values always add up to the same elapsed time as the total.
    public mutating func record(
        _ kind: ActionKind, start: Double, received: Double, analyzed: Double,
        delivered: Double?, reused: Bool
    ) {
        let finish = delivered ?? analyzed
        guard start <= received, received <= analyzed, analyzed <= finish, finish.isFinite,
            start.isFinite, (finish - start) < 86_400
        else { return }
        func elapsed(_ end: Double) -> Int { Int(((end - start) * 1000).rounded()) }
        let read = elapsed(received)
        let ready = elapsed(analyzed)
        serial += 1
        let item = Entry(
            id: serial, kind: kind, readMS: read, analysisMS: ready - read,
            deliveryMS: delivered.map { elapsed($0) - ready }, reused: reused)
        entries.insert(item, at: 0)
        if entries.count > 8 { entries.removeLast() }
    }
}
