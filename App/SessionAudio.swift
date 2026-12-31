// Adapted from Poki Runtime/KeepAlive.swift, 2026-12-31. See Vendor/Poki/NOTICE.md.
import AVFoundation
import Foundation

/// 一个任务只持有一个混音引擎。使用零采样，不申请麦克风，不操作系统音量。
@MainActor
final class SessionAudio {
    private let session = AVAudioSession.sharedInstance()
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var observers = [NSObjectProtocol]()
    private var engineObserver: NSObjectProtocol?
    private var recovery: Task<Void, Never>?
    private var active = false
    private var activated = false
    private var revision = 0
    private(set) var interrupted = false
    var changed: (() -> Void)?

    var playing: Bool { !interrupted && engine?.isRunning == true && player?.isPlaying == true }

    func start() {
        guard !active else { return }
        active = true
        observe()
        restart()
    }

    func restart() {
        guard active, !interrupted else { return }
        tearDownEngine()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            activated = true
            let audio = AVAudioEngine()
            let node = AVAudioPlayerNode()
            audio.attach(node)
            let format = audio.mainMixerNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(format.sampleRate)) else {
                throw AudioFailure.unavailable
            }
            buffer.frameLength = buffer.frameCapacity
            for part in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
                if let bytes = part.mData { memset(bytes, 0, Int(part.mDataByteSize)) }
            }
            audio.connect(node, to: audio.mainMixerNode, format: format)
            audio.mainMixerNode.outputVolume = 0
            audio.prepare()
            try audio.start()
            node.scheduleBuffer(buffer, at: nil, options: .loops)
            node.play()
            engine = audio
            player = node
            engineObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: audio, queue: .main
            ) { [weak self, weak audio] _ in
                Task { @MainActor in
                    guard let self, let audio, self.engine === audio else { return }
                    self.scheduleRecovery(rebuild: true)
                }
            }
        } catch {
            tearDownEngine()
            releaseSession()
        }
        changed?()
    }

    private enum AudioFailure: Error { case unavailable }

    private func observe() {
        let center = NotificationCenter.default
        let generation = revision
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor in
                guard let self, self.active, self.revision == generation else { return }
                self.interrupted = type == .began
                if self.interrupted {
                    self.recovery?.cancel()
                    self.tearDownEngine()
                    self.changed?()
                } else {
                    self.scheduleRecovery(rebuild: true)
                }
            }
        })
        for name in [AVAudioSession.routeChangeNotification, AVAudioSession.mediaServicesWereResetNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.active, self.revision == generation else { return }
                    let reset = name == AVAudioSession.mediaServicesWereResetNotification
                    if reset { self.interrupted = false }
                    self.scheduleRecovery(rebuild: reset)
                }
            })
        }
    }

    private func scheduleRecovery(rebuild: Bool) {
        guard active, !interrupted else { return }
        if !rebuild && recovery != nil { return }
        recovery?.cancel()
        recovery = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            guard let self, self.active, !self.interrupted else { return }
            self.recovery = nil
            if rebuild || !self.playing { self.restart() }
        }
    }

    private func tearDownEngine() {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        engineObserver = nil
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
    }

    private func releaseSession() {
        if activated { try? session.setActive(false, options: [.notifyOthersOnDeactivation]) }
        activated = false
    }

    func stop() {
        guard active else { return }
        active = false
        revision &+= 1
        interrupted = false
        recovery?.cancel()
        recovery = nil
        for token in observers { NotificationCenter.default.removeObserver(token) }
        observers.removeAll()
        tearDownEngine()
        releaseSession()
    }
}
