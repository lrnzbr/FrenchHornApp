import AVFoundation
import SwiftUI

/// The opening: a close pass along the instrument on a dark stage while a few bars of its family play.
///
/// The movie carries its own music and a transparent background. Only targets that bundle
/// `<edition>-intro.mov` have an opening; the others go straight to the app. The movies are
/// built in `InstrumentModels/Intros`.
struct SplashScreen: View {
    /// This edition's opening. VoiceOver users go straight in, so speech and music never overlap.
    /// UI tests pass `-skipOpening YES` in debug builds.
    static var movie: URL? {
        #if DEBUG
        guard !UserDefaults.standard.bool(forKey: "skipOpening") else { return nil }
        #endif
        guard !UIAccessibility.isVoiceOverRunning else { return nil }
        return Bundle.main.url(forResource: "\(AppEdition.current.rawValue)-intro", withExtension: "mov")
    }

    var onFinish: () -> Void

    @StateObject private var opening: SplashOpening
    @Environment(\.scenePhase) private var scenePhase

    init(movie: URL, onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        _opening = StateObject(wrappedValue: SplashOpening(movie: movie, still: UIAccessibility.isReduceMotionEnabled))
    }

    var body: some View {
        GeometryReader { screen in
            ZStack {
                Color("IntroStage")
                RadialGradient(colors: [Color(red: 0.19, green: 0.25, blue: 0.21), .clear], center: .init(x: 0.5, y: 0.42),
                               startRadius: 0, endRadius: max(screen.size.width, screen.size.height) * 0.55)
                    .opacity(opening.isLit ? 1 : 0)
                SplashMovie(player: opening.picture, onReady: opening.raiseCurtain)
                    .opacity(opening.isLit ? 1 : 0)
                    .mask(sideFade(in: screen.size))
                SplashTitle(isShown: opening.showsTitle, writesOn: !opening.still, screen: screen.size)
            }
        }
        .ignoresSafeArea()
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

    /// The movie is phone-shaped. On wider screens its edges melt into the stage.
    private func sideFade(in size: CGSize) -> some View {
        let width = min(size.width, size.height * SplashOpening.aspect)
        let edge = width < size.width - 1 ? 0.06 : 0
        return LinearGradient(stops: [.init(color: edge > 0 ? .clear : .black, location: 0), .init(color: .black, location: edge),
                                      .init(color: .black, location: 1 - edge), .init(color: edge > 0 ? .clear : .black, location: 1)],
                              startPoint: .leading, endPoint: .trailing)
            .frame(width: width)
    }
}

/// Runs the opening and always lets go: at the end, on a tap, or if the movie cannot play.
@MainActor
final class SplashOpening: ObservableObject {
    static let aspect: CGFloat = 1080 / 2340
    /// When the last chord lands, from `seconds(4)` in the score.
    private static let lastChord = CMTime(value: 326, timescale: 100)

    @Published private(set) var isLit = false
    @Published private(set) var showsTitle = false
    @Published private(set) var isFinished = false

    let picture: AVPlayer
    /// With Reduce Motion the picture holds still and a second player carries the music.
    private let sound: AVPlayer
    let still: Bool
    private var observers: [Any] = []
    private var end: NSObjectProtocol?
    private var guardTask: Task<Void, Never>?

    init(movie: URL, still: Bool) {
        self.still = still
        picture = AVPlayer(url: movie)
        sound = still ? AVPlayer(url: movie) : picture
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
    let screen: CGSize

    var body: some View {
        let width = min(screen.width, screen.height * SplashOpening.aspect)
        ZStack(alignment: .top) {
            Color.clear
            Text("Adagio")
                .font(.custom("SnellRoundhand", fixedSize: width * 0.245))
                .fixedSize()
                .padding(width * 0.1)               // the script swings outside its own bounds
                .mask(alignment: .leading) { pen }
                .opacity(isShown ? 1 : 0)
                .animation(writesOn ? .easeOut(duration: 0.2) : .easeOut(duration: 1), value: isShown)
                .alignmentGuide(.top) { $0[.firstTextBaseline] - screen.height * 0.841 }
            Text(AppEdition.current.openingCaption)
                .font(.system(size: width * 0.052, design: .serif))
                .tracking(width * 0.003)
                .opacity(isShown ? 0.85 : 0)
                .animation(.easeInOut(duration: 0.9).delay(0.65), value: isShown)
                .alignmentGuide(.top) { $0[.firstTextBaseline] - screen.height * 0.901 }
        }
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
