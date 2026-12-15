import AdagioCore
import AVFoundation
import SwiftUI

enum StudioRunMode {
    case listen, follow, challenge
}

struct StudioRun {
    let score: Score
    let profile: InstrumentProfile
    let tempo: Double
    let mode: StudioRunMode
    let backing: BackingStyle?
    let writtenTonic: Int?

    var secondsPerBeat: Double { 60 / tempo }
    var countIn: Double { mode == .listen ? 0 : 4 * secondsPerBeat }
    var end: Double { score.totalBeats * secondsPerBeat }
    var expected: [ExpectedNote] { score.expectedNotes(on: profile, tempoBPM: tempo) }

    func render() -> [Float] {
        var wave = StudioWave(seconds: countIn + end + 0.14)
        if countIn > 0 {
            for beat in 0..<4 {
                wave.add(frequency: beat == 0 ? 1047 : 784, at: Double(beat) * secondsPerBeat,
                         length: 0.07, level: 0.18, voice: .click)
            }
        }
        if mode == .listen {
            for note in expected {
                wave.add(midi: note.soundingMIDI, at: note.onsetSeconds,
                         length: note.durationSeconds * 0.96, level: 0.36,
                         voice: profile.family == .flute ? .flute : .reed)
            }
        }
        if let backing {
            for note in BackingArrangement.notes(for: score, soundingOffset: profile.soundingSemitoneOffset,
                                                 writtenTonic: writtenTonic, style: backing) {
                wave.add(midi: note.soundingMIDI, at: countIn + note.onsetBeats * secondsPerBeat,
                         length: note.durationBeats * secondsPerBeat, level: note.isBass ? 0.14 : 0.075,
                         voice: note.isBass ? .bass : backing == .chamber ? .pad : .pluck)
            }
        }
        return wave.samples
    }
}

/// Renders a mono buffer so the lead, count-in and backing share a single sample clock.
struct StudioWave {
    static let sampleRate = 32_000.0
    enum Voice {
        case flute, reed, bass, pad, pluck, click

        var partial: (multiplier: Double, level: Double) {
            switch self {
            case .flute: return (2, 0.18)
            case .reed: return (3, 0.27)
            case .bass: return (2, 0.25)
            case .pad: return (3, 0.11)
            case .pluck: return (2, 0.35)
            case .click: return (2, 0.17)
            }
        }

        var attack: Double { self == .pad ? 0.075 : self == .pluck || self == .click ? 0.004 : 0.024 }
        var release: Double { self == .pad ? 0.13 : self == .click ? 0.047 : 0.06 }
        var decay: Double { self == .pluck ? 6 : self == .click ? 20 : 0 }
    }

    private(set) var samples: [Float]

    init(seconds: Double) {
        samples = Array(repeating: 0, count: Int((seconds * Self.sampleRate).rounded(.up)))
    }

    mutating func add(midi: Int, at onset: Double, length: Double, level: Double, voice: Voice) {
        add(frequency: PitchMath.frequency(midi: Double(midi)), at: onset,
            length: length, level: level, voice: voice)
    }

    mutating func add(frequency: Double, at onset: Double, length: Double, level: Double, voice: Voice) {
        let rate = Self.sampleRate
        let start = Int((onset * rate).rounded())
        let count = min(Int((length * rate).rounded()), samples.count - start)
        guard count > 1 else { return }

        let phase = 2 * Double.pi * frequency / rate
        let overtone = voice.partial
        let overtonePhase = phase * overtone.multiplier
        let baseStep = 2 * cos(phase)
        let overtoneStep = 2 * cos(overtonePhase)
        let overtoneLevel = frequency * overtone.multiplier < rate / 2 ? overtone.level : 0
        let attack = min(voice.attack * rate, Double(count) / 2)
        let release = min(voice.release * rate, Double(count) / 2)
        let decayStep = exp(-voice.decay / rate)
        var previousBase = -sin(phase)
        var base = 0.0
        var previousOvertone = -sin(overtonePhase)
        var harmonic = 0.0
        var decay = 1.0

        for sample in 0..<count {
            let envelope = min(1, Double(sample) / attack, Double(count - sample - 1) / release)
            samples[start + sample] += Float((base + harmonic * overtoneLevel) * level * decay * envelope)
            let nextBase = baseStep * base - previousBase
            let nextOvertone = overtoneStep * harmonic - previousOvertone
            previousBase = base
            previousOvertone = harmonic
            base = nextBase
            harmonic = nextOvertone
            decay *= decayStep
        }
    }

    static func buffer(for samples: [Float]) -> AVAudioPCMBuffer? {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { channel.update(from: base, count: source.count) }
        }
        return buffer
    }
}

@MainActor
final class StudioTransport: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var seconds: Double?
    @Published private(set) var heardPitch: Double?
    @Published private(set) var result: RunSummary?
    @Published private(set) var matches: [Match] = []
    @Published private(set) var error: String?

    private let client = UUID()
    private var work: Task<Void, Never>?
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var capture: StudioCapture?
    private var input: AVAudioInputNode?
    private var recording = false

    func start(_ run: StudioRun) {
        stop()
        result = nil
        matches = []
        error = nil
        isRunning = true

        work = Task {
            let scoresPitch = run.mode == .challenge
            if scoresPitch {
                let granted = await AVAudioApplication.requestRecordPermission()
                guard !Task.isCancelled else { return }
                guard granted else {
                    fail("Microphone access is off. Enable it in Settings or choose Follow score.")
                    return
                }
            }
            let samples = await Task.detached(priority: .userInitiated) { run.render() }.value
            guard !Task.isCancelled else { return }
            do {
                try prepareRecording(scoresPitch)
                if scoresPitch, run.backing != nil, !Self.usesHeadphones {
                    fail("Connect headphones for a scored run with backing, or choose Off under Accompaniment.")
                    return
                }

                let hostStart = try play(samples, scoresPitch: scoresPitch, countIn: run.countIn)
                let hostSeconds = AVAudioTime.seconds(forHostTime: hostStart)
                var nextPitchUpdate = 0.0
                while !Task.isCancelled {
                    let now = AVAudioTime.seconds(forHostTime: mach_absolute_time())
                    let elapsed = now - hostSeconds - run.countIn
                    seconds = min(elapsed, run.end)
                    if elapsed >= run.end + 0.16 { break }
                    if let capture, elapsed >= nextPitchUpdate {
                        let latest = await capture.latest()
                        guard !Task.isCancelled else { return }
                        heardPitch = latest.flatMap {
                            elapsed - $0.t < 0.22 && $0.confidence >= 0.7 ? $0.continuousMIDI() : nil
                        }
                        nextPitchUpdate = elapsed + 0.12
                    }
                    try await Task.sleep(for: .milliseconds(24))
                }
                guard !Task.isCancelled else { return }
                let capture = self.capture
                releaseAudio()
                if let capture {
                    let frames = await capture.drain()
                    guard !Task.isCancelled else { return }
                    if frames.isEmpty {
                        fail("No microphone signal reached this run. Check your input and try again.")
                        return
                    }
                    let assessor = PitchHoldAssessor()
                    let expected = run.expected
                    matches = assessor.assess(expected: expected, frames: frames)
                    result = assessor.summary(of: matches, expected: expected)
                }
                seconds = nil
                isRunning = false
            } catch {
                if !Task.isCancelled {
                    fail("Audio could not start. Check your audio route and try again.")
                }
            }
        }
    }

    func playPrompt(_ notes: [Int], family: InstrumentFamily) {
        stop()
        guard !notes.isEmpty else { return }
        error = nil
        let duration = Double(notes.count) * 0.62
        var wave = StudioWave(seconds: duration)
        for (index, note) in notes.enumerated() {
            wave.add(midi: note, at: Double(index) * 0.62, length: 0.52, level: 0.36,
                     voice: family == .flute ? .flute : .reed)
        }
        do {
            try prepareRecording(false)
            _ = try play(wave.samples, scoresPitch: false, countIn: 0)
            isRunning = true
            work = Task {
                try? await Task.sleep(for: .seconds(duration + 0.16))
                guard !Task.isCancelled else { return }
                stop()
            }
        } catch {
            fail("The reference could not play. Check your audio output and try again.")
        }
    }

    func listenForEcho(seconds duration: Double, submit: @escaping ([NoteEvent]) -> Void) {
        stop()
        error = nil
        isRunning = true
        work = Task {
            let granted = await AVAudioApplication.requestRecordPermission()
            guard !Task.isCancelled else { return }
            guard granted else {
                fail("Microphone access is off. Enable it in Settings or choose Answer by tapping.")
                return
            }
            do {
                try prepareRecording(true)
                let wave = StudioWave(seconds: duration + 0.14)
                _ = try play(wave.samples, scoresPitch: true, countIn: 0)
                seconds = 0
                try await Task.sleep(for: .seconds(duration + 0.14))
                guard !Task.isCancelled else { return }
                let capture = self.capture
                releaseAudio()
                let frames = await capture?.drain() ?? []
                guard !Task.isCancelled else { return }
                if frames.isEmpty {
                    fail("No microphone signal reached this attempt. Check your input and try again.")
                } else {
                    let notes = NoteSegmenter().segment(frames)
                    stop()
                    submit(notes)
                }
            } catch {
                if !Task.isCancelled { fail("The microphone could not start. Check your audio route and try again.") }
            }
        }
    }

    func stop() {
        work?.cancel()
        work = nil
        releaseAudio()
        isRunning = false
        seconds = nil
        heardPitch = nil
    }

    private func fail(_ message: String) {
        stop()
        error = message
    }

    private func prepareRecording(_ scoresPitch: Bool) throws {
        if scoresPitch {
            try AudioSessionCoordinator.shared.beginRecording(for: client)
            recording = true
        } else {
            try AudioSessionCoordinator.shared.beginPlayback(for: client)
        }
    }

    private func play(_ samples: [Float], scoresPitch: Bool, countIn: Double) throws -> UInt64 {
        guard let buffer = StudioWave.buffer(for: samples) else { throw StudioAudioError.unavailable }
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        self.engine = engine
        self.player = player
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: buffer.format)

        let capture: StudioCapture?
        if scoresPitch {
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw StudioAudioError.unavailable }
            let stream = StudioCapture(sampleRate: format.sampleRate)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, time in
                stream.receive(buffer, at: time)
            }
            self.input = input
            self.capture = stream
            capture = stream
        } else {
            capture = nil
        }

        engine.prepare()
        try engine.start()
        let hostStart = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.12)
        capture?.setOrigin(AVAudioTime.seconds(forHostTime: hostStart) + countIn)
        player.scheduleBuffer(buffer, at: nil)
        player.play(at: AVAudioTime(hostTime: hostStart))
        return hostStart
    }

    private func releaseAudio() {
        input?.removeTap(onBus: 0)
        input = nil
        capture = nil
        player?.stop()
        player = nil
        engine?.stop()
        engine = nil
        if recording {
            AudioSessionCoordinator.shared.endRecording(for: client)
            recording = false
        } else {
            AudioSessionCoordinator.shared.endPlayback(for: client)
        }
    }

    private static var usesHeadphones: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { output in
            [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio].contains(output.portType)
        }
    }
}

private enum StudioAudioError: Error { case unavailable }

/// Only the analysis queue touches the analyzer and frames. The audio thread copies its
/// mono input before returning the tap buffer to AVFoundation.
private final class StudioCapture: Sendable {
    private let queue = DispatchQueue(label: "studio.pitch", qos: .userInitiated)
    private let state: State

    private final class State: @unchecked Sendable {
        var analyzer: FrameAnalyzer
        var frames: [Frame] = []
        var firstSampleTime: Double?
        var origin: Double?
        var samplesExpectedEnd: Double?

        init(sampleRate: Double) {
            analyzer = FrameAnalyzer(sampleRate: sampleRate, windowSize: 2048, hopSize: 1024,
                                     estimator: YINPitchEstimator(minimumFrequency: 100, maximumFrequency: 3000))
        }
    }

    init(sampleRate: Double) { state = State(sampleRate: sampleRate) }

    func setOrigin(_ seconds: Double) {
        queue.async { [state] in state.origin = seconds }
    }

    func receive(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime) {
        guard let channel = buffer.floatChannelData?[0], time.isHostTimeValid else { return }
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        let seconds = AVAudioTime.seconds(forHostTime: time.hostTime)
        queue.async { [state] in
            guard let origin = state.origin else { return }
            // Ignore the count-in and restart the stream if the input clock skips a buffer.
            guard seconds + Double(samples.count) / state.analyzer.sampleRate > origin - 0.08 else { return }
            if let end = state.samplesExpectedEnd, abs(end - seconds) > 0.025 {
                state.analyzer.reset()
                state.firstSampleTime = nil
            }
            if state.firstSampleTime == nil { state.firstSampleTime = seconds }
            state.samplesExpectedEnd = seconds + Double(samples.count) / state.analyzer.sampleRate
            let shift = (state.firstSampleTime ?? seconds) - origin
            for var frame in state.analyzer.append(samples) {
                frame.t += shift
                if frame.t >= 0 { state.frames.append(frame) }
            }
        }
    }

    func latest() async -> Frame? {
        await withCheckedContinuation { result in
            queue.async { [state] in result.resume(returning: state.frames.last) }
        }
    }

    func drain() async -> [Frame] {
        await withCheckedContinuation { result in
            queue.async { [state] in result.resume(returning: state.frames) }
        }
    }
}
