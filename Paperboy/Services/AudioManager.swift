//
//  AudioManager.swift
//  Paperboy
//
//  Procedurally synthesized music and sound effects via AVAudioEngine.
//  Everything is generated in code (chiptune-style waveforms), so the game
//  needs no bundled audio assets. All playback respects the profile's
//  sound/music settings, mirrored onto `isSoundEnabled` / `isMusicEnabled`.
//

import AVFoundation
import Observation

@Observable
final class AudioManager {

    static let shared = AudioManager()

    enum SoundEffect: CaseIterable {
        case throwPaper, deliver, pickup, miss, crash, slip, win, lose, uiTap
    }

    enum MusicTrack {
        case menu, gameplay
    }

    var isSoundEnabled = true

    var isMusicEnabled = true {
        didSet {
            guard oldValue != isMusicEnabled else { return }
            if isMusicEnabled {
                if let track = requestedTrack { playMusic(track, restart: true) }
            } else {
                stopMusic()
            }
        }
    }

    // MARK: Private state

    private let engine = AVAudioEngine()
    private let musicPlayer = AVAudioPlayerNode()
    private var sfxPlayers: [AVAudioPlayerNode] = []
    private var sfxIndex = 0

    private var sfxBuffers: [SoundEffect: AVAudioPCMBuffer] = [:]
    private var musicBuffers: [MusicTrack: AVAudioPCMBuffer] = [:]
    private var currentTrack: MusicTrack?
    private var requestedTrack: MusicTrack?

    private let sampleRate: Double = 44100
    private var format: AVAudioFormat {
        AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    }
    private var isConfigured = false

    private init() {}

    // MARK: - Public API

    /// Starts (or switches to) a looping background track.
    func playMusic(_ track: MusicTrack, restart: Bool = false) {
        requestedTrack = track
        guard isMusicEnabled else { return }
        configureIfNeeded()
        guard ensureEngineRunning() else { return }
        if currentTrack == track && musicPlayer.isPlaying && !restart { return }

        musicPlayer.stop()
        let buffer = musicBuffer(for: track)
        musicPlayer.scheduleBuffer(buffer, at: nil, options: .loops)
        musicPlayer.volume = 0.45
        musicPlayer.play()
        currentTrack = track
    }

    func pauseMusic() {
        guard musicPlayer.isPlaying else { return }
        musicPlayer.pause()
    }

    func resumeMusic() {
        guard isMusicEnabled, currentTrack != nil, ensureEngineRunning() else { return }
        musicPlayer.play()
    }

    func stopMusic() {
        musicPlayer.stop()
        currentTrack = nil
    }

    /// Plays a one-shot sound effect. Overlapping effects rotate through a small player pool.
    func play(_ effect: SoundEffect) {
        guard isSoundEnabled else { return }
        configureIfNeeded()
        guard ensureEngineRunning() else { return }

        let player = sfxPlayers[sfxIndex]
        sfxIndex = (sfxIndex + 1) % sfxPlayers.count
        player.stop()
        player.scheduleBuffer(sfxBuffer(for: effect), at: nil)
        player.volume = 0.8
        player.play()
    }

    // MARK: - Engine setup

    private func configureIfNeeded() {
        guard !isConfigured else { return }
        isConfigured = true

        // Ambient: respects the silent switch and mixes with other audio.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        engine.attach(musicPlayer)
        engine.connect(musicPlayer, to: engine.mainMixerNode, format: format)
        for _ in 0..<4 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            sfxPlayers.append(player)
        }
        engine.prepare()
    }

    @discardableResult
    private func ensureEngineRunning() -> Bool {
        if engine.isRunning { return true }
        do {
            try engine.start()
            return true
        } catch {
            return false
        }
    }

    // MARK: - Synthesis primitives

    private enum Waveform { case sine, square, triangle, noise }

    private func waveSample(_ wave: Waveform, phase: Double) -> Float {
        switch wave {
        case .sine:     return Float(sin(2 * .pi * phase))
        case .square:   return sin(2 * .pi * phase) >= 0 ? 1 : -1
        case .triangle: let p = phase - floor(phase); return Float(4 * abs(p - 0.5) - 1)
        case .noise:    return Float.random(in: -1...1)
        }
    }

    /// Plucky envelope: fast attack, exponential decay, click-free release.
    private func envelope(t: Double, duration: Double, decay: Double) -> Float {
        let attack = min(1.0, t / 0.005)
        let fall = exp(-decay * t / duration)
        let release = min(1.0, max(0, duration - t) / 0.01)
        return Float(attack * fall * release)
    }

    private func midiFrequency(_ note: Int) -> Double {
        440 * pow(2, (Double(note) - 69) / 12)
    }

    /// Mixes a tone (optionally sweeping in pitch) into the sample buffer.
    private func addTone(to samples: inout [Float],
                         start: Double,
                         duration: Double,
                         frequency: Double,
                         endFrequency: Double? = nil,
                         amplitude: Float,
                         wave: Waveform,
                         decay: Double = 3.0) {
        let startFrame = Int(start * sampleRate)
        let frameCount = Int(duration * sampleRate)
        let target = endFrequency ?? frequency
        var phase = 0.0
        for i in 0..<frameCount {
            let index = startFrame + i
            guard index >= 0 && index < samples.count else { break }
            let t = Double(i) / sampleRate
            let f = frequency + (target - frequency) * (t / duration)
            phase += f / sampleRate
            let env = envelope(t: t, duration: duration, decay: decay)
            samples[index] += waveSample(wave, phase: phase) * amplitude * env
        }
    }

    private func makeBuffer(from samples: [Float]) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = AVAudioFrameCount(samples.count)
        let channel = buffer.floatChannelData![0]
        for (i, s) in samples.enumerated() {
            channel[i] = max(-1, min(1, s))    // hard clip guard
        }
        return buffer
    }

    // MARK: - Music composition

    private func musicBuffer(for track: MusicTrack) -> AVAudioPCMBuffer {
        if let cached = musicBuffers[track] { return cached }
        let buffer = composeMusic(track)
        musicBuffers[track] = buffer
        return buffer
    }

    private func composeMusic(_ track: MusicTrack) -> AVAudioPCMBuffer {
        switch track {
        case .gameplay: return composeGameplayLoop()
        case .menu:     return composeMenuLoop()
        }
    }

    /// Upbeat 4-bar chiptune riff: square lead, triangle bass, noise hats. 150 BPM.
    private func composeGameplayLoop() -> AVAudioPCMBuffer {
        let step = 60.0 / 150.0 / 2.0   // eighth note
        // MIDI notes; 0 = rest. C major pentatonic riff with a turnaround.
        let melody: [Int] = [72, 76, 79, 76,  81, 79, 76, 72,  74, 77, 81, 77,  79, 76, 74, 72,
                             72, 76, 79, 76,  81, 79, 76, 84,  83, 81, 79, 77,  76, 74, 72,  0]
        let bass:   [Int] = [48,  0, 48,  0,  43,  0, 43,  0,  50,  0, 50,  0,  43,  0, 43,  0,
                             48,  0, 48,  0,  43,  0, 43,  0,  41,  0, 41,  0,  43, 43, 48,  0]
        let duration = step * Double(melody.count)
        var samples = [Float](repeating: 0, count: Int(duration * sampleRate))

        for (i, note) in melody.enumerated() where note > 0 {
            addTone(to: &samples, start: Double(i) * step, duration: step * 0.9,
                    frequency: midiFrequency(note), amplitude: 0.13, wave: .square, decay: 1.6)
        }
        for (i, note) in bass.enumerated() where note > 0 {
            addTone(to: &samples, start: Double(i) * step, duration: step * 0.95,
                    frequency: midiFrequency(note), amplitude: 0.22, wave: .triangle, decay: 1.2)
        }
        for i in 0..<melody.count {
            addTone(to: &samples, start: Double(i) * step, duration: 0.03,
                    frequency: 6000, amplitude: i.isMultiple(of: 2) ? 0.05 : 0.03,
                    wave: .noise, decay: 4)
        }
        return makeBuffer(from: samples)
    }

    /// Mellow 4-bar menu loop: soft triangle melody over slow sine bass. 96 BPM.
    private func composeMenuLoop() -> AVAudioPCMBuffer {
        let step = 60.0 / 96.0          // quarter note
        let melody: [Int] = [60, 64, 67, 69,  67, 64, 62, 60,  57, 60, 64, 67,  64, 62, 59, 60]
        let bass:   [Int] = [36, 43, 33, 36]  // whole notes
        let duration = step * Double(melody.count)
        var samples = [Float](repeating: 0, count: Int(duration * sampleRate))

        for (i, note) in melody.enumerated() where note > 0 {
            addTone(to: &samples, start: Double(i) * step, duration: step * 0.95,
                    frequency: midiFrequency(note), amplitude: 0.16, wave: .triangle, decay: 1.4)
        }
        for (i, note) in bass.enumerated() where note > 0 {
            addTone(to: &samples, start: Double(i) * step * 4, duration: step * 3.9,
                    frequency: midiFrequency(note), amplitude: 0.18, wave: .sine, decay: 0.8)
        }
        return makeBuffer(from: samples)
    }

    // MARK: - Sound effect composition

    private func sfxBuffer(for effect: SoundEffect) -> AVAudioPCMBuffer {
        if let cached = sfxBuffers[effect] { return cached }
        let buffer = composeEffect(effect)
        sfxBuffers[effect] = buffer
        return buffer
    }

    private func composeEffect(_ effect: SoundEffect) -> AVAudioPCMBuffer {
        var samples: [Float]

        func blank(_ duration: Double) -> [Float] {
            [Float](repeating: 0, count: Int(duration * sampleRate))
        }

        switch effect {
        case .throwPaper:
            // Quick downward whoosh.
            samples = blank(0.12)
            addTone(to: &samples, start: 0, duration: 0.1, frequency: 900, endFrequency: 400,
                    amplitude: 0.3, wave: .sine, decay: 2)
            addTone(to: &samples, start: 0, duration: 0.08, frequency: 3000,
                    amplitude: 0.08, wave: .noise, decay: 3)

        case .deliver:
            // Classic two-tone coin ding.
            samples = blank(0.22)
            addTone(to: &samples, start: 0, duration: 0.07, frequency: midiFrequency(83),
                    amplitude: 0.25, wave: .square, decay: 1.5)
            addTone(to: &samples, start: 0.07, duration: 0.14, frequency: midiFrequency(88),
                    amplitude: 0.25, wave: .square, decay: 2)

        case .pickup:
            // Fast ascending arpeggio.
            samples = blank(0.2)
            for (i, note) in [84, 88, 91].enumerated() {
                addTone(to: &samples, start: Double(i) * 0.055, duration: 0.07,
                        frequency: midiFrequency(note), amplitude: 0.22, wave: .sine, decay: 2)
            }

        case .miss:
            // Sad descending buzz.
            samples = blank(0.25)
            addTone(to: &samples, start: 0, duration: 0.11, frequency: midiFrequency(64),
                    amplitude: 0.2, wave: .square, decay: 1.5)
            addTone(to: &samples, start: 0.11, duration: 0.13, frequency: midiFrequency(59),
                    amplitude: 0.2, wave: .square, decay: 2)

        case .crash:
            // Noise burst plus a low thump.
            samples = blank(0.4)
            addTone(to: &samples, start: 0, duration: 0.35, frequency: 1000,
                    amplitude: 0.35, wave: .noise, decay: 4)
            addTone(to: &samples, start: 0, duration: 0.2, frequency: 90, endFrequency: 45,
                    amplitude: 0.4, wave: .sine, decay: 2.5)

        case .slip:
            // Wobbling skid.
            samples = blank(0.3)
            addTone(to: &samples, start: 0, duration: 0.28, frequency: 500, endFrequency: 260,
                    amplitude: 0.22, wave: .triangle, decay: 1.5)
            addTone(to: &samples, start: 0, duration: 0.2, frequency: 2500,
                    amplitude: 0.06, wave: .noise, decay: 3)

        case .win:
            // Triumphant little fanfare.
            samples = blank(0.85)
            let notes: [(Int, Double, Double)] = [(72, 0, 0.13), (76, 0.13, 0.13),
                                                  (79, 0.26, 0.13), (84, 0.39, 0.42)]
            for (note, start, dur) in notes {
                addTone(to: &samples, start: start, duration: dur,
                        frequency: midiFrequency(note), amplitude: 0.22, wave: .square, decay: 1.5)
            }

        case .lose:
            // Descending "wah wah".
            samples = blank(0.7)
            for (i, note) in [55, 52, 48].enumerated() {
                addTone(to: &samples, start: Double(i) * 0.2, duration: 0.22,
                        frequency: midiFrequency(note), amplitude: 0.22, wave: .square, decay: 1.2)
            }

        case .uiTap:
            samples = blank(0.05)
            addTone(to: &samples, start: 0, duration: 0.04, frequency: 1000,
                    amplitude: 0.15, wave: .sine, decay: 3)
        }

        return makeBuffer(from: samples)
    }
}
