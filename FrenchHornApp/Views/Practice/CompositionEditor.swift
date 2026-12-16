import AdagioCore
import SwiftUI
import UniformTypeIdentifiers

struct CompositionEditor: View {
    let profile: InstrumentProfile
    let original: Score?
    @ObservedObject var library: StudioLibrary

    @State private var title: String
    @State private var tempo: Double
    @State private var bars: [[ScoreElement]]
    @State private var activeBar = 0
    @State private var selected: Int?
    @State private var pitch: SpelledPitch
    @State private var value = NoteValue.quarter
    @State private var dotted = false
    @State private var resolution: Confirmation?
    @State private var error: String?
    @State private var showingExport = false
    @State private var playScore: Score?
    @State private var id = UUID().uuidString
    @Environment(\.dismiss) private var dismiss

    private enum Confirmation: String, Identifiable {
        case discard = "Discard unsaved changes?"
        case delete = "Delete this composition?"
        var id: Self { self }
    }

    init(profile: InstrumentProfile, original: Score?, library: StudioLibrary) {
        self.profile = profile
        self.original = original
        self.library = library
        _title = State(initialValue: original?.title ?? "Untitled melody")
        _tempo = State(initialValue: original?.tempo ?? 80)
        _bars = State(initialValue: original?.measures.map(\.elements) ?? [[]])
        _pitch = State(initialValue: SpelledPitch(.G, octave: 4))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    metadata
                    measure
                    entry
                    actions
                    if let error {
                        Text(error).foregroundStyle(AdagioTheme.Colors.attention)
                    }
                }
                .frame(maxWidth: 650)
                .padding(AdagioTheme.Space.lg)
                .frame(maxWidth: .infinity)
            }
            .background(AdagioTheme.Colors.canvas.ignoresSafeArea())
            .navigationTitle(original == nil ? "New composition" : "Edit composition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        if hasChanges { resolution = .discard } else { dismiss() }
                    }
                    .accessibilityIdentifier("studio.editor.close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(!canSave)
                        .accessibilityIdentifier("studio.editor.save")
                }
            }
        }
        .confirmationDialog(resolution?.rawValue ?? "", isPresented: Binding(
            get: { resolution != nil }, set: { if !$0 { resolution = nil } }
        ), titleVisibility: .visible, presenting: resolution) { item in
            switch item {
            case .discard: Button("Discard changes", role: .destructive) { dismiss() }
            case .delete: Button("Delete composition", role: .destructive) { delete() }
            }
        }
        .fileExporter(isPresented: $showingExport, document: StudioScoreDocument(score: currentScore),
                      contentType: .json, defaultFilename: currentScore.title) { result in
            if case .failure(let error) = result { self.error = error.localizedDescription }
        }
        .sheet(item: $playScore) { score in
            StudioRunView(score: score, profile: profile, library: library, recordsResult: !hasChanges && original != nil)
        }
        .foregroundStyle(AdagioTheme.Colors.ink)
        .tint(AdagioTheme.Colors.accent)
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Title").font(.subheadline.weight(.medium))
            TextField("Title", text: $title)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("studio.editor.title")
            Stepper(value: $tempo, in: 45...160, step: 1) {
                Label("\(Int(tempo)) BPM", systemImage: "metronome")
            }
            Text("\(profile.name) · Treble clef · 4/4")
                .font(.subheadline)
                .foregroundStyle(AdagioTheme.Colors.secondaryInk)
        }
        .adagioSurface()
    }

    private var measure: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Previous bar", systemImage: "chevron.left") { showBar(activeBar - 1) }
                    .labelStyle(.iconOnly).buttonStyle(AdagioSecondaryButtonStyle())
                    .disabled(activeBar == 0)
                Spacer()
                Text("Bar \(activeBar + 1) of \(bars.count)")
                    .font(.subheadline.monospacedDigit())
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Next bar", systemImage: "chevron.right") { showBar(activeBar + 1) }
                    .labelStyle(.iconOnly).buttonStyle(AdagioSecondaryButtonStyle())
                    .disabled(activeBar + 1 >= bars.count)
            }
            PracticeStaff(measure: Measure(elements: bars[activeBar]), number: activeBar + 1, activeIndex: selected)
            if !bars[activeBar].isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(bars[activeBar].indices, id: \.self) { index in
                            let element = bars[activeBar][index]
                            Button { select(index) } label: {
                                Text(element.pitch?.displayName ?? "Rest")
                                    .foregroundStyle(selected == index ? AdagioTheme.Colors.success : AdagioTheme.Colors.ink)
                            }
                            .buttonStyle(AdagioSecondaryButtonStyle())
                            .accessibilityLabel(element.spokenName)
                            .accessibilityAddTraits(selected == index ? .isSelected : [])
                        }
                    }
                }
            }
            HStack {
                Text("\(remaining.formatted(.number.precision(.fractionLength(0...4)))) beats open")
                    .foregroundStyle(AdagioTheme.Colors.secondaryInk)
                    .font(.subheadline)
                Spacer()
                Button("Add bar", systemImage: "plus") {
                    bars.append([])
                    showBar(bars.count - 1)
                }
                .frame(minHeight: 44)
                .disabled(bars.count >= 16 || bars.last?.isEmpty != false)
                .accessibilityIdentifier("studio.editor.bar")
            }
        }
        .adagioSurface()
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(selected == nil ? "Add to bar" : "Edit selected event")
                .font(.headline)
            HStack {
                Text("Pitch")
                Spacer()
                Picker("Pitch", selection: $pitch) {
                    ForEach(pitches, id: \.self) { pitch in
                        Text(pitch.displayName).tag(pitch)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("studio.editor.pitch")
            }
            HStack {
                Text("Duration")
                Spacer()
                Picker("Duration", selection: $value) {
                    ForEach(NoteValue.allCases, id: \.self) { value in Text(value.rawValue.capitalized).tag(value) }
                }
                .pickerStyle(.menu)
            }
            Toggle("Dotted duration", isOn: $dotted)
                .disabled(value == .sixteenth)
                .onChange(of: value) { _, value in
                    if value == .sixteenth { dotted = false }
                }
            ViewThatFits(in: .horizontal) {
                HStack { writeNote; writeRest }
                VStack(alignment: .leading) { writeNote; writeRest }
            }
            if let selected {
                HStack {
                    Button("Deselect") { self.selected = nil }
                    Spacer()
                    Button("Remove event", role: .destructive) {
                        bars[activeBar].remove(at: selected)
                        self.selected = nil
                    }
                }
                .buttonStyle(.borderless)
                .padding(.vertical, 6)
            }
        }
        .adagioSurface()
    }

    private var writeNote: some View {
        Button(selected == nil ? "Add note" : "Replace with note") {
            write(.note(pitch, value, dots: dotted ? 1 : 0))
        }
        .buttonStyle(AdagioSecondaryButtonStyle())
        .disabled(!fits)
        .accessibilityIdentifier("studio.editor.note")
    }

    private var writeRest: some View {
        Button(selected == nil ? "Add rest" : "Replace with rest") {
            write(.rest(value, dots: dotted ? 1 : 0))
        }
        .buttonStyle(AdagioSecondaryButtonStyle())
        .disabled(!fits)
        .accessibilityIdentifier("studio.editor.rest")
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                playScore = currentScore
            } label: {
                Label("Play composition", systemImage: "play.fill")
            }
            .buttonStyle(AdagioPrimaryButtonStyle())
            .disabled(!canSave)
            .accessibilityIdentifier("studio.editor.play")
            Button("Export score JSON", systemImage: "square.and.arrow.up") { showingExport = true }
                .disabled(!canSave)
            Text("Open beats are filled with rests in playback and saved scores.")
                .font(.footnote)
                .foregroundStyle(AdagioTheme.Colors.secondaryInk)
            if original != nil {
                Button("Delete composition", role: .destructive) { resolution = .delete }
                    .padding(.top, 8)
            }
        }
    }

    private var pitches: [SpelledPitch] {
        profile.writtenRange.flatMap { midi in
            let sharp = SpelledPitch(midi: midi)
            let flat = SpelledPitch(midi: midi, prefer: .flats)
            return sharp == flat ? [sharp] : [sharp, flat]
        }
    }

    private var remaining: Double {
        4 - bars[activeBar].reduce(0) { $0 + $1.duration.beats }
    }

    private var fits: Bool {
        let recovered = selected.map { bars[activeBar][$0].duration.beats } ?? 0
        return RhythmicDuration(value, dots: dotted ? 1 : 0).beats <= remaining + recovered
    }

    private var hasChanges: Bool {
        title != (original?.title ?? "Untitled melody") || tempo != (original?.tempo ?? 80) ||
            bars != (original?.measures.map(\.elements) ?? [[]])
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            bars.joined().contains { $0.pitch != nil }
    }

    private var currentScore: Score {
        let length = bars.lastIndex(where: { !$0.isEmpty }).map { $0 + 1 } ?? 1
        let restValues = NoteValue.allCases
        let measures = bars.prefix(length).map { elements in
            var filled = elements
            var beat = filled.reduce(0) { $0 + $1.duration.beats }
            while beat < 4 {
                // Choose the longest rest aligned to the metrical grid.
                let gap = 4 - beat
                guard let rest = restValues.first(where: {
                    $0.beats <= gap && beat.truncatingRemainder(dividingBy: $0.beats) == 0
                }) else { break }
                filled.append(.rest(rest))
                beat += rest.beats
            }
            return Measure(elements: filled)
        }
        return Score(id: original?.id ?? id, revision: (original?.revision ?? 0) + (original == nil || hasChanges ? 1 : 0),
                     title: title.trimmingCharacters(in: .whitespacesAndNewlines), composer: original?.composer ?? "",
                     tempo: tempo, instrumentID: profile.id, measures: measures)
    }

    private func showBar(_ index: Int) {
        guard bars.indices.contains(index) else { return }
        activeBar = index
        selected = nil
    }

    private func select(_ index: Int) {
        selected = index
        let element = bars[activeBar][index]
        if let note = element.pitch { pitch = note }
        value = element.duration.value
        dotted = element.duration.dots > 0
    }

    private func write(_ element: ScoreElement) {
        guard fits else { return }
        if let selected {
            bars[activeBar][selected] = element
            self.selected = nil
        } else {
            bars[activeBar].append(element)
        }
    }

    private func save() {
        do {
            try library.save(currentScore)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func delete() {
        guard let original else { return }
        do {
            try library.remove(original)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct StudioScoreDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let score: Score

    init(score: Score) { self.score = score }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        score = try JSONDecoder().decode(Score.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return FileWrapper(regularFileWithContents: try encoder.encode(score.validated()))
    }
}
