import AppKit
import AVFoundation
import QuartzCore

/// 눈금을 지날 때마다(도로로록): 트랙패드 진동 + 짧은 톡 소리. 24ms 안에는 다시 울리지 않는다.
@MainActor
final class TickFeedback {
    static let soundKey = "tickSound"

    private var lastTick: CFTimeInterval = 0
    private let sound = TickSound()

    func tick() {
        let now = CACurrentMediaTime()
        guard now - lastTick >= 0.024 else { return }
        lastTick = now
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        // 설정에서 끌 수 있다(설정 화면은 7단계).
        if UserDefaults.standard.object(forKey: Self.soundKey) as? Bool ?? true {
            sound.play()
        }
    }

    /// 정각 분에 자석처럼 붙을 때: 진동 + 톡 소리
    func snap() {
        lastTick = CACurrentMediaTime()
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        if UserDefaults.standard.object(forKey: Self.soundKey) as? Bool ?? true {
            sound.play()
        }
    }

    /// 양 끝(1초 · 30분)에 닿았을 때 한 번 "턱"
    func edge() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }
}

/// 캔버스의 톡 소리: 삼각파 2100~2500Hz, 음량 0.05 에서 25ms 동안 지수 감쇠.
@MainActor
final class TickSound {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private lazy var buffers: [AVAudioPCMBuffer] = (0..<6).compactMap { makeBuffer(frequency: 2100 + Double($0) * 80) }
    private var isConfigured = false
    private var idleStop: DispatchWorkItem?

    func play() {
        if !isConfigured {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            isConfigured = true
        }
        if !engine.isRunning {
            do { try engine.start() } catch { return }
        }
        guard let buffer = buffers.randomElement() else { return }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }

        // 쓰지 않으면 2초 뒤 오디오 장치를 놓는다.
        idleStop?.cancel()
        let stop = DispatchWorkItem { [weak self] in
            self?.player.stop()
            self?.engine.stop()
        }
        idleStop = stop
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: stop)
    }

    private func makeBuffer(frequency: Double) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let count = AVAudioFrameCount(sampleRate * 0.03)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = count
        for i in 0..<Int(count) {
            let t = Double(i) / sampleRate
            let phase = (t * frequency).truncatingRemainder(dividingBy: 1)
            let triangle = 4 * abs(phase - 0.5) - 1
            let gain = t < 0.025 ? 0.05 * pow(0.0001 / 0.05, t / 0.025) : 0
            channel[i] = Float(triangle * gain)
        }
        return buffer
    }
}
