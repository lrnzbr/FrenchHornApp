import AdagioCore
import Foundation
import SwiftUI

@MainActor
final class StudioLibrary: ObservableObject {
    @Published private(set) var compositions: [Score] = []
    @Published private(set) var bestRuns: [String: RunSummary] = [:]
    @Published private(set) var loadError: String?

    private static let progressKey = "adagio.studio.bestRuns.v1"
    private let folder = URL.applicationSupportDirectory.appending(path: "Adagio", directoryHint: .isDirectory)

    init() {
        do {
            let url = folder.appending(path: "Compositions.json")
            if FileManager.default.fileExists(atPath: url.path) {
                compositions = try JSONDecoder().decode([Score].self, from: Data(contentsOf: url))
            }
        } catch {
            loadError = "Saved compositions could not be opened."
        }
        if let data = UserDefaults.standard.data(forKey: Self.progressKey),
           let stored = try? JSONDecoder().decode([String: RunSummary].self, from: data) {
            bestRuns = stored
        }
    }

    func save(_ score: Score) throws {
        let score = try score.validated()
        try write([score] + compositions.filter { $0.id != score.id })
    }

    func remove(_ score: Score) throws {
        try write(compositions.filter { $0.id != score.id })
    }

    private func write(_ scores: [Score]) throws {
        if loadError != nil { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(scores)
        try data.write(to: folder.appending(path: "Compositions.json"), options: .atomic)
        compositions = scores
    }

    func best(for score: Score) -> RunSummary? {
        bestRuns[runKey(for: score)]
    }

    func record(_ result: RunSummary, for score: Score) {
        if let best = best(for: score), best.scorePercent >= result.scorePercent { return }
        bestRuns[runKey(for: score)] = result
        if let data = try? JSONEncoder().encode(bestRuns) {
            UserDefaults.standard.set(data, forKey: Self.progressKey)
        }
    }

    private func runKey(for score: Score) -> String { "\(score.id)@\(score.revision)" }
}

struct PracticeStudioView: View {
    let profile: InstrumentProfile
    var isActive: Bool

    @StateObject private var library = StudioLibrary()
    @State private var page = Page.etudes
    @State private var destination: Destination?

    private enum Page: String, CaseIterable {
        case etudes = "Etudes"
        case compose = "Compose"
    }

    private enum Destination: Identifiable {
        case lesson(WoodwindLesson)
        case composition(Score?)
        var id: String {
            switch self {
            case .lesson(let lesson): return lesson.id
            case .composition(let score): return score?.id ?? "new-score"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AdagioTheme.Space.lg) {
                Picker("Practice section", selection: $page) {
                    ForEach(Page.allCases, id: \.self) { item in Text(item.rawValue).tag(item) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("studio.section")
                switch page {
                case .etudes: etudes
                case .compose: compositions
                }
            }
            .frame(maxWidth: 660)
            .padding(.horizontal, AdagioTheme.Space.xl)
            .padding(.vertical, AdagioTheme.Space.md)
            .frame(maxWidth: .infinity)
        }
        .fullScreenCover(item: $destination) { item in
            switch item {
            case .lesson(let lesson):
                StudioRunView(score: lesson.score, profile: profile, lesson: lesson, library: library)
            case .composition(let original):
                CompositionEditor(profile: profile, original: original, library: library)
            }
        }
        .onChange(of: isActive) { _, active in
            if !active { destination = nil }
        }
    }

    private var etudes: some View {
        let lessons = WoodwindLessons.path(for: profile)
        return VStack(alignment: .leading, spacing: AdagioTheme.Space.md) {
            VStack(alignment: .leading, spacing: 6) {
                Text(profile.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AdagioTheme.Colors.accent)
                Text(profile.family == .flute ? "Tone, octaves and articulation" : "From open G to the register break")
                    .font(.system(.title, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                Text("Read the score, hear the line or play for stars.")
                    .foregroundStyle(AdagioTheme.Colors.secondaryInk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, AdagioTheme.Space.sm)

            ForEach(lessons) { lesson in
                Button { destination = .lesson(lesson) } label: {
                    HStack(spacing: 13) {
                        StudioLessonMark(lesson: lesson)
                            .frame(width: 44, height: 44)
                            .background(AdagioTheme.Colors.successMuted, in: .rect(cornerRadius: 12))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(lesson.score.title).font(.headline)
                            Text(lesson.focus).font(.subheadline)
                                .foregroundStyle(AdagioTheme.Colors.secondaryInk)
                        }
                        .layoutPriority(1)
                        Spacer(minLength: 0)
                        if let best = library.best(for: lesson.score) {
                            StudioStars(count: best.stars)
                                .accessibilityLabel("Best result, \(best.stars) of 3 stars")
                        }
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                            .foregroundStyle(AdagioTheme.Colors.secondaryInk)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .adagioSurface()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("studio.lesson.\(lesson.id)")
            }
        }
    }

    private var compositions: some View {
        let scores = library.compositions.filter { $0.instrumentID == profile.id }
        return VStack(alignment: .leading, spacing: AdagioTheme.Space.md) {
            Button {
                destination = .composition(nil)
            } label: {
                Label("New composition", systemImage: "plus")
            }
            .buttonStyle(AdagioPrimaryButtonStyle())
            .disabled(library.loadError != nil)
            .accessibilityIdentifier("studio.composition.new")

            if let message = library.loadError {
                Text(message).foregroundStyle(AdagioTheme.Colors.attention)
            } else if scores.isEmpty {
                Text("Write a melody on the staff, hear it back and play it with generated backing.")
                    .foregroundStyle(AdagioTheme.Colors.secondaryInk)
                    .padding(.vertical, AdagioTheme.Space.sm)
            }

            ForEach(scores) { score in
                Button { destination = .composition(score) } label: {
                    HStack {
                        Image(systemName: "music.quarternote.3")
                        VStack(alignment: .leading, spacing: 4) {
                            Text(score.title).font(.headline)
                            Text("\(score.measures.count) bars · \(Int(score.tempo)) BPM")
                                .font(.subheadline).foregroundStyle(AdagioTheme.Colors.secondaryInk)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold)).accessibilityHidden(true)
                    }
                    .adagioSurface()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("studio.composition.saved")
            }
        }
    }
}

struct StudioStars: View {
    let count: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3) { index in
                Image(systemName: index < count ? "star.fill" : "star")
            }
        }
        .font(.caption)
        .foregroundStyle(AdagioTheme.Colors.accent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) of 3 stars")
    }
}

private struct StudioLessonMark: View {
    let lesson: WoodwindLesson

    var body: some View {
        Canvas { context, size in
            let notes = Array(lesson.score.allElements.compactMap(\.pitch).prefix(5))
            let low = notes.map(\.midi).min() ?? 60
            let high = notes.map(\.midi).max() ?? 60
            let rise = max(high - low, 4)
            for row in 0..<3 {
                let y = 15.0 + Double(row * 7)
                let line = Path { path in
                    path.move(to: .init(x: 8, y: y))
                    path.addLine(to: .init(x: size.width - 8, y: y))
                }
                context.stroke(line, with: .color(AdagioTheme.Colors.success.opacity(0.25)), lineWidth: 0.7)
            }
            for (index, note) in notes.enumerated() {
                let x = 9 + Double(index) * 6.5
                let y = 29 - Double(note.midi - low) / Double(rise) * 15
                context.fill(Path(ellipseIn: CGRect(x: x, y: y - 2, width: 5, height: 4)),
                             with: .color(AdagioTheme.Colors.success))
            }
        }
    }
}
