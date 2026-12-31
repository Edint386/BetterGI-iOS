import Foundation

/// Shared by the capture callback and the serial game reader. Contains timestamps only.
public final class SpeechGate: @unchecked Sendable {
    private let lock = NSLock()
    private var allowed = -Double.infinity
    private var sample = -Double.infinity
    private var lastVoice = -Double.infinity
    private var began = -Double.infinity
    private var quietSince: Double?
    private var version: UInt64 = 0

    public init() {}
    public func arm(at now: Double) {
        lock.withLock {
            if now - allowed > 1.45 {
                reset()
                began = now
            }
            allowed = now
        }
    }
    public func disarm() { lock.withLock { if allowed.isFinite { reset() } } }
    private func reset() {
        version &+= 1
        lastVoice = -.infinity
        sample = -.infinity
        allowed = -.infinity
        began = -.infinity
        quietSince = nil
    }
    public func generation(at now: Double) -> UInt64? {
        lock.withLock { (0...1.45).contains(now - allowed) ? version : nil }
    }
    public func observe(voice: Bool, at time: Double, generation: UInt64) {
        lock.withLock {
            guard version == generation, time >= began, time >= sample, time - allowed <= 1.45 else { return }
            if time - sample > 1.2 { quietSince = nil }
            sample = time
            if voice {
                lastVoice = time
                quietSince = nil
            } else if quietSince == nil {
                quietSince = time
            }
        }
    }
    public func state(at now: Double) -> SpeechState {
        lock.withLock {
            guard (0...1.45).contains(now - allowed), (0...1.2).contains(now - sample) else { return .unavailable }
            guard let quietSince, sample - quietSince >= 0.24, now - lastVoice >= 0.55 else { return .speaking }
            return .quiet
        }
    }
}
