import CustardKit

extension Custard {
    static let positiveFingerFlickJapanese = positiveFingerFlick(.flickJapanese, layout: .japanese)
    static let positiveFingerFlickEnglish = positiveFingerFlick(.flickEnglish, layout: .english)
    static let positiveFingerFlickNumbers = positiveFingerFlick(.flickNumberSymbols, layout: .numbers)

    private enum FlickLayout {
        case japanese, english, numbers
    }

    private static func positiveFingerFlick(_ base: Custard, layout: FlickLayout) -> Custard {
        var custard = base
        var keys = custard.interface.keys
        switch layout {
        case .japanese:
            keys[.gridFit(.init(x: 0, y: 1))] = positiveFingerTab(label: .text("ABC"), destination: .user_english)
        case .english:
            keys[.gridFit(.init(x: 0, y: 1))] = positiveFingerTab(label: .text("かな"), destination: .user_japanese)
            keys[.gridFit(.init(x: 1, y: 3))] = .system(.flickShift)
        case .numbers:
            keys[.gridFit(.init(x: 0, y: 0))] = positiveFingerTab(label: .text("かな"), destination: .user_japanese)
            keys[.gridFit(.init(x: 0, y: 1))] = positiveFingerTab(label: .text("ABC"), destination: .user_english)
        }
        keys[.gridFit(.init(x: 0, y: 2))] = positiveFingerTab(label: .systemImage("face.smiling"), destination: .emoji_tab)
        // Keep the original two-row Enter key. Place all controls in the left column.
        let controls = (0..<4).compactMap { row in
            keys.removeValue(forKey: .gridFit(.init(x: 0, y: Double(row))))
        }
        let leftColumn = [CustardInterfaceKey.system(.positiveFingerSettings)] + controls
        for (row, key) in leftColumn.enumerated() {
            keys[.gridFit(.init(x: 0, y: Double(row) * 0.8, height: 0.8))] = key
        }
        custard.interface.keys = keys
        return custard
    }

    private static func positiveFingerTab(
        label: CustardKeyLabelStyle,
        destination: TabData.SystemTab
    ) -> CustardInterfaceKey {
        .custom(.init(
            design: .init(label: label, color: .special),
            press_actions: [.moveTab(.system(destination))],
            longpress_actions: .none,
            variations: [],
            shows_tap_bubble: false
        ))
    }
}
