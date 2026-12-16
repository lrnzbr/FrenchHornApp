import AdagioCore
import SwiftUI

struct StudioRunView: View {
    let score: Score
    let profile: InstrumentProfile
    var lesson: WoodwindLesson?
    @ObservedObject var library: StudioLibrary
    var recordsResult = true

    @StateObject private var transport = StudioTransport()
    @State private var tempo: Double?
    @State private var backing: BackingStyle?
    @State private var mode = StudioRunMode.follow
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var bpm: Double { tempo ?? score.tempo }
    private var beat: Double? { transport.seconds.map { $0 * bpm / 60 } }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: AdagioTheme.Space.lg) {
                        if transport.isRunning {
                            runPanel
                                .id("transport")
                        } else {
                            if let result = transport.result { report(result) }
                            lessonHeader
                            controls
                        }
                        if let message = transport.error {
                            Label(message, systemImage: "exclamationmark.circle")
                                .foregroundStyle(AdagioTheme.Colors.attention)
                        }
                        notation
                    }
                    .frame(maxWidth: 650)
                    .padding(AdagioTheme.Space.lg)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: transport.isRunning) { _, running in
                    if running { proxy.scrollTo("transport", anchor: .top) }
                }
                .onChange(of: transport.result != nil) { _, completed in
                    if completed, recordsResult, let result = transport.result { library.record(result, for: score) }
                }
            }
            .background(AdagioTheme.Colors.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        transport.stop()
                        dismiss()
                    }
                }
            }
            .navigationTitle(lesson == nil ? "Play composition" : "Etude")
            .navigationBarTitleDisplayMode(.inline)
        }
        .stopPlaybackOnAudioChange { transport.stop() }
        .foregroundStyle(AdagioTheme.Colors.ink)
        .tint(AdagioTheme.Colors.accent)
    }

    private var lessonHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let lesson {
                Text(lesson.focus)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AdagioTheme.Colors.accent)
            }
            Text(score.title)
                .font(.system(.largeTitle, design: .serif))
                .accessibilityAddTraits(.isHeader)
            if let lesson {
                Text(lesson.directions)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if recordsResult, let best = library.best(for: score) {
                HStack {
                    Text("Personal best · \(Int(best.scorePercent.rounded()))%")
                        .font(.subheadline)
                    StudioStars(count: best.stars)
                }
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Stepper(value: Binding(get: { bpm }, set: { tempo = $0 }), in: 45...160, step: 2) {
                Label("\(Int(bpm)) BPM", systemImage: "metronome")
                    .monospacedDigit()
            }
            HStack {
                Label("Accompaniment", systemImage: "music.quarternote.3")
                Spacer()
                Picker("Accompaniment", selection: $backing) {
                    Text("Off").tag(nil as BackingStyle?)
                    ForEach(BackingStyle.allCases) { style in Text(style.rawValue).tag(Optional(style)) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("studio.backing")
            }

            Button {
                start(.challenge)
            } label: { Label("Play for stars", systemImage: "star.fill") }
                .buttonStyle(AdagioPrimaryButtonStyle())
                .accessibilityIdentifier("studio.run.scored")

            ViewThatFits(in: .horizontal) {
                HStack { listenButton; followButton }
                VStack(alignment: .leading) { listenButton; followButton }
            }
            Text("Stars reward holding the written notes in tune. For a scored run with backing, use headphones.")
                .font(.footnote)
                .foregroundStyle(AdagioTheme.Colors.secondaryInk)
        }
        .adagioSurface()
    }

    private var listenButton: some View {
        Button { start(.listen) } label: { Label("Listen", systemImage: "speaker.wave.2") }
            .buttonStyle(AdagioSecondaryButtonStyle())
            .accessibilityIdentifier("studio.run.listen")
    }

    private var followButton: some View {
        Button { start(.follow) } label: { Label("Follow score", systemImage: "music.note.list") }
            .buttonStyle(AdagioSecondaryButtonStyle())
            .accessibilityIdentifier("studio.run.follow")
    }

    private func start(_ mode: StudioRunMode) {
        self.mode = mode
        transport.start(StudioRun(score: score, profile: profile, tempo: bpm, mode: mode,
                                  backing: backing, writtenTonic: lesson?.tonicMIDI))
    }

    private var runPanel: some View {
        let events = score.timedEvents
        let playing = beat.flatMap { point in
            events.last { $0.onsetBeats <= point && point < $0.onsetBeats + $0.durationBeats }
        }
        let counting = beat.map { $0 < 0 } ?? false
        let currentBar = playing?.measureIndex ?? 0
        let status = if let beat {
            counting ? "Count in · \(max(1, min(4, Int(ceil(-beat)))))" : "Bar \(currentBar + 1) of \(score.measures.count)"
        } else { "Preparing audio…" }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(score.title).font(.system(.title2, design: .serif))
                    Text(status)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(AdagioTheme.Colors.secondaryInk)
                }
                Spacer()
                Button("Stop", systemImage: "stop.fill") { transport.stop() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(AdagioSecondaryButtonStyle())
                    .accessibilityIdentifier("studio.run.stop")
            }
            if !reduceMotion {
                PracticeHighway(events: events, beat: beat ?? -4)
            }
            if let playing {
                let pitch = playing.element.pitch
                HStack {
                    Text(pitch?.displayName ?? "Rest").font(.title3.bold())
                    Spacer()
                    if mode == .challenge, let pitch, let sample = transport.heardPitch {
                        let target = pitch.midi + profile.soundingSemitoneOffset
                        let cents = Int(((sample - Double(target)) * 100).rounded())
                        if abs(cents) <= 30 {
                            Label("On pitch", systemImage: "checkmark")
                                .foregroundStyle(AdagioTheme.Colors.success)
                        } else if abs(cents) < 100 {
                            Text(cents < 0 ? "Flat" : "Sharp")
                                .foregroundStyle(AdagioTheme.Colors.attention)
                        }
                    }
                }
            }
            ProgressView(value: min(max(beat ?? 0, 0), score.totalBeats), total: score.totalBeats)
                .accessibilityLabel("Playback progress")
            if score.measures.indices.contains(currentBar) {
                let prior = events.firstIndex { $0.measureIndex == currentBar } ?? 0
                PracticeStaff(measure: score.measures[currentBar], number: currentBar + 1,
                              activeIndex: playing.map { $0.globalIndex - prior })
            }
        }
        .adagioSurface()
    }

    private var notation: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Written score")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 265), spacing: 12)], spacing: 12) {
                ForEach(score.measures.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Bar \(index + 1)").font(.caption)
                            .foregroundStyle(AdagioTheme.Colors.secondaryInk)
                            .accessibilityHidden(true)
                        PracticeStaff(measure: score.measures[index], number: index + 1, showsMeter: index == 0)
                    }
                    .adagioSurface()
                }
            }
        }
    }

    private func report(_ result: RunSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(Int(result.scorePercent.rounded()))% in tune")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                StudioStars(count: result.stars)
            }
            Text("\(result.notesHit) of \(result.notesTotal) notes held · Best streak \(result.longestStreak)")
                .font(.subheadline)
            if let missed = transport.matches.first(where: { $0.outcome != .correct }),
               let event = score.timedEvents.first(where: { $0.globalIndex == missed.expectedIndex }),
               let note = event.element.pitch {
                let advice: String = switch missed.outcome {
                case .correct: ""
                case .tooShort: "Hold the note for its full value."
                case .outOfTune: "Listen to the reference pitch and try matching it."
                case .wrongNote: "Check the fingering and try the passage slowly."
                case .missed: "Play through the full bar with a steady tone."
                }
                Text("Bar \(event.measureIndex + 1) · \(note.displayName). \(advice)")
                    .foregroundStyle(AdagioTheme.Colors.secondaryInk)
                    .font(.subheadline)
            }
        }
        .adagioSurface()
        .accessibilityIdentifier("studio.run.result")
    }
}

/// Horizontal time and vertical written pitch. The stationary line marks the place to play.
private struct PracticeHighway: View {
    let events: [TimedScoreEvent]
    let beat: Double

    var body: some View {
        Canvas { context, size in
            let limit = size.width * 0.23
            let step = size.width * 0.15
            let pitches = events.compactMap { $0.element.pitch?.midi }
            let lowest = pitches.min() ?? 60
            let range = max((pitches.max() ?? 60) - lowest, 4)
            let notes = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 14)
            context.fill(notes, with: .color(AdagioTheme.Colors.surfaceMuted))
            var field = context
            field.clip(to: notes)
            for tick in -1...6 {
                let x = limit + (Double(tick) + floor(beat) - beat) * step
                field.stroke(Path { path in
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }, with: .color(AdagioTheme.Colors.border), lineWidth: 0.8)
            }
            for event in events {
                let x = limit + (event.onsetBeats - beat) * step
                let width = max(7, event.durationBeats * step - 3)
                guard x < size.width, x + width > 0, let pitch = event.element.pitch else { continue }
                let y = size.height - 23 - Double(pitch.midi - lowest) / Double(range) * (size.height - 46)
                let current = event.onsetBeats <= beat && beat < event.onsetBeats + event.durationBeats
                let color = current ? AdagioTheme.Colors.accent : AdagioTheme.Colors.success
                field.fill(Path(roundedRect: CGRect(x: x, y: y - 9, width: width, height: 18), cornerRadius: 8),
                           with: .color(color))
                if width >= 28 {
                    field.draw(Text(pitch.displayName).font(.system(size: 10, weight: .bold))
                        .foregroundColor(AdagioTheme.Colors.surface), at: CGPoint(x: x + width / 2, y: y))
                }
            }
            field.stroke(Path { path in
                path.move(to: CGPoint(x: limit, y: 0))
                path.addLine(to: CGPoint(x: limit, y: size.height))
            }, with: .color(AdagioTheme.Colors.ink), lineWidth: 2)
        }
        .frame(height: 126)
        .accessibilityHidden(true)
    }
}
