import SwiftUI
import UIKit

/// The double horn's levers with the pressed ones filled in.
struct HornLeverDiagram: View {
    let fingering: Fingering

    /// Parsed once; nil only if the asset is missing, in which case the plain chart still shows the fingering.
    static let outline: HornLeverOutline? = {
        guard let data = NSDataAsset(name: "HornLevers")?.data else { return nil }
        return try? HornLeverOutline(data: data)
    }()

    private var spoken: String {
        let pressed = fingering.pressedLevers
        let names = HornLeverOutline.Lever.allCases.filter(pressed.contains).map { $0 == .thumb ? "thumb" : $0.rawValue }
        return names.isEmpty ? "No levers pressed" : "Pressed: " + names.joined(separator: ", ")
    }

    var body: some View {
        if let outline = Self.outline {
            Canvas { context, size in
                let scale = size.width / outline.size.width
                draw(outline.front, scale: scale, in: context)
                label("From behind", at: CGPoint(x: outline.inset.midX, y: outline.inset.maxY + 10),
                      scale: scale, in: context)
                let circle = Path(ellipseIn: outline.inset.applying(CGAffineTransform(scaleX: scale, y: scale)))
                context.fill(circle, with: .color(AdagioTheme.Colors.surface))
                var inset = context
                inset.clip(to: circle)
                draw(outline.thumb, scale: scale, in: inset)
                context.stroke(circle, with: .color(AdagioTheme.Colors.borderStrong), lineWidth: 1)
            }
            .aspectRatio(outline.size.width / outline.size.height, contentMode: .fit)
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel("Horn levers")
            .accessibilityValue(spoken)
            .accessibilityIdentifier("fingerings.levers")
        }
    }

    private func draw(_ drawing: HornLeverOutline.Drawing, scale: CGFloat, in context: GraphicsContext) {
        // Scale the paths, not the context, so that lines keep their width on every screen.
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let style = { (width: CGFloat) in StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
        let quiet = GraphicsContext.Shading.color(AdagioTheme.Colors.borderStrong)
        context.stroke(Path(drawing.detail).applying(transform), with: .color(AdagioTheme.Colors.border), style: style(0.6))
        context.stroke(Path(drawing.body).applying(transform), with: quiet, style: style(0.8))
        for lever in HornLeverOutline.Lever.allCases {
            guard let shape = drawing.levers[lever] else { continue }
            let pressed = fingering.pressedLevers.contains(lever)
            let touch = Path(shape.touch).applying(transform)
            context.stroke(Path(shape.outline).applying(transform), with: .color(AdagioTheme.Colors.secondaryInk), style: style(0.9))
            context.fill(touch, with: .color(pressed ? AdagioTheme.Colors.success : AdagioTheme.Colors.surface))
            context.stroke(touch, with: .color(pressed ? AdagioTheme.Colors.success : AdagioTheme.Colors.ink), style: style(1.3))
            // The thumb lever is nearly edge-on from the front, so its letter goes in the inset only.
            if lever != .thumb || drawing.levers.count == 1 {
                let name = Text(lever.rawValue).font(.system(size: 9 * max(scale, 1), weight: .semibold))
                    .foregroundColor(pressed ? AdagioTheme.Colors.surface : AdagioTheme.Colors.ink)
                context.draw(name, at: CGPoint(x: touch.boundingRect.midX, y: touch.boundingRect.midY))
            }
        }
    }

    private func label(_ text: String, at point: CGPoint, scale: CGFloat, in context: GraphicsContext) {
        context.draw(Text(text).font(.system(size: 9 * max(scale, 1))).foregroundColor(AdagioTheme.Colors.secondaryInk),
                     at: CGPoint(x: point.x * scale, y: point.y * scale))
    }
}

struct HornLeverDiagram_Previews: PreviewProvider {
    static var previews: some View {
        HornLeverDiagram(fingering: Fingering(id: 0, trigger1: true, valve1: true, valve2: false, valve3: false))
            .padding()
            .background(AdagioTheme.Colors.surface)
    }
}
