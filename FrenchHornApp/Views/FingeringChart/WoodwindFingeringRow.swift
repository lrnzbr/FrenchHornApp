import AdagioCore
import SwiftUI

struct WoodwindFingeringRow: View {
    let profile: InstrumentProfile
    let fingering: FingeringSpec
    let index: Int

    private var flute: Bool { profile.family == .flute }
    private var title: String { index == 0 ? "Primary fingering" : "Alternate \(index)" }

    private var pressedKeys: String {
        let names = profile.keys.filter(fingering.isPressed).map { key in
            switch key {
            case "T": return "Thumb"
            case "Reg": return "Register"
            case "SideEb": return "Side E♭"
            default:
                if key.count == 2, let finger = key.last, finger.isNumber {
                    return "\(key.first == "L" ? "Left" : "Right") \(finger)"
                }
                return Self.shortName(key)
            }
        }
        return names.isEmpty ? "Open · no keys pressed" : names.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            Canvas { context, size in
                // Keep symbol sizes in the same proportions when the panel gets narrower.
                let height: CGFloat = flute ? 142 : 255
                let scale = min(size.width / 300, size.height / height, 1.2)
                var diagram = context
                diagram.translateBy(x: (size.width - 300 * scale) / 2, y: (size.height - height * scale) / 2)
                diagram.scaleBy(x: scale, y: scale)
                if flute { drawFlute(in: diagram) } else { drawClarinet(in: diagram) }
            }
            .frame(height: flute ? 158 : 278)
            .background(AdagioTheme.Colors.successMuted, in: .rect(cornerRadius: 14))
            .accessibilityHidden(true)
            HStack(spacing: 16) {
                legend("Press", isPressed: true)
                legend("Open", isPressed: false)
            }
            Text(pressedKeys)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AdagioTheme.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(pressedKeys)
        .accessibilityIdentifier("fingerings.row.\(index)")
    }

    private func drawFlute(in context: GraphicsContext) {
        let tube = Path(roundedRect: CGRect(x: 12, y: 67, width: 276, height: 22), cornerRadius: 10)
        context.fill(tube, with: .color(AdagioTheme.Colors.surface))
        context.stroke(tube, with: .color(AdagioTheme.Colors.borderStrong), lineWidth: 1.1)
        let embouchure = Path(ellipseIn: CGRect(x: 25, y: 74, width: 12, height: 8))
        context.fill(embouchure, with: .color(AdagioTheme.Colors.secondaryInk))
        rail(from: CGPoint(x: 51, y: 78), to: CGPoint(x: 275, y: 78), in: context)
        twoHands(y: 78, left: [78, 104, 130], right: [160, 186, 212], vertical: false, in: context)
        caption("Left hand", x: 103, y: 22, in: context)
        caption("Right hand", x: 195, y: 22, in: context)
        for (key, x) in [("G#", 132.0), ("Eb", 218.0), ("C#", 246.0), ("C", 274.0)] {
            rail(from: CGPoint(x: x, y: 78), to: CGPoint(x: x, y: 48), in: context)
            keycap(key, x: x, y: 48, width: 24, in: context)
        }
        rail(from: CGPoint(x: 78, y: 78), to: CGPoint(x: 78, y: 110), in: context)
        keycap("T", x: 78, y: 110, width: 22, in: context)
        caption("Thumb", x: 78, y: 131, in: context)
    }

    private func drawClarinet(in context: GraphicsContext) {
        let body = Path { path in
            path.move(to: CGPoint(x: 143, y: 15))
            path.addLine(to: CGPoint(x: 157, y: 15))
            path.addLine(to: CGPoint(x: 165, y: 38))
            path.addLine(to: CGPoint(x: 165, y: 215))
            path.addQuadCurve(to: CGPoint(x: 174, y: 235), control: CGPoint(x: 165, y: 227))
            path.addQuadCurve(to: CGPoint(x: 126, y: 235), control: CGPoint(x: 150, y: 247))
            path.addQuadCurve(to: CGPoint(x: 135, y: 215), control: CGPoint(x: 135, y: 227))
            path.addLine(to: CGPoint(x: 135, y: 38))
            path.closeSubpath()
        }
        context.fill(body, with: .color(AdagioTheme.Colors.surface))
        context.stroke(body, with: .color(AdagioTheme.Colors.borderStrong), lineWidth: 1.1)

        twoHands(y: 150, left: [69, 94, 119], right: [150, 175, 200], vertical: true, in: context)
        caption("Left hand", x: 208, y: 83, in: context)
        caption("Right hand", x: 89, y: 161, in: context)
        for (key, x, y) in [("Reg", 103.0, 37.0), ("T", 102, 62), ("A", 194, 37), ("G#", 194, 62),
                            ("C#", 100, 121), ("SideEb", 210, 126), ("Ab", 193, 196), ("E", 192, 224),
                            ("F", 219, 224), ("F#", 248, 224)] {
            rail(from: CGPoint(x: 150, y: y), to: CGPoint(x: x, y: y), in: context)
            keycap(key, x: x, y: y, width: key == "SideEb" ? 49 : 28, in: context)
        }
        caption("Thumb", x: 79, y: 21, in: context)
        caption("Little-finger keys", x: 218, y: 246, in: context)
    }

    private func twoHands(y: Double, left: [Double], right: [Double], vertical: Bool, in context: GraphicsContext) {
        for (hand, locations) in [("L", left), ("R", right)] {
            for (index, location) in locations.enumerated() {
                keycap("\(hand)\(index + 1)", x: vertical ? y : location,
                       y: vertical ? location : y, width: 21, in: context)
            }
        }
    }

    private func keycap(_ key: String, x: Double, y: Double, width: Double, in context: GraphicsContext) {
        let active = fingering.isPressed(key)
        let color = active ? AdagioTheme.Colors.success : AdagioTheme.Colors.secondaryInk
        let outline = Path(roundedRect: CGRect(x: x - width / 2, y: y - 9, width: width, height: 18), cornerRadius: 8)
        context.fill(outline, with: .color(active ? color : AdagioTheme.Colors.surface))
        context.stroke(outline, with: .color(color), lineWidth: active ? 1.6 : 0.9)
        context.draw(Text(Self.shortName(key)).font(.system(size: 9, weight: .semibold))
            .foregroundColor(active ? AdagioTheme.Colors.canvas : AdagioTheme.Colors.ink), at: CGPoint(x: x, y: y))
    }

    private func rail(from start: CGPoint, to end: CGPoint, in context: GraphicsContext) {
        context.stroke(Path { path in
            path.move(to: start)
            path.addLine(to: end)
        }, with: .color(AdagioTheme.Colors.borderStrong), lineWidth: 1)
    }

    private func caption(_ text: String, x: Double, y: Double, in context: GraphicsContext) {
        context.draw(Text(text).font(.system(size: 10, weight: .medium))
            .foregroundColor(AdagioTheme.Colors.secondaryInk), at: CGPoint(x: x, y: y))
    }

    private func legend(_ title: String, isPressed: Bool) -> some View {
        Label {
            Text(title).font(.caption)
        } icon: {
            Image(systemName: isPressed ? "circle.fill" : "circle")
                .font(.caption2)
                .foregroundStyle(isPressed ? AdagioTheme.Colors.success : AdagioTheme.Colors.secondaryInk)
        }
    }

    private static func shortName(_ key: String) -> String {
        if key == "SideEb" { return "Side E♭" }
        return key.replacingOccurrences(of: "#", with: "♯").replacingOccurrences(of: "b", with: "♭")
    }
}

struct WoodwindReference: View {
    let family: InstrumentFamily
    let soundingMIDI: Int
    let isActive: Bool
    let instrumentID: Int

    @StateObject private var player = StudioTransport()

    var body: some View {
        VStack(spacing: 5) {
            Button {
                if player.isRunning { player.stop() }
                else { player.playPrompt([soundingMIDI], family: family) }
            } label: {
                Label(player.isRunning ? "Stop reference" : "Play reference",
                      systemImage: player.isRunning ? "stop.fill" : "play.fill")
            }
            .buttonStyle(AdagioPrimaryButtonStyle())
            .disabled(!isActive)
            .accessibilityIdentifier("reference.transport")
            if let message = player.error {
                Text(message).font(.footnote).foregroundStyle(AdagioTheme.Colors.attention)
            }
        }
        .onChange(of: soundingMIDI) { _, _ in player.stop() }
        .onChange(of: instrumentID) { _, _ in player.stop() }
        .onChange(of: isActive) { _, active in if !active { player.stop() } }
        .stopPlaybackOnAudioChange { player.stop() }
    }
}
