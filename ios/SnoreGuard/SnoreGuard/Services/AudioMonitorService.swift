import Accelerate
import AVFoundation
import Foundation

struct LiveAcousticFrame {
    let db: Double
    let state: AcousticState
    let confidence: Double
    let bands: [Double]
    let elapsedSeconds: Int
    let totalSnoreSeconds: Int
    let snoreEventsCount: Int
    let antiSnoreTriggers: Int
}

struct CompletedMonitoringSummary {
    let durationSeconds: Int
    let snoreDurationSeconds: Int
    let snoreEventsCount: Int
    let avgDb: Double
    let peakDb: Double
    let antiSnoreTriggers: Int
    let timeline: [TimelinePoint]
}

/// Native iOS overnight snoring acoustic engine built on AVAudioEngine + Accelerate vDSP FFT.
/// - Uses built-in iPhone microphone + `.allowBluetoothA2DP` + `.mixWithOthers` so Bluetooth headphones
///   keep crisp stereo music playback without HFP mic hijacking.
/// - Automatically recovers from phone calls, alarms, or music app audio interruptions.
/// - Supports standby background keep-alive during delayed bedtime countdown so monitoring auto-starts
///   even after the user locks the iPhone screen while listening to sleep music.
final class AudioMonitorService {
    var onFrame: ((LiveAcousticFrame) -> Void)?
    var onClipCaptured: ((LocalCapturedClip) -> Void)?
    var onAntiSnoreTrigger: ((Int) -> Void)?
    var onSessionRecovered: (() -> Void)?

    private let engine = AVAudioEngine()
    private let processingQueue = DispatchQueue(label: "com.snoreguard.dsp", qos: .userInitiated)
    private let targetSampleRate: Double = 16000.0
    private let preRollSeconds: Double = 1.8
    private let hangoverSeconds: Double = 1.6
    private let maxClipSeconds: Double = 14.0

    private var settings = UserSettings()
    private var isEngineActive = false
    private var isStandby = false
    private var isRunning = false
    private var startDate = Date()
    private var lastFrameDate = Date()

    // Ring buffer & clip capture state
    private var preRollBuffer: [Float] = []
    private var isCapturing = false
    private var captureBuffer: [Float] = []
    private var captureStartOffset = 0
    private var capturePeakDb = 0.0
    private var captureDbSum = 0.0
    private var captureDbCount = 0
    private var captureConfSum = 0.0
    private var silenceStartDate: Date?

    // Continuous snore & anti-snore cooldown
    private var continuousSnoreSec = 0.0
    private var lastAntiSnoreDate = Date.distantPast

    // Night aggregates
    private var totalSnoreSec = 0.0
    private var snoreEventsCount = 0
    private var antiSnoreTriggers = 0
    private var dbSum = 0.0
    private var dbCount = 0
    private var peakDb = 32.0

    // Timeline 30s buckets
    private var timeline: [TimelinePoint] = []
    private let bucketIntervalSec = 30
    private var currentBucketIdx = -1
    private var bucketDbSum = 0.0
    private var bucketCount = 0
    private var bucketSnoreCount = 0
    private var bucketPeakDb = 30.0

    // FFT reusable setup (1024-point real FFT)
    private let fftSize = 1024
    private let log2n: vDSP_Length = 10
    private var fftSetup: FFTSetup?
    private var interruptionObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?

    init() {
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        registerAudioSessionObservers()
    }

    deinit {
        if let obs = interruptionObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = routeChangeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let setup = fftSetup {
            vDSP_destroy_fftsetup(setup)
        }
    }

    func updateSettings(_ newSettings: UserSettings) {
        processingQueue.async {
            self.settings = newSettings
        }
    }

    /// Starts the background audio engine in silent standby during delayed countdown
    /// so iOS keeps the app awake after screen lock without analyzing bedtime music.
    func armStandby(with settings: UserSettings) throws {
        guard !isEngineActive else { return }
        self.settings = settings
        resetState()
        isStandby = true
        isRunning = false
        try configureAndStartEngine()
    }

    /// Transitions cleanly from standby countdown into active snoring analysis.
    func engageFromStandby() throws {
        processingQueue.sync {
            resetState()
            isStandby = false
            isRunning = true
        }
        if !engine.isRunning {
            try configureAndStartEngine()
        }
    }

    func cancelStandby() {
        isStandby = false
        isRunning = false
        teardownEngine()
    }

    func start(with settings: UserSettings) throws {
        if isStandby {
            try engageFromStandby()
            return
        }
        guard !isRunning else { return }
        self.settings = settings
        resetState()
        isStandby = false
        isRunning = true
        try configureAndStartEngine()
    }

    func snapshotSummary() -> CompletedMonitoringSummary {
        processingQueue.sync {
            buildSummary()
        }
    }

    func stop() -> CompletedMonitoringSummary {
        if isStandby {
            cancelStandby()
            return buildSummary()
        }
        guard isRunning || isEngineActive else {
            return buildSummary()
        }
        isRunning = false
        isStandby = false
        teardownEngine()

        return processingQueue.sync {
            if isCapturing {
                finalizeClip()
            }
            flushCurrentBucket()
            return buildSummary()
        }
    }

    // MARK: - Audio Session Configuration & Interruption Recovery

    private func configureAudioSession() throws {
        let audioSession = AVAudioSession.sharedInstance()
        // Use .allowBluetoothA2DP + .mixWithOthers (NOT .allowBluetooth HFP) so AirPods/Bluetooth
        // headphones maintain high-quality stereo music playback while iPhone built-in mic monitors the room.
        try audioSession.setCategory(
            .playAndRecord,
            mode: .measurement,
            options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers]
        )
        try audioSession.setPreferredSampleRate(44100)

        // Explicitly prefer the iPhone's built-in microphone when available
        if let builtInMic = audioSession.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try? audioSession.setPreferredInput(builtInMic)
        }
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
    }

    private func configureAndStartEngine() throws {
        try configureAudioSession()
        let inputNode = engine.inputNode
        let hwFormat = inputNode.inputFormat(forBus: 0)
        let hwSampleRate = hwFormat.sampleRate > 0 ? hwFormat.sampleRate : 44100.0

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 2048, format: hwFormat) { [weak self] buffer, _ in
            guard let self else { return }
            // During delayed countdown standby, discard samples without analyzing music
            guard self.isRunning, !self.isStandby else { return }
            guard let channelData = buffer.floatChannelData?[0] else { return }
            let frameLength = Int(buffer.frameLength)
            guard frameLength > 0 else { return }
            let samples = Array(UnsafeBufferPointer(start: channelData, count: frameLength))
            self.processingQueue.async {
                self.analyzeBuffer(samples: samples, sampleRate: hwSampleRate)
            }
        }

        engine.prepare()
        try engine.start()
        isEngineActive = true
    }

    private func teardownEngine() {
        isEngineActive = false
        engine.inputNode.removeTap(onBus: 0)
        if engine.isRunning {
            engine.stop()
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func registerAudioSessionObservers() {
        let nc = NotificationCenter.default
        interruptionObserver = nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            self?.handleAudioInterruption(notification)
        }

        routeChangeObserver = nc.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            self?.handleRouteChange(notification)
        }
    }

    private func handleAudioInterruption(_ notification: Notification) {
        guard isRunning || isStandby,
              let info = notification.userInfo,
              let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }

        switch type {
        case .began:
            if engine.isRunning {
                engine.pause()
            }
        case .ended:
            // Automatically re-activate session and resume monitoring after call/alarm/music switch
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.isRunning || self.isStandby else { return }
                do {
                    try self.configureAndStartEngine()
                    self.onSessionRecovered?()
                } catch {
                    // Retry once more if another app is still releasing audio hardware
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                        guard let self, self.isRunning || self.isStandby else { return }
                        try? self.configureAndStartEngine()
                    }
                }
            }
        @unknown default:
            break
        }
    }

    private func handleRouteChange(_ notification: Notification) {
        guard isRunning || isStandby,
              let info = notification.userInfo,
              let reasonRaw = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }

        // When headphones connect/disconnect, re-pin built-in mic and restart engine if paused
        if reason == .newDeviceAvailable || reason == .oldDeviceUnavailable || reason == .categoryChange {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self, self.isRunning || self.isStandby else { return }
                if !self.engine.isRunning {
                    try? self.configureAndStartEngine()
                } else if let builtInMic = AVAudioSession.sharedInstance().availableInputs?.first(where: { $0.portType == .builtInMic }) {
                    try? AVAudioSession.sharedInstance().setPreferredInput(builtInMic)
                }
            }
        }
    }

    // MARK: - State & DSP Analysis

    private func resetState() {
        startDate = Date()
        lastFrameDate = Date()
        preRollBuffer.removeAll(keepingCapacity: true)
        isCapturing = false
        captureBuffer.removeAll(keepingCapacity: true)
        captureStartOffset = 0
        capturePeakDb = 0
        captureDbSum = 0
        captureDbCount = 0
        captureConfSum = 0
        silenceStartDate = nil
        continuousSnoreSec = 0
        lastAntiSnoreDate = .distantPast
        totalSnoreSec = 0
        snoreEventsCount = 0
        antiSnoreTriggers = 0
        dbSum = 0
        dbCount = 0
        peakDb = 32.0
        timeline.removeAll()
        currentBucketIdx = -1
        bucketDbSum = 0
        bucketCount = 0
        bucketSnoreCount = 0
        bucketPeakDb = 30.0
    }

    private func buildSummary() -> CompletedMonitoringSummary {
        let elapsed = max(1, Int(Date().timeIntervalSince(startDate)))
        let avgDb = dbCount > 0 ? dbSum / Double(dbCount) : 31.0
        return CompletedMonitoringSummary(
            durationSeconds: elapsed,
            snoreDurationSeconds: min(Int(totalSnoreSec.rounded()), elapsed),
            snoreEventsCount: snoreEventsCount,
            avgDb: (avgDb * 10).rounded() / 10,
            peakDb: (peakDb * 10).rounded() / 10,
            antiSnoreTriggers: antiSnoreTriggers,
            timeline: Array(timeline.suffix(240))
        )
    }

    private func downsampleTo16k(_ samples: [Float], inputRate: Double) -> [Float] {
        guard inputRate > targetSampleRate else { return samples }
        let ratio = inputRate / targetSampleRate
        let outCount = Int(Double(samples.count) / ratio)
        guard outCount > 0 else { return [] }
        var out = [Float](repeating: 0, count: outCount)
        for i in 0..<outCount {
            let idx = min(Int(Double(i) * ratio), samples.count - 1)
            out[i] = samples[idx]
        }
        return out
    }

    private func analyzeBuffer(samples: [Float], sampleRate: Double) {
        guard isRunning, !isStandby else { return }

        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(samples.count))
        let dbfs = 20.0 * log10(max(Double(rms), 1e-6))
        let dbSpl = max(26.0, min(95.0, dbfs + 94.0))

        let down = downsampleTo16k(samples, inputRate: sampleRate)
        appendToRingOrCapture(down)

        let (spectralRatio, displayBands) = computeSpectrumFeatures(samples: samples, sampleRate: sampleRate)

        let now = Date()
        let dt = min(max(now.timeIntervalSince(lastFrameDate), 0.01), 0.5)
        lastFrameDate = now

        let sensFactor: Double = settings.sensitivity == "high" ? 0.85 : (settings.sensitivity == "low" ? 1.25 : 1.0)
        let effectiveThreshold = settings.snoreDbThreshold * (sensFactor == 0.85 ? 0.94 : (sensFactor == 1.25 ? 1.06 : 1.0))
        let ratioReq = 1.25 * sensFactor

        let dbMargin = max(0.0, (dbSpl - effectiveThreshold) / 18.0)
        let spectralScore = min(1.0, spectralRatio / (ratioReq * 1.4))
        let confidence = min(1.0, dbMargin * 0.65 + (dbSpl >= effectiveThreshold ? spectralScore * 0.45 : 0.0))
        let isSnoring = dbSpl >= effectiveThreshold && spectralRatio >= ratioReq

        dbSum += dbSpl
        dbCount += 1
        peakDb = max(peakDb, dbSpl)

        let state: AcousticState
        if isSnoring {
            state = dbSpl >= 62.0 ? .heavySnore : .lightSnore
            totalSnoreSec += dt
            continuousSnoreSec += dt
            silenceStartDate = nil

            if !isCapturing {
                isCapturing = true
                captureBuffer = preRollBuffer
                captureStartOffset = max(0, Int(now.timeIntervalSince(startDate)) - 1)
                capturePeakDb = dbSpl
                captureDbSum = dbSpl
                captureDbCount = 1
                captureConfSum = confidence
            } else {
                capturePeakDb = max(capturePeakDb, dbSpl)
                captureDbSum += dbSpl
                captureDbCount += 1
                captureConfSum += confidence
            }

            if settings.antiSnoreEnabled,
               continuousSnoreSec >= Double(settings.antiSnoreTriggerSeconds),
               now.timeIntervalSince(lastAntiSnoreDate) >= Double(settings.antiSnoreCooldownSeconds) {
                lastAntiSnoreDate = now
                antiSnoreTriggers += 1
                continuousSnoreSec = 0
                let triggerCount = antiSnoreTriggers
                let mode = settings.antiSnoreMode
                DispatchQueue.main.async {
                    AntiSnoreAlertService.shared.trigger(mode: mode)
                    self.onAntiSnoreTrigger?(triggerCount)
                }
            }
        } else {
            state = .quiet
            continuousSnoreSec = max(0, continuousSnoreSec - dt * 0.7)
            if isCapturing {
                if silenceStartDate == nil {
                    silenceStartDate = now
                } else if let sDate = silenceStartDate, now.timeIntervalSince(sDate) >= hangoverSeconds {
                    finalizeClip()
                }
            }
        }

        recordTimelineSample(now: now, db: dbSpl, isSnoring: isSnoring)

        let frame = LiveAcousticFrame(
            db: dbSpl,
            state: state,
            confidence: confidence,
            bands: displayBands,
            elapsedSeconds: Int(now.timeIntervalSince(startDate)),
            totalSnoreSeconds: Int(totalSnoreSec),
            snoreEventsCount: snoreEventsCount,
            antiSnoreTriggers: antiSnoreTriggers
        )
        DispatchQueue.main.async {
            self.onFrame?(frame)
        }
    }

    private func computeSpectrumFeatures(samples: [Float], sampleRate: Double) -> (Double, [Double]) {
        guard let fftSetup, samples.count >= fftSize else {
            return (0.8, Array(repeating: 0.06, count: 24))
        }

        var windowed = [Float](repeating: 0, count: fftSize)
        var window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        vDSP_vmul(samples, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        let halfN = fftSize / 2
        var realp = [Float](repeating: 0, count: halfN)
        var imagp = [Float](repeating: 0, count: halfN)
        var magnitudes = [Float](repeating: 0, count: halfN)

        realp.withUnsafeMutableBufferPointer { rBuf in
            imagp.withUnsafeMutableBufferPointer { iBuf in
                var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                windowed.withUnsafeBytes { rawPtr in
                    let complexPtr = rawPtr.bindMemory(to: DSPComplex.self)
                    vDSP_ctoz(complexPtr.baseAddress!, 2, &split, 1, vDSP_Length(halfN))
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(halfN))
            }
        }

        let binHz = sampleRate / Double(fftSize)
        let snoreLo = max(1, Int(floor(80.0 / binHz)))
        let snoreHi = min(halfN - 1, Int(ceil(480.0 / binHz)))
        let highLo = min(halfN - 1, Int(floor(1000.0 / binHz)))
        let highHi = min(halfN - 1, Int(ceil(4000.0 / binHz)))

        var lowSum = 0.0
        for i in snoreLo...snoreHi { lowSum += sqrt(Double(magnitudes[i])) }
        let lowAvg = lowSum / Double(max(snoreHi - snoreLo + 1, 1))

        var highSum = 0.0
        for i in highLo...highHi { highSum += sqrt(Double(magnitudes[i])) }
        let highAvg = highSum / Double(max(highHi - highLo + 1, 1))

        let ratio = lowAvg / (highAvg + 0.08)

        let maxBin = min(halfN - 1, Int(ceil(2400.0 / binHz)))
        let step = max(1, maxBin / 24)
        var bands = [Double](repeating: 0.05, count: 24)
        for b in 0..<24 {
            var peak = 0.0
            for j in 0..<step {
                let idx = min(b * step + j + 1, halfN - 1)
                let mag = sqrt(Double(magnitudes[idx]))
                if mag > peak { peak = mag }
            }
            bands[b] = min(1.0, max(0.05, log10(1.0 + peak * 8.0) * 0.55))
        }
        return (ratio, bands)
    }

    private func appendToRingOrCapture(_ chunk: [Float]) {
        if isCapturing {
            captureBuffer.append(contentsOf: chunk)
            if Double(captureBuffer.count) >= maxClipSeconds * targetSampleRate {
                finalizeClip()
            }
        } else {
            preRollBuffer.append(contentsOf: chunk)
            let maxPre = Int(preRollSeconds * targetSampleRate)
            if preRollBuffer.count > maxPre {
                preRollBuffer.removeFirst(preRollBuffer.count - maxPre)
            }
        }
    }

    private func finalizeClip() {
        isCapturing = false
        let samples = captureBuffer
        captureBuffer.removeAll(keepingCapacity: true)
        silenceStartDate = nil

        let duration = Double(samples.count) / targetSampleRate
        guard duration >= settings.minClipSeconds else { return }

        snoreEventsCount += 1
        let peak = capturePeakDb > 0 ? capturePeakDb : 52.0
        let avg = captureDbCount > 0 ? captureDbSum / Double(captureDbCount) : 46.0
        let conf = captureDbCount > 0 ? min(0.98, max(0.72, captureConfSum / Double(captureDbCount) + 0.25)) : 0.85
        let severity = peak >= 65.0 ? "heavy" : (peak >= 54.0 ? "moderate" : "light")

        let wavData = WAVEncoder.encodeFloatSamples(samples, sampleRate: UInt32(targetSampleRate))
        let fileName = "snore_\(Int(Date().timeIntervalSince1970))_\(captureStartOffset)s.wav"
        let url = LocalStore.clipsDirectory.appendingPathComponent(fileName)
        do {
            try wavData.write(to: url, options: .atomic)
        } catch {
            return
        }

        let barCount = 40
        let step = max(1, samples.count / barCount)
        var waveform = [Double]()
        for i in 0..<barCount {
            let start = i * step
            let end = min(start + step, samples.count)
            var p: Float = 0
            for j in start..<end { p = max(p, abs(samples[j])) }
            waveform.append(min(1.0, max(0.06, Double(p) * 1.4)))
        }

        let clip = LocalCapturedClip(
            fileURL: url,
            offsetSeconds: captureStartOffset,
            durationSeconds: (duration * 100).rounded() / 100,
            peakDb: (peak * 10).rounded() / 10,
            avgDb: (avg * 10).rounded() / 10,
            confidence: (conf * 100).rounded() / 100,
            severity: severity,
            waveform: waveform,
            recordedAt: Date()
        )
        DispatchQueue.main.async {
            self.onClipCaptured?(clip)
        }
    }

    private func recordTimelineSample(now: Date, db: Double, isSnoring: Bool) {
        let offset = max(0, Int(now.timeIntervalSince(startDate)))
        let idx = offset / bucketIntervalSec
        if idx != currentBucketIdx {
            flushCurrentBucket()
            currentBucketIdx = idx
            bucketDbSum = 0
            bucketCount = 0
            bucketSnoreCount = 0
            bucketPeakDb = db
        }
        bucketDbSum += db
        bucketCount += 1
        if isSnoring { bucketSnoreCount += 1 }
        bucketPeakDb = max(bucketPeakDb, db)
    }

    private func flushCurrentBucket() {
        guard currentBucketIdx >= 0, bucketCount > 0 else { return }
        let ratio = Double(bucketSnoreCount) / Double(bucketCount)
        let avg = bucketDbSum / Double(bucketCount)
        let intensity = ratio < 0.08 ? 0 : (bucketPeakDb >= 64.0 ? 3 : (bucketPeakDb >= 54.0 ? 2 : 1))
        timeline.append(
            TimelinePoint(
                offsetSec: currentBucketIdx * bucketIntervalSec,
                avgDb: (avg * 10).rounded() / 10,
                peakDb: (bucketPeakDb * 10).rounded() / 10,
                snoreRatio: (ratio * 100).rounded() / 100,
                intensity: intensity
            )
        )
    }
}
