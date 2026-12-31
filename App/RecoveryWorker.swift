import Foundation
import TouchCore

/// The native function borrows this context for exactly one blocking call on our worker.
/// Only short UI events cross the queue. The Keychain record never reaches view state.
final class RecoveryWorker: @unchecked Sendable {
    enum Action: Int32 { case pair = 1, test, restore }
    enum Event { case publish(LocalAdvertisement), pin(String), authenticated, mounting }

    private let lock = NSLock()
    private var cancelled = false
    private let update: @MainActor (Event) -> Void
    private static let queue = DispatchQueue(label: "app.bettergi.recovery", qos: .userInitiated)

    init(update: @escaping @MainActor (Event) -> Void) {
        self.update = update
    }

    func cancel() { lock.withLock { cancelled = true } }
    private var stopped: Bool { lock.withLock { cancelled } }

    func execute(_ action: Action, port: UInt16) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            Self.queue.async { [self] in
                do {
                    guard !stopped else { throw RecoveryIssue.cancelled }
                    var secret = try LocalPairingRecord.read()
                    defer { secret.resetBytes(in: 0..<secret.count) }
                    if action != .pair && secret.isEmpty { throw RecoveryIssue.record }
                    let directory = RecoveryStorage.directory(try DeveloperImage.bundled()).path
                    let result: Int32 = secret.withUnsafeBytes { bytes in
                        bgi_recovery_run(action.rawValue, bytes.bindMemory(to: UInt8.self).baseAddress,
                                         bytes.count, port, directory, { context, code, buffer, count in
                            guard let context else { return false }
                            let item = Unmanaged<RecoveryWorker>.fromOpaque(context).takeUnretainedValue()
                            return item.receive(code, buffer: buffer, count: count)
                        }, Unmanaged.passUnretained(self).toOpaque())
                    }
                    guard result == 0 else { throw RecoveryIssue(rawValue: result) ?? .internalError }
                    done.resume()
                } catch { done.resume(throwing: error) }
            }
        }
    }

    private func receive(_ code: Int32, buffer: UnsafePointer<UInt8>?, count: Int) -> Bool {
        guard !stopped else { return false }
        let event: Event
        switch code {
        case 0: return true
        case 1:
            guard let buffer, (1...8192).contains(count),
                  let info = try? JSONDecoder().decode(LocalAdvertisement.self,
                                                       from: Data(bytes: buffer, count: count)) else { return false }
            event = .publish(info)
        case 2:
            guard let buffer, (1...32).contains(count),
                  let pin = String(bytes: UnsafeBufferPointer(start: buffer, count: count), encoding: .utf8)
            else { return false }
            event = .pin(pin)
        case 3:
            guard let buffer, (17...32768).contains(count) else { return false }
            var secret = Data(bytes: buffer, count: count)
            defer { secret.resetBytes(in: 0..<secret.count) }
            return LocalPairingRecord.save(secret)
        case 4: event = .authenticated
        case 5: event = .mounting
        default: return false
        }
        DispatchQueue.main.async { [weak self] in
            if let self, !self.stopped { self.update(event) }
        }
        return true
    }
}
