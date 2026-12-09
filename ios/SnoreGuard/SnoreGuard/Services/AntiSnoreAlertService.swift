import AVFoundation
import CoreHaptics
import Foundation
import UIKit

/// Plays a gentle progressive haptic pattern and/or soft warm acoustic chime
/// to encourage natural posture change without harshly waking the sleeper.
final class AntiSnoreAlertService {
    static let shared = AntiSnoreAlertService()

    private var hapticEngine: CHHapticEngine?
    private var chimePlayer: AVAudioPlayer?
    private lazy var cachedChimeData: Data = Self.buildWarmChimeWAV()

    private init() {
        prepareHaptics()
    }

    private func prepareHaptics() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            hapticEngine = try CHHapticEngine()
            try hapticEngine?.start()
        } catch {
            hapticEngine = nil
        }
    }

    func trigger(mode: String) {
        if mode == "vibrate" || mode == "both" {
            playGentleHaptic()
        }
        if mode == "gentle_chime" || mode == "both" {
            playGentleChime()
        }
    }

    func playGentleHaptic() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            let gen = UINotificationFeedbackGenerator()
            gen.notificationOccurred(.warning)
            return
        }
        do {
            if hapticEngine == nil {
                hapticEngine = try CHHapticEngine()
            }
            try hapticEngine?.start()

            // Two gradual low-sharpness continuous pulses
            let pulse1 = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.45),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25),
                ],
                relativeTime: 0.0,
                duration: 0.35
            )
            let pulse2 = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.65),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.30),
                ],
                relativeTime: 0.55,
                duration: 0.45
            )
            let pattern = try CHHapticPattern(events: [pulse1, pulse2], parameters: [])
            let player = try hapticEngine?.makePlayer(with: pattern)
            try player?.start(atTime: 0)
        } catch {
            let gen = UINotificationFeedbackGenerator()
            gen.notificationOccurred(.warning)
        }
    }

    func playGentleChime() {
        do {
            let player = try AVAudioPlayer(data: cachedChimeData)
            player.volume = 0.28
            player.prepareToPlay()
            player.play()
            self.chimePlayer = player
        } catch {
            // Audio session busy or silenced
        }
    }

    /// Synthesizes a 1.6s soft dual-tone harmonic sine bell (E4 -> A4) as in-memory PCM WAV.
    private static func buildWarmChimeWAV() -> Data {
        let sampleRate = 16000
        let duration = 1.6
        let count = Int(Double(sampleRate) * duration)
        var pcm = Data(capacity: count * 2)

        for i in 0..<count {
            let t = Double(i) / Double(sampleRate)
            var sample = 0.0
            if t < 0.9 {
                let env = sin(.pi * (t / 0.9)) * exp(-t * 1.4)
                sample += sin(2.0 * .pi * 329.63 * t) * env * 0.35
            }
            if t >= 0.35 {
                let local = t - 0.35
                let dur = duration - 0.35
                let env = sin(.pi * min(local / dur, 1.0)) * exp(-local * 1.3)
                sample += sin(2.0 * .pi * 440.0 * local) * env * 0.32
            }
            let int16 = Int16(max(-1.0, min(1.0, sample)) * 32767.0)
            var le = int16.littleEndian
            pcm.append(Data(bytes: &le, count: 2))
        }

        return WAVEncoder.wrapPCM16(pcmData: pcm, sampleRate: UInt32(sampleRate))
    }
}

enum WAVEncoder {
    static func wrapPCM16(pcmData: Data, sampleRate: UInt32) -> Data {
        var header = Data(capacity: 44 + pcmData.count)
        let dataSize = UInt32(pcmData.count)
        let chunkSize = 36 + dataSize
        let byteRate = sampleRate * 2
        let blockAlign: UInt16 = 2
        let bitsPerSample: UInt16 = 16
        let numChannels: UInt16 = 1
        let audioFormat: UInt16 = 1
        let subchunk1Size: UInt32 = 16

        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var v = value.littleEndian
            header.append(Data(bytes: &v, count: MemoryLayout<T>.size))
        }

        header.append("RIFF".data(using: .ascii)!)
        appendLE(chunkSize)
        header.append("WAVE".data(using: .ascii)!)
        header.append("fmt ".data(using: .ascii)!)
        appendLE(subchunk1Size)
        appendLE(audioFormat)
        appendLE(numChannels)
        appendLE(sampleRate)
        appendLE(byteRate)
        appendLE(blockAlign)
        appendLE(bitsPerSample)
        header.append("data".data(using: .ascii)!)
        appendLE(dataSize)
        header.append(pcmData)
        return header
    }

    static func encodeFloatSamples(_ samples: [Float], sampleRate: UInt32 = 16000) -> Data {
        var pcm = Data(capacity: samples.count * 2)
        for s in samples {
            let clamped = max(-1.0, min(1.0, s))
            let val = Int16(clamped * 32767.0)
            var le = val.littleEndian
            pcm.append(Data(bytes: &le, count: 2))
        }
        return wrapPCM16(pcmData: pcm, sampleRate: sampleRate)
    }
}
