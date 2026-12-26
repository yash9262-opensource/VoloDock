import AVFoundation
import Foundation

/// Optional built-in ambient chord player so users can test speaker output & master slider
/// even when no other app is currently playing audio.
final class SoundCheckPlayer {
    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var isPlayingState: Bool = false

    private var phase: Double = 0
    private var chordTimer: Double = 0
    private var chordIndex: Int = 0
    private var notePhases: [Double] = [0, 0, 0, 0]

    private let chords: [[Double]] = [
        [261.63, 329.63, 392.00, 493.88], // Cmaj7
        [220.00, 261.63, 329.63, 392.00], // Am7
        [174.61, 220.00, 261.63, 329.63], // Fmaj7
        [196.00, 246.94, 293.66, 349.23]  // G7
    ]

    var isPlaying: Bool { isPlayingState }

    func toggle() {
        if isPlayingState {
            stop()
        } else {
            start()
        }
    }

    func start() {
        guard !isPlayingState else { return }

        let engine = AVAudioEngine()
        let format = engine.outputNode.inputFormat(forBus: 0)
        let sampleRate = format.sampleRate > 0 ? format.sampleRate : 48000.0
        let channels = max(1, Int(format.channelCount))

        let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let dt = 1.0 / sampleRate
            let chordDuration = 2.4

            for frame in 0..<Int(frameCount) {
                self.chordTimer += dt
                if self.chordTimer >= chordDuration {
                    self.chordTimer -= chordDuration
                    self.chordIndex = (self.chordIndex + 1) % self.chords.count
                }
                let envPos = self.chordTimer / chordDuration
                let attack = min(1.0, envPos / 0.08)
                let release = max(0.0, 1.0 - max(0.0, envPos - 0.15) / 0.85)
                let envelope = attack * release * release * 0.16

                let chord = self.chords[self.chordIndex]
                var sample: Double = 0
                for n in 0..<chord.count {
                    self.notePhases[n] += 2.0 * .pi * chord[n] * dt
                    if self.notePhases[n] > 2.0 * .pi {
                        self.notePhases[n] -= 2.0 * .pi
                    }
                    sample += sin(self.notePhases[n]) * (n == 0 ? 0.35 : 0.22)
                }
                let value = Float(sample * envelope)

                for buf in abl {
                    if let data = buf.mData?.assumingMemoryBound(to: Float.self) {
                        if abl.count == 1 && channels > 1 {
                            for c in 0..<channels {
                                data[frame * channels + c] = value
                            }
                        } else {
                            data[frame] = value
                        }
                    }
                }
            }
            return noErr
        }

        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.65

        do {
            try engine.start()
            self.engine = engine
            self.sourceNode = node
            self.isPlayingState = true
        } catch {
            self.isPlayingState = false
        }
    }

    func stop() {
        engine?.stop()
        if let node = sourceNode {
            engine?.detach(node)
        }
        sourceNode = nil
        engine = nil
        isPlayingState = false
    }
}
