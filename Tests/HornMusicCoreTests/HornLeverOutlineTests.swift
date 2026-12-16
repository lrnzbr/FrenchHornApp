import CoreGraphics
import XCTest
@testable import HornMusicCore

final class HornLeverOutlineTests: XCTestCase {
    private func shippedOutline() throws -> HornLeverOutline {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try HornLeverOutline(data: Data(contentsOf: root.appendingPathComponent(
            "FrenchHornApp/Assets.xcassets/HornLevers.dataset/HornLevers.json")))
    }

    func testShippedFileHasEveryLeverInView() throws {
        let outline = try shippedOutline()
        let page = CGRect(origin: .zero, size: outline.size)
        XCTAssertEqual(Set(outline.front.levers.keys), Set(HornLeverOutline.Lever.allCases))
        XCTAssertEqual(Set(outline.thumb.levers.keys), [.thumb])
        for lever in HornLeverOutline.Lever.allCases {
            let touch = try XCTUnwrap(outline.front.levers[lever]).touch
            XCTAssertFalse(touch.isEmpty)
            XCTAssertTrue(page.contains(touch.boundingBoxOfPath), "\(lever)")
        }
        XCTAssertTrue(page.contains(outline.inset))
        XCTAssertTrue(outline.inset.contains(try XCTUnwrap(outline.thumb.levers[.thumb]).touch.boundingBoxOfPath))
        XCTAssertTrue(page.intersects(outline.front.body.boundingBoxOfPath))
    }

    func testFingerLeversRunInOrderWithoutOverlapping() throws {
        let levers = try shippedOutline().front.levers
        let boxes = try [HornLeverOutline.Lever.first, .second, .third].map { try XCTUnwrap(levers[$0]).touch.boundingBoxOfPath }
        XCTAssertLessThan(boxes[0].maxX, boxes[1].minX)
        XCTAssertLessThan(boxes[1].maxX, boxes[2].minX)
    }

    func testPressedLeversMatchEveryDoubleHornFingering() {
        for fingering in instruments[1].fingerings.values.joined() {
            let pressed = fingering.pressedLevers
            XCTAssertEqual(pressed.contains(.thumb), fingering.trigger1)
            XCTAssertEqual(pressed.contains(.first), fingering.valve1)
            XCTAssertEqual(pressed.contains(.second), fingering.valve2)
            XCTAssertEqual(pressed.contains(.third), fingering.valve3)
            XCTAssertFalse(fingering.trigger2)
        }
    }

    func testOnlyTheDoubleHornUsesTheOutline() {
        XCTAssertEqual(instruments.filter(\.hasLeverOutline).map(\.name), ["Double Horn in F/B♭"])
    }

    func testPathReaderTakesRepeatedCurvesAndRejectsAnythingElse() throws {
        let path = try HornLeverOutline.path("M1 2C1 3 4 5 6 7 8 9 10 11 12 13Z M0 0")
        XCTAssertEqual(path.currentPoint, .zero)
        XCTAssertTrue(path.boundingBoxOfPath.contains(CGPoint(x: 11.9, y: 12.9)))
        for bad in ["L1 2", "M1", "M1 2C1 2 3", "M1 xC", "C1 2 3 4 5 6"] {
            XCTAssertThrowsError(try HornLeverOutline.path(bad), bad)
        }
    }
}
