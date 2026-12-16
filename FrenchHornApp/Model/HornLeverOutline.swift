import CoreGraphics
import Foundation

/// The double horn's valves and levers as line art, traced from the 3D model in `InstrumentModels/FrenchHorn`
/// (`source/make_app_outline.py` writes the file). Units are millimetres from the top left of the close-up.
struct HornLeverOutline {
    enum Lever: String, CaseIterable {
        case thumb = "T", first = "1", second = "2", third = "3"
    }

    struct Drawing {
        let body: CGPath
        let detail: CGPath
        /// The whole lever, and the spoon the finger rests on.
        let levers: [Lever: (outline: CGPath, touch: CGPath)]
    }

    let size: CGSize
    /// Seen from the front, where the three finger levers are in view.
    let front: Drawing
    /// The thumb lever seen from behind, drawn inside `inset`.
    let thumb: Drawing
    let inset: CGRect

    init(data: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        size = CGSize(width: file.width, height: file.height)
        front = try file.front.drawing()
        thumb = try file.thumb.drawing()
        inset = CGRect(x: file.inset.x - file.inset.radius, y: file.inset.y - file.inset.radius,
                       width: file.inset.radius * 2, height: file.inset.radius * 2)
    }

    private struct File: Decodable {
        struct Part: Decodable {
            struct Key: Decodable { let outline, touch: String }
            let body, detail: String
            let keys: [String: Key]

            func drawing() throws -> Drawing {
                var levers: [Lever: (outline: CGPath, touch: CGPath)] = [:]
                for (name, key) in keys {
                    guard let lever = Lever(rawValue: name) else { throw PathError.unknownLever(name) }
                    levers[lever] = (try HornLeverOutline.path(key.outline), try HornLeverOutline.path(key.touch))
                }
                return Drawing(body: try HornLeverOutline.path(body), detail: try HornLeverOutline.path(detail), levers: levers)
            }
        }
        struct Inset: Decodable { let x, y, radius: CGFloat }
        let width, height: CGFloat
        let front, thumb: Part
        let inset: Inset
    }

    enum PathError: Error { case unknownLever(String), malformed(String) }

    /// Reads the only SVG commands the tracer writes: absolute `M`, `C` and `Z`.
    static func path(_ text: String) throws -> CGPath {
        let path = CGMutablePath()
        var rest = Substring(text)
        while let command = rest.popFirst() {
            let end = rest.firstIndex(where: \.isLetter) ?? rest.endIndex
            let words = rest[..<end].split(separator: " ")
            let numbers = words.compactMap { Double($0) }
            rest = rest[end...]
            guard numbers.count == words.count else { throw PathError.malformed(text) }
            let points = stride(from: 0, to: numbers.count - 1, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
            switch command {
            case "M" where numbers.count == 2:
                path.move(to: points[0])
            case "C" where !path.isEmpty && !points.isEmpty && numbers.count % 6 == 0:
                for i in stride(from: 0, to: points.count, by: 3) {
                    path.addCurve(to: points[i + 2], control1: points[i], control2: points[i + 1])
                }
            case "Z" where numbers.isEmpty && !path.isEmpty:
                path.closeSubpath()
            default:
                throw PathError.malformed(text)
            }
        }
        return path
    }
}

extension Fingering {
    var pressedLevers: Set<HornLeverOutline.Lever> {
        var levers: Set<HornLeverOutline.Lever> = []
        if trigger1 { levers.insert(.thumb) }
        if valve1 { levers.insert(.first) }
        if valve2 { levers.insert(.second) }
        if valve3 { levers.insert(.third) }
        return levers
    }
}

extension Instrument {
    /// The outline shows a double horn. A single horn has no change valve in that place and a triple
    /// has a second thumb lever, so they keep the plain chart.
    var hasLeverOutline: Bool { id == 2 }
}
