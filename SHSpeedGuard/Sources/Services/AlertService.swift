import Foundation
import CoreHaptics
import AVFoundation
import AudioToolbox
import MediaPlayer

@MainActor
final class AlertService: NSObject {
    private var hapticEngine: CHHapticEngine?
    private let synthesizer = AVSpeechSynthesizer()
    private var beepPlayer: AVAudioPlayer?
    private var warningBeepData: Data?
    private var criticalBeepData: Data?
    private var remoteCommandsEnabled = false

    var onRemoteNextLimit: (() -> Void)?
    var onRemotePrevLimit: (() -> Void)?

    override init() {
        super.init()
        prepareHapticEngine()
        warningBeepData = Self.makeBeepWAV(frequency: 1100, duration: 0.16, pulses: 2, gap: 0.08)
        criticalBeepData = Self.makeBeepWAV(frequency: 1650, duration: 0.22, pulses: 3, gap: 0.08)
    }

    func prepareAudioSession(active: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            if active {
                try session.setCategory(
                    .playback,
                    mode: .spokenAudio,
                    options: [.duckOthers, .mixWithOthers]
                )
                try session.setActive(true)
            } else {
                try session.setActive(false, options: [.notifyOthersOnDeactivation])
            }
        } catch {
            // Ignore transient audio route errors
        }
    }

    func configureHeadsetRemoteControl(enabled: Bool) {
        guard enabled != remoteCommandsEnabled else { return }
        remoteCommandsEnabled = enabled
        let center = MPRemoteCommandCenter.shared()

        if enabled {
            center.nextTrackCommand.isEnabled = true
            center.previousTrackCommand.isEnabled = true
            center.nextTrackCommand.addTarget { [weak self] _ in
                Task { @MainActor in
                    self?.onRemoteNextLimit?()
                }
                return .success
            }
            center.previousTrackCommand.addTarget { [weak self] _ in
                Task { @MainActor in
                    self?.onRemotePrevLimit?()
                }
                return .success
            }
            MPNowPlayingInfoCenter.default().nowPlayingInfo = [
                MPMediaItemPropertyTitle: "SH Speed Guard",
                MPMediaItemPropertyArtist: "Bấm Next/Prev đổi 50-60-70"
            ]
        } else {
            center.nextTrackCommand.removeTarget(nil)
            center.previousTrackCommand.removeTarget(nil)
            center.nextTrackCommand.isEnabled = false
            center.previousTrackCommand.isEnabled = false
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        }
    }

    // MARK: - Speed Alerts

    func triggerSpeedAlert(level: AlertLevel, limit: SpeedLimit, settings: AppSettings) {
        switch level {
        case .safe:
            return
        case .warning:
            if settings.enableHaptics {
                playHapticWarning()
            }
            if settings.profile == .soloHeadset {
                if settings.enableVoiceTTS {
                    speak("Chú ý, quá tốc độ \(limit.rawValue)")
                } else if settings.enableBeepSound {
                    playBeep(critical: false)
                }
            } else {
                // Duo / Pocket mode: strong haptic + optional high-pitch speaker beep
                if settings.enableBeepSound {
                    playBeep(critical: false)
                }
            }

        case .critical:
            if settings.enableHaptics {
                playHapticCritical()
            }
            if settings.profile == .soloHeadset {
                if settings.enableBeepSound {
                    playBeep(critical: true)
                }
                if settings.enableVoiceTTS {
                    speak("Giảm ga, vượt giới hạn \(limit.rawValue)")
                }
            } else {
                if settings.enableBeepSound {
                    playBeep(critical: true)
                } else if settings.enableVoiceTTS {
                    speak("Giảm ga, giới hạn \(limit.rawValue)")
                }
            }
        }
    }

    func triggerPreAlert(zone: SpeedZone, settings: AppSettings) {
        if settings.enableHaptics {
            playHapticPreAlert()
        }
        if settings.enableVoiceTTS {
            let prefix: String
            switch zone.kind {
            case .residential: prefix = "Sắp vào khu dân cư"
            case .checkpoint: prefix = "Sắp tới điểm hay có chốt"
            case .passWarning: prefix = "Sắp vào đoạn đèo cua gắt"
            }
            speak("\(prefix), giới hạn \(zone.speedLimit)")
        } else if settings.enableBeepSound {
            playBeep(critical: false)
        }
    }

    func triggerLimitChangedConfirmation(limit: SpeedLimit, automatic: Bool, settings: AppSettings) {
        if settings.enableHaptics {
            playHapticModeConfirmation(for: limit)
        }
        if settings.enableVoiceTTS {
            let prefix = automatic ? "Tự động" : "Đã chuyển"
            speak("\(prefix) giới hạn \(limit.rawValue)")
        }
    }

    // MARK: - Test Helpers

    func testVibration(critical: Bool) {
        if critical {
            playHapticCritical()
        } else {
            playHapticWarning()
        }
    }

    func testVoice(limit: SpeedLimit) {
        prepareAudioSession(active: true)
        speak("Kiểm tra giọng nói. Giới hạn hiện tại là \(limit.rawValue) ki lô mét trên giờ")
    }

    // MARK: - CoreHaptics

    private func prepareHapticEngine() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let engine = try CHHapticEngine()
            engine.stoppedHandler = { [weak self] _ in
                Task { @MainActor in
                    self?.restartHapticEngine()
                }
            }
            engine.resetHandler = { [weak self] in
                Task { @MainActor in
                    self?.restartHapticEngine()
                }
            }
            try engine.start()
            self.hapticEngine = engine
        } catch {
            self.hapticEngine = nil
        }
    }

    private func restartHapticEngine() {
        do {
            try hapticEngine?.start()
        } catch {
            prepareHapticEngine()
        }
    }

    private func playHapticWarning() {
        let events: [CHHapticEvent] = [
            makeContinuousEvent(start: 0.0, duration: 0.25, intensity: 0.95, sharpness: 0.8),
            makeContinuousEvent(start: 0.38, duration: 0.25, intensity: 0.95, sharpness: 0.8)
        ]
        playHapticEvents(events)
    }

    private func playHapticCritical() {
        // Strong 3-pulse burst designed to be felt through a riding jacket
        let events: [CHHapticEvent] = [
            makeContinuousEvent(start: 0.0, duration: 0.42, intensity: 1.0, sharpness: 0.95),
            makeContinuousEvent(start: 0.54, duration: 0.42, intensity: 1.0, sharpness: 0.95),
            makeContinuousEvent(start: 1.08, duration: 0.48, intensity: 1.0, sharpness: 1.0)
        ]
        playHapticEvents(events)
    }

    private func playHapticPreAlert() {
        let events: [CHHapticEvent] = [
            makeContinuousEvent(start: 0.0, duration: 0.16, intensity: 0.8, sharpness: 0.6),
            makeContinuousEvent(start: 0.24, duration: 0.35, intensity: 0.9, sharpness: 0.7)
        ]
        playHapticEvents(events)
    }

    private func playHapticModeConfirmation(for limit: SpeedLimit) {
        let events: [CHHapticEvent]
        switch limit {
        case .km50:
            // 1 long heavy pulse = 50
            events = [makeContinuousEvent(start: 0.0, duration: 0.40, intensity: 1.0, sharpness: 0.7)]
        case .km60:
            // 2 crisp pulses = 60
            events = [
                makeContinuousEvent(start: 0.0, duration: 0.15, intensity: 0.9, sharpness: 0.9),
                makeContinuousEvent(start: 0.25, duration: 0.15, intensity: 0.9, sharpness: 0.9)
            ]
        case .km70:
            // 3 crisp pulses = 70
            events = [
                makeContinuousEvent(start: 0.0, duration: 0.12, intensity: 0.9, sharpness: 0.95),
                makeContinuousEvent(start: 0.20, duration: 0.12, intensity: 0.9, sharpness: 0.95),
                makeContinuousEvent(start: 0.40, duration: 0.12, intensity: 0.9, sharpness: 0.95)
            ]
        }
        playHapticEvents(events)
    }

    private func makeContinuousEvent(
        start: TimeInterval,
        duration: TimeInterval,
        intensity: Float,
        sharpness: Float
    ) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
            ],
            relativeTime: start,
            duration: duration
        )
    }

    private func playHapticEvents(_ events: [CHHapticEvent]) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            return
        }
        if hapticEngine == nil {
            prepareHapticEngine()
        }
        do {
            try hapticEngine?.start()
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try hapticEngine?.makePlayer(withPattern: pattern)
            try player?.start(atTime: 0)
        } catch {
            // Fallback to system vibration if CoreHaptics cannot fire (e.g., locked screen)
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
    }

    // MARK: - TTS & Synthesized Beep

    private func speak(_ text: String) {
        prepareAudioSession(active: true)
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "vi-VN")
        utterance.rate = 0.52
        utterance.volume = 1.0
        synthesizer.speak(utterance)
    }

    private func playBeep(critical: Bool) {
        guard let data = critical ? criticalBeepData : warningBeepData else { return }
        prepareAudioSession(active: true)
        do {
            let player = try AVAudioPlayer(data: data)
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            self.beepPlayer = player
        } catch {
            AudioServicesPlaySystemSound(1005)
        }
    }

    private static func makeBeepWAV(
        frequency: Double,
        duration: Double,
        pulses: Int,
        gap: Double
    ) -> Data {
        let sampleRate = 44100
        let pulseSamples = Int(Double(sampleRate) * duration)
        let gapSamples = Int(Double(sampleRate) * gap)
        let totalSamples = pulses * pulseSamples + max(0, pulses - 1) * gapSamples

        var pcm = Data(capacity: totalSamples * 2)
        for pulseIndex in 0..<pulses {
            for i in 0..<pulseSamples {
                let t = Double(i) / Double(sampleRate)
                // Smooth fade in/out to prevent clicks
                let envIn = min(1.0, Double(i) / 400.0)
                let envOut = min(1.0, Double(pulseSamples - i) / 400.0)
                let amplitude = 0.85 * min(envIn, envOut)
                let sample = Int16(sin(2.0 * .pi * frequency * t) * amplitude * Double(Int16.max))
                var littleEndian = sample.littleEndian
                pcm.append(Data(bytes: &littleEndian, count: 2))
            }
            if pulseIndex < pulses - 1 {
                pcm.append(Data(count: gapSamples * 2))
            }
        }

        // Standard 44-byte WAV header (PCM, Mono, 16-bit)
        var header = Data()
        let dataSize = UInt32(pcm.count)
        let chunkSize = UInt32(36) + dataSize
        let byteRate = UInt32(sampleRate * 2)
        let blockAlign: UInt16 = 2
        let bitsPerSample: UInt16 = 16
        let audioFormat: UInt16 = 1
        let numChannels: UInt16 = 1
        let sampleRateU32 = UInt32(sampleRate)
        let subchunk1Size: UInt32 = 16

        header.append(contentsOf: "RIFF".utf8)
        header.append(withUnsafeBytes(of: chunkSize.littleEndian) { Data($0) })
        header.append(contentsOf: "WAVE".utf8)
        header.append(contentsOf: "fmt ".utf8)
        header.append(withUnsafeBytes(of: subchunk1Size.littleEndian) { Data($0) })
        header.append(withUnsafeBytes(of: audioFormat.littleEndian) { Data($0) })
        header.append(withUnsafeBytes(of: numChannels.littleEndian) { Data($0) })
        header.append(withUnsafeBytes(of: sampleRateU32.littleEndian) { Data($0) })
        header.append(withUnsafeBytes(of: byteRate.littleEndian) { Data($0) })
        header.append(withUnsafeBytes(of: blockAlign.littleEndian) { Data($0) })
        header.append(withUnsafeBytes(of: bitsPerSample.littleEndian) { Data($0) })
        header.append(contentsOf: "data".utf8)
        header.append(withUnsafeBytes(of: dataSize.littleEndian) { Data($0) })
        header.append(pcm)
        return header
    }
}
