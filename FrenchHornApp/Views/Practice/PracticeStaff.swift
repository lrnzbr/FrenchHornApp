import AdagioCore
import CoreText
import SwiftUI

/// One self-contained line of treble notation. Positions and glyph paths follow the
/// notation prototype's SMuFL renderer, using the shared score model for notes and rests.
struct PracticeStaff: View {
    let measure: Measure
    let number: Int
    var activeIndex: Int? = nil
    var showsMeter = true

    private static let musicFont: CTFont = {
        if let url = Bundle.main.url(forResource: "Bravura", withExtension: "otf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return CTFontCreateWithName("Bravura" as CFString, 32, nil)
    }()
    private let middleY: CGFloat = 65

    var body: some View {
        ViewThatFits(in: .horizontal) {
            staff.frame(minWidth: minimumWidth)
            ScrollView(.horizontal) {
                staff.frame(width: minimumWidth)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Measure \(number)")
        .accessibilityValue(measure.elements.map(\.spokenName).joined(separator: ", "))
    }

    private var minimumWidth: CGFloat {
        (showsMeter ? 66 : 48) + 25 * CGFloat(measure.elements.count) + 14
    }

    private var staff: some View {
        Canvas { context, size in
            let ink = AdagioTheme.Colors.ink
            let start: CGFloat = showsMeter ? 66 : 48
            let end = size.width - 10
            let cell = (end - start) / CGFloat(max(1, measure.elements.count))
            for row in -2...2 {
                let y = middleY + CGFloat(row * 8)
                line(CGPoint(x: 8, y: y), CGPoint(x: end, y: y), ink.opacity(0.68), 0.8, context)
            }
            line(CGPoint(x: end, y: middleY - 16), CGPoint(x: end, y: middleY + 16), ink, 1, context)
            glyph(0xE050, CGPoint(x: 22, y: middleY - 2), ink, context)
            if showsMeter {
                for shift in [-8.0, 8.0] {
                    glyph(0xE084, CGPoint(x: 44, y: middleY + shift), ink, context)
                }
            }
            var accidentals: [Int: AdagioCore.Accidental] = [:]
            var index = 0
            var beat = 0.0
            while index < measure.elements.count {
                let first = measure.elements[index]
                let next = measure.elements.indices.contains(index + 1) ? measure.elements[index + 1] : nil
                let beamed = beat.rounded(.down) == beat && first.pairableEighth && next?.pairableEighth == true
                let group = beamed ? [first, measure.elements[index + 1]] : [first]
                let up = group.compactMap { $0.pitch?.staffPosition }.reduce(0, +) < group.count * 6
                let positions = group.compactMap { $0.pitch.map { staffY($0.staffPosition) } }
                let beamY: CGFloat? = beamed ? (up ? positions.min().map { $0 - 23 } : positions.max().map { $0 + 23 }) : nil
                for (offset, element) in group.enumerated() {
                    let eventIndex = index + offset
                    let x = start + cell * (CGFloat(eventIndex) + 0.5)
                    let active = eventIndex == activeIndex
                    let color = active ? AdagioTheme.Colors.success : ink
                    if active {
                        let area = CGRect(x: x - cell / 2, y: 9, width: cell, height: 105)
                        context.fill(Path(roundedRect: area, cornerRadius: 8),
                                     with: .color(AdagioTheme.Colors.success.opacity(0.13)))
                    }
                    draw(element, at: x, color: color, up: up, beamY: beamY,
                         accidentals: &accidentals, context: context)
                    beat += element.duration.beats
                }
                if let beamY {
                    let firstX = start + cell * (CGFloat(index) + 0.5) + (up ? 4.4 : -4.4)
                    line(CGPoint(x: firstX, y: beamY), CGPoint(x: firstX + cell, y: beamY), ink, 3, context)
                }
                index += group.count
            }
        }
        .frame(height: 122)
    }

    private func draw(_ element: ScoreElement, at x: CGFloat, color: Color, up: Bool,
                      beamY: CGFloat?, accidentals: inout [Int: AdagioCore.Accidental],
                      context: GraphicsContext) {
        let value = element.duration.value
        guard let pitch = element.pitch else {
            let code: UniChar = switch value {
            case .whole: 0xE4E3
            case .half: 0xE4E4
            case .quarter: 0xE4E5
            case .eighth: 0xE4E6
            case .sixteenth: 0xE4E7
            }
            let y = middleY + (value == .whole ? -6 : value == .half ? -2 : 0)
            glyph(code, CGPoint(x: x, y: y), color, context)
            dots(element.duration.dots, at: CGPoint(x: x + 9, y: y), color: color, context: context)
            return
        }

        let position = pitch.staffPosition
        let y = staffY(position)
        let ledgers: [Int] = if position <= 0 {
            Array(stride(from: 0, through: position, by: -2))
        } else if position >= 12 {
            Array(stride(from: 12, through: position, by: 2))
        } else { [] }
        for ledger in ledgers {
            let ledgerY = staffY(ledger)
            line(CGPoint(x: x - 8, y: ledgerY), CGPoint(x: x + 8, y: ledgerY), color, 0.8, context)
        }

        if pitch.accidental != accidentals[position, default: .natural] {
            let code: UniChar = switch pitch.accidental {
            case .flat: 0xE260
            case .natural: 0xE261
            case .sharp: 0xE262
            case .doubleSharp: 0xE263
            case .doubleFlat: 0xE264
            }
            glyph(code, CGPoint(x: x - 11, y: y), color, context)
            accidentals[position] = pitch.accidental
        }

        let head: UniChar = value == .whole ? 0xE0A2 : value == .half ? 0xE0A3 : 0xE0A4
        glyph(head, CGPoint(x: x, y: y), color, context)
        dots(element.duration.dots, at: CGPoint(x: x + 9, y: position.isMultiple(of: 2) ? y - 4 : y),
             color: color, context: context)

        guard value != .whole else { return }
        let stemX = x + (up ? 4.4 : -4.4)
        let tip = beamY ?? y + (up ? -25 : 25)
        line(CGPoint(x: stemX, y: y), CGPoint(x: stemX, y: tip), color, 1.2, context)
        guard beamY == nil, value == .eighth || value == .sixteenth else { return }
        for flag in 0..<(value == .eighth ? 1 : 2) {
            let direction: CGFloat = up ? 1 : -1
            let start = tip + CGFloat(flag) * 5 * direction
            let path = Path { path in
                path.move(to: CGPoint(x: stemX, y: start))
                path.addQuadCurve(to: CGPoint(x: stemX + 7, y: start + 12 * direction),
                                  control: CGPoint(x: stemX + 8, y: start + 5 * direction))
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
    }

    private func staffY(_ position: Int) -> CGFloat { middleY + CGFloat(6 - position) * 4 }

    private func line(_ from: CGPoint, _ to: CGPoint, _ color: Color,
                      _ width: CGFloat, _ context: GraphicsContext) {
        context.stroke(Path { path in
            path.move(to: from)
            path.addLine(to: to)
        }, with: .color(color), lineWidth: width)
    }

    private func glyph(_ code: UniChar, _ center: CGPoint, _ color: Color, _ context: GraphicsContext) {
        var character = code
        var glyph: CGGlyph = 0
        let font = Self.musicFont
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1),
              let original = CTFontCreatePathForGlyph(font, glyph, nil) else { return }
        let bounds = original.boundingBoxOfPath
        var transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: center.x - bounds.midX, ty: center.y + bounds.midY)
        if let path = original.copy(using: &transform) {
            context.fill(Path(path), with: .color(color))
        }
    }

    private func dots(_ count: Int, at point: CGPoint, color: Color, context: GraphicsContext) {
        for dot in 0..<count {
            glyph(0xE1E7, CGPoint(x: point.x + CGFloat(dot) * 4, y: point.y), color, context)
        }
    }
}

extension ScoreElement {
    var spokenName: String {
        let dots = duration.dots == 1 ? "dotted " : ""
        return "\(pitch?.displayName ?? "Rest"), \(dots)\(duration.value.rawValue)"
    }

    fileprivate var pairableEighth: Bool {
        pitch != nil && duration.value == .eighth && duration.dots == 0
    }
}
