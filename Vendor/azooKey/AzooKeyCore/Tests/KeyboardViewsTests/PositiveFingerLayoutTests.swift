import CustardKit
import XCTest
@testable import KeyboardViews

final class PositiveFingerLayoutTests: XCTestCase {
    func testSettingsEmojiAndGlobeAreVisibleInEveryTypingLayout() throws {
        let layouts: [Custard] = [
            .positiveFingerFlickJapanese, .positiveFingerFlickEnglish, .positiveFingerFlickNumbers,
            .positiveFingerQwertyJapanese, .positiveFingerQwertyEnglish,
            .positiveFingerQwertyNumbers(customKeys: .defaultValue), .positiveFingerQwertySymbols
        ]
        for layout in layouts {
            try layout.interface.validate()
            let keys = layout.interface.keys
            XCTAssertTrue(keys.values.contains(.system(.positiveFingerSettings)), layout.identifier)
            XCTAssertTrue(keys.values.contains(.system(.changeKeyboard)), layout.identifier)
            XCTAssertTrue(keys.values.contains(.system(.enter)), layout.identifier)
            XCTAssertTrue(keys.values.contains { key in
                guard case let .custom(custom) = key else { return false }
                return custom.press_actions == [.moveTab(.system(.emoji_tab))]
            }, layout.identifier)
            if layout.interface.keyStyle == .tenkeyStyle {
                XCTAssertEqual(keys[.gridFit(.init(x: 4, y: 2, width: 1, height: 2))], .system(.enter))
                XCTAssertEqual(keys[.gridFit(.init(x: 0, y: 0, height: 0.8))], .system(.positiveFingerSettings))
            } else {
                XCTAssertEqual(keys[.gridFit(.init(x: 5.55, y: 3, width: 2.5))], .system(.qwertySpace))
            }
            checkGrid(layout)
        }
    }

    func testEnglishShiftSitsInsideBothKeyGrids() {
        XCTAssertEqual(
            Custard.positiveFingerQwertyEnglish.interface.keys[.gridFit(.init(x: 0, y: 2, width: 1.4))],
            .system(.qwertyShift)
        )
        XCTAssertEqual(
            Custard.positiveFingerFlickEnglish.interface.keys[.gridFit(.init(x: 1, y: 3))],
            .system(.flickShift)
        )
    }

    private func checkGrid(_ custard: Custard) {
        guard case let .gridFit(layout) = custard.interface.keyLayout else {
            XCTFail("Expected a grid")
            return
        }
        let positions = custard.interface.keys.keys.compactMap { key -> GridFitPositionSpecifier? in
            guard case let .gridFit(position) = key else { return nil }
            return position
        }
        let epsilon = 0.0001
        for (index, a) in positions.enumerated() {
            XCTAssertGreaterThanOrEqual(a.x, 0)
            XCTAssertGreaterThanOrEqual(a.y, 0)
            XCTAssertLessThanOrEqual(a.x + a.width, Double(layout.rowCount) + epsilon)
            XCTAssertLessThanOrEqual(a.y + a.height, Double(layout.columnCount) + epsilon)
            for b in positions.dropFirst(index + 1) {
                let horizontalOverlap = min(a.x + a.width, b.x + b.width) - max(a.x, b.x)
                let verticalOverlap = min(a.y + a.height, b.y + b.height) - max(a.y, b.y)
                XCTAssertFalse(horizontalOverlap > epsilon && verticalOverlap > epsilon, custard.identifier)
            }
        }
    }
}
