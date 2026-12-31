import AVFAudio
import CoreMedia
import Foundation
import TouchCore

#if canImport(ScreenCaptureKit)
    import ScreenCaptureKit
    import SoundAnalysis

    /// The picker must be opened interactively, once per requested run. No mic, screen output, file or network.
    @available(iOS 27.0, *)
    final class GameSpeech: NSObject, SCContentSharingPickerObserver, SCStreamDelegate, SCStreamOutput,
        @unchecked Sendable
    {
        private let queue = DispatchQueue(label: "app.bettergi.dialogue.sound", qos: .userInitiated)
        private let gate: SpeechGate
        private var listener: Listener?
        private var analyzer: SNAudioStreamAnalyzer?
        private var position: AVAudioFramePosition = 0
        private var format: AVAudioFormat?
        @MainActor private var stream: SCStream?
        @MainActor private var completion: ((Bool) -> Void)?
        @MainActor private var watching = false

        init(gate: SpeechGate) { self.gate = gate }

        @MainActor func request(_ completion: @escaping (Bool) -> Void) {
            let picker = SCContentSharingPicker.shared
            guard picker.isAvailable else {
                completion(false)
                return
            }
            self.completion = completion
            var config = SCContentSharingPickerConfiguration()
            config.showsMicrophoneControl = false
            config.showsCameraControl = false
            picker.defaultConfiguration = config
            picker.add(self)
            watching = true
            picker.isActive = true
            picker.present()
        }

        @MainActor private func finishRequest(_ ok: Bool) {
            let callback = completion
            completion = nil
            if !ok { stop() }
            callback?(ok)
        }

        @MainActor func stop() {
            completion = nil
            gate.disarm()
            if watching {
                SCContentSharingPicker.shared.remove(self)
                SCContentSharingPicker.shared.isActive = false
                watching = false
            }
            let old = stream
            stream = nil
            old?.stopCapture { _ in }
            queue.async { [weak self] in self?.resetAnalysis() }
        }

        func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
            Task { @MainActor in self.finishRequest(false) }
        }
        func contentSharingPickerStartDidFailWithError(_ error: Error) {
            Task { @MainActor in self.finishRequest(false) }
        }
        func contentSharingPicker(
            _ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?
        ) {
            Task { @MainActor in
                guard self.completion != nil, self.stream == nil else { return }
                let config = SCStreamConfiguration()
                config.capturesAudio = true
                config.excludesCurrentProcessAudio = true
                config.channelCount = 1
                config.sampleRate = 48000
                let next = SCStream(filter: filter, configuration: config, delegate: self)
                self.stream = next
                do {
                    try next.addStreamOutput(self, type: .audio, sampleHandlerQueue: self.queue)
                    try await next.startCapture()
                    guard self.stream === next else {
                        try? await next.stopCapture()
                        return
                    }
                    self.finishRequest(true)
                } catch { self.finishRequest(false) }
            }
        }

        func stream(_ stream: SCStream, didStopWithError error: Error) {
            Task { @MainActor in
                if self.stream === stream { self.finishRequest(false) }
            }
        }

        private func resetAnalysis() {
            analyzer?.removeAllRequests()
            listener = nil
            analyzer = nil
            format = nil
            position = 0
        }
        func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType)
        {
            guard type == .audio, let generation = gate.generation(at: ProcessInfo.processInfo.systemUptime) else {
                if analyzer != nil { resetAnalysis() }
                return
            }
            guard sampleBuffer.isValid, let description = sampleBuffer.formatDescription,
                let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(description),
                let current = AVAudioFormat(streamDescription: asbd), sampleBuffer.numSamples > 0,
                sampleBuffer.numSamples <= 96_000,
                let buffer = AVAudioPCMBuffer(
                    pcmFormat: current, frameCapacity: AVAudioFrameCount(sampleBuffer.numSamples))
            else { return }
            buffer.frameLength = buffer.frameCapacity
            guard
                CMSampleBufferCopyPCMDataIntoAudioBufferList(
                    sampleBuffer, at: 0, frameCount: Int32(buffer.frameLength),
                    into: buffer.mutableAudioBufferList) == noErr
            else { return }
            if format != current || listener?.generation != generation {
                resetAnalysis()
                do {
                    let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
                    request.windowDuration = CMTime(seconds: 0.975, preferredTimescale: 48_000)
                    request.overlapFactor = 0.70
                    let observer = Listener(gate: gate, generation: generation)
                    let next = SNAudioStreamAnalyzer(format: current)
                    try next.add(request, withObserver: observer)
                    listener = observer
                    analyzer = next
                    format = current
                } catch {
                    gate.disarm()
                    return
                }
            }
            analyzer?.analyze(buffer, atAudioFramePosition: position)
            position += AVAudioFramePosition(buffer.frameLength)
        }

        private final class Listener: NSObject, SNResultsObserving {
            let gate: SpeechGate
            let generation: UInt64
            init(gate: SpeechGate, generation: UInt64) {
                self.gate = gate
                self.generation = generation
            }
            func request(_ request: SNRequest, didProduce result: SNResult) {
                guard let output = result as? SNClassificationResult else { return }
                let voice = output.classifications.contains {
                    $0.confidence >= 0.28
                        && ["speech", "conversation", "narration", "whisper", "shout", "talking", "monologue"].contains(
                            where: $0.identifier.contains)
                }
                gate.observe(voice: voice, at: ProcessInfo.processInfo.systemUptime, generation: generation)
            }
            func request(_ request: SNRequest, didFailWithError error: Error) { gate.disarm() }
        }
    }
#else
    // This framework is only present in the physical device SDK.
    @available(iOS 27.0, *)
    @MainActor final class GameSpeech {
        init(gate: SpeechGate) {}
        func request(_ completion: @escaping (Bool) -> Void) { completion(false) }
        func stop() {}
    }
#endif
