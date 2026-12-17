import AVFoundation
import SwiftUI

/// The opening: a close pass along the instrument on a dark stage while a few bars of its family play.
///
/// The movies carry their own music and a transparent background. Only targets that bundle
/// `<edition>-intro.mov` have an opening; the others go straight to the app. The movies are
/// built in `InstrumentModels/Intros`.
struct SplashScreen: View {
    /// This edition's opening, in each shape it was filmed in. VoiceOver users go straight in, so speech
    /// and music never overlap. UI tests pass `-skipOpening YES` in debug builds.
    static var films: [SplashFilm] {
        #if DEBUG
        guard !UserDefaults.standard.bool(forKey: "skipOpening") else { return [] }
        #endif
        guard !UIAccessibility.isVoiceOverRunning else { return [] }
        return SplashFilm.bundled(for: .current)
    }

    let films: [SplashFilm]
    var onFinish: () -> Void

    var body: some View {
        GeometryReader { screen in
            // The window decides which film plays, so nothing is loaded until its size is known.
            if let film = SplashFilm.best(of: films, for: screen.size) {
                SplashStage(film: film, size: screen.size, onFinish: onFinish)
            }
        }
        .ignoresSafeArea()
    }
}

/// One filmed version of the opening, and where its title belongs. Positions are shares of the picture.
struct SplashFilm {
    var movie: URL
    /// Width over height.
    var aspect: CGFloat
    /// The size of "Adagio" as a share of the picture's width.
    var lettering: CGFloat
    /// The middle of "Adagio" and the line it stands on.
    var title: CGPoint

    static func bundled(for edition: AppEdition) -> [SplashFilm] {
        // In a wide picture the long instruments leave the lower left free, and the horn leaves the right.
        let wideTitle = edition == .horn ? CGPoint(x: 0.742, y: 0.55) : CGPoint(x: 0.27, y: 0.84)
        let shapes: [(suffix: String, aspect: CGFloat, lettering: CGFloat, title: CGPoint)] = [
            ("", 1080 / 2340, 0.245, CGPoint(x: 0.5, y: 0.841)),
            ("-tall", 1620 / 2250, 0.17, CGPoint(x: 0.5, y: 0.87)),
            ("-wide", 2240 / 1600, 0.125, wideTitle)
        ]
        return shapes.compactMap { shape in
            Bundle.main.url(forResource: "\(edition.rawValue)-intro\(shape.suffix)", withExtension: "mov").map {
                SplashFilm(movie: $0, aspect: shape.aspect, lettering: shape.lettering, title: shape.title)
            }
        }
    }

    /// The film whose shape is nearest the window's.
    static func best(of films: [SplashFilm], for window: CGSize) -> SplashFilm? {
        guard window.width > 0, window.height > 0 else { return nil }
        let wanted = log(window.width / window.height)
        return films.min { abs(log($0.aspect) - wanted) < abs(log($1.aspect) - wanted) }
    }

    /// The picture's size in a window: it fills the window unless that would hide more than a tenth of the picture.
    func size(in window: CGSize) -> CGSize {
        let fitted = min(window.height, window.width / aspect), filled = max(window.height, window.width / aspect)
        let height = min(filled, fitted / 0.9)
        return CGSize(width: height * aspect, height: height)
    }
}

private struct SplashStage: View {
    let size: CGSize
    let onFinish: () -> Void

    @StateObject private var opening: SplashOpening
    @Environment(\.scenePhase) private var scenePhase

    /// `film` counts only the first time: an opening keeps its film if the window changes shape while it plays.
    init(film: SplashFilm, size: CGSize, onFinish: @escaping () -> Void) {
        self.size = size
        self.onFinish = onFinish
        _opening = StateObject(wrappedValue: SplashOpening(film: film, still: UIAccessibility.isReduceMotionEnabled))
    }

    var body: some View {
        let picture = opening.film.size(in: size)
        ZStack {
            Color("IntroStage")
            RadialGradient(colors: [Color(red: 0.19, green: 0.25, blue: 0.21), .clear], center: .init(x: 0.5, y: 0.42),
                           startRadius: 0, endRadius: max(size.width, size.height) * 0.55)
                .opacity(opening.isLit ? 1 : 0)
            Group {
                SplashMovie(player: opening.picture, onReady: opening.raiseCurtain)
                    .opacity(opening.isLit ? 1 : 0)
                    .mask(fade(.horizontal, showing: picture.width < size.width - 1))
                    .mask(fade(.vertical, showing: picture.height < size.height - 1))
                SplashTitle(isShown: opening.showsTitle, writesOn: !opening.still, film: opening.film, picture: picture, window: size)
            }
            .frame(width: picture.width, height: picture.height)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture { opening.finish() }
        .statusBarHidden()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Adagio \(AppEdition.current.openingCaption), opening")
        .accessibilityHint("Skips to the app")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("splash")
        .onAppear { opening.prepare() }
        .onChange(of: opening.isFinished) { _, finished in
            if finished { onFinish() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { opening.finish() }
        }
    }

    /// Where the picture is smaller than the window, its edges melt into the stage.
    private func fade(_ axis: Axis, showing: Bool) -> some View {
        let edge = showing ? 0.06 : 0, end: Color = showing ? .clear : .black
        return LinearGradient(stops: [.init(color: end, location: 0), .init(color: .black, location: edge),
                                      .init(color: .black, location: 1 - edge), .init(color: end, location: 1)],
                              startPoint: axis == .horizontal ? .leading : .top, endPoint: axis == .horizontal ? .trailing : .bottom)
    }
}

/// Runs the opening and always lets go: at the end, on a tap, or if the movie cannot play.
@MainActor
final class SplashOpening: ObservableObject {
    /// When the last chord lands, from `seconds(4)` in the score.
    private static let lastChord = CMTime(value: 326, timescale: 100)

    @Published private(set) var isLit = false
    @Published private(set) var showsTitle = false
    @Published private(set) var isFinished = false

    let film: SplashFilm
    let picture: AVPlayer
    /// With Reduce Motion the picture holds still and a second player carries the music.
    private let sound: AVPlayer
    let still: Bool
    private var observers: [Any] = []
    private var end: NSObjectProtocol?
    private var guardTask: Task<Void, Never>?

    init(film: SplashFilm, still: Bool) {
        self.film = film
        self.still = still
        picture = AVPlayer(url: film.movie)
        sound = still ? AVPlayer(url: film.movie) : picture
    }

    /// Sets everything up in the dark. `raiseCurtain` starts it once the first frame can be drawn.
    func prepare() {
        guard guardTask == nil else { return }
        // Ambient: the silent switch mutes the music, and nothing already playing is interrupted.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient)
        try? session.setActive(true)
        sound.isMuted = session.secondaryAudioShouldBeSilencedHint
        picture.preventsDisplaySleepDuringVideoPlayback = true
        if still {
            picture.isMuted = true
            picture.seek(to: CMTime(value: 5, timescale: 1), toleranceBefore: .zero, toleranceAfter: .zero)
        }
        observers.append(sound.addBoundaryTimeObserver(forTimes: [NSValue(time: Self.lastChord)], queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                self?.showsTitle = true
            }
        })
        end = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification,
                                                     object: sound.currentItem, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
        guardTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { self?.finish() }
        }
    }

    func raiseCurtain() {
        guard !isLit, !isFinished else { return }
        withAnimation(.easeOut(duration: 0.5)) { isLit = true }
        sound.play()
    }

    func finish() {
        guard !isFinished else { return }
        isFinished = true
        guardTask?.cancel()
        observers.forEach(sound.removeTimeObserver)
        observers = []
        if let end { NotificationCenter.default.removeObserver(end) }
        Task { [sound, picture] in
            for step in stride(from: 9, through: 0, by: -1) {
                sound.volume = Float(step) / 10
                try? await Task.sleep(for: .milliseconds(35))
            }
            sound.pause()
            picture.pause()
            // A tool that has opened in the meantime has set its own category; leave its session alone.
            let session = AVAudioSession.sharedInstance()
            if session.category == .ambient {
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }
}

/// "Adagio" in script, drawn on from left to right, with the instrument beneath it. Both lines are
/// measured against the movie so they clear the instrument at every screen size.
private struct SplashTitle: View {
    let isShown: Bool
    /// False with Reduce Motion: the name fades in instead.
    let writesOn: Bool
    let film: SplashFilm
    let picture: CGSize
    let window: CGSize

    var body: some View {
        let size = picture.width * film.lettering
        // Where the window crops the picture, the caption still clears its lower edge by a twentieth.
        let lowest = (picture.height + window.height) / 2 - window.height * 0.05 - size * 0.59
        let line = min(picture.height * film.title.y, lowest)
        ZStack(alignment: .top) {
            Color.clear
            Text("Adagio")
                .font(.custom("SnellRoundhand", fixedSize: size))
                .fixedSize()
                .padding(size * 0.4)               // the script swings outside its own bounds
                .mask(alignment: .leading) { pen }
                .opacity(isShown ? 1 : 0)
                .animation(writesOn ? .easeOut(duration: 0.2) : .easeOut(duration: 1), value: isShown)
                .alignmentGuide(.top) { $0[.firstTextBaseline] - line }
            Text(AppEdition.current.openingCaption)
                .font(.system(size: size * 0.212, design: .serif))
                .tracking(size * 0.012)
                .opacity(isShown ? 0.85 : 0)
                .animation(.easeInOut(duration: 0.9).delay(0.65), value: isShown)
                .alignmentGuide(.top) { $0[.firstTextBaseline] - line - size * 0.53 }
        }
        .offset(x: picture.width * (film.title.x - 0.5))
        .foregroundColor(Color(red: 0.945, green: 0.953, blue: 0.918))
    }

    private var pen: some View {
        GeometryReader { name in
            let soft = name.size.width * 0.25
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: name.size.width + soft)
                .offset(x: isShown || !writesOn ? 0 : -name.size.width - soft)
                .animation(.easeInOut(duration: 1.3), value: isShown)
        }
    }
}

private struct SplashMovie: UIViewRepresentable {
    let player: AVPlayer
    let onReady: () -> Void

    func makeUIView(context: Context) -> Screen {
        let view = Screen()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.movie.videoGravity = .resizeAspect
        // Without an alpha-capable format the transparent background would play as black.
        view.movie.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        view.ready = view.movie.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async(execute: onReady)
        }
        view.movie.player = player
        return view
    }

    func updateUIView(_ view: Screen, context: Context) {}

    final class Screen: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var movie: AVPlayerLayer { layer as! AVPlayerLayer }
        var ready: NSKeyValueObservation?
    }
}
