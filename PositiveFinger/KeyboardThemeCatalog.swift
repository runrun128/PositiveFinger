import Foundation
import SwiftUI
import UIKit
import AzooKeyUtils
import KeyboardThemes

/// A portable description of a keyboard look. The same colours drive the in-app
/// preview and the real azooKey theme, so what the user buys is what they see.
struct KeyboardThemeSpec: Identifiable, Hashable {
    enum Pattern: String, CaseIterable, Hashable { case none, dots, grid, waves }

    let id: String
    let name: String
    let subtitle: String
    let backgroundColor: String
    let keyFillColor: String
    let specialKeyFillColor: String
    let textColor: String
    let cornerRadius: Double
    let borderWidth: Double
    let shadow: Bool
    let pattern: Pattern
    let bold: Bool

    var background: Color { Color(hex: backgroundColor) }
    var keyFill: Color { Color(hex: keyFillColor) }
    var specialFill: Color { Color(hex: specialKeyFillColor) }
    var text: Color { Color(hex: textColor) }

    func makeTheme(existingID: Int? = nil) -> AzooKeyTheme {
        AzooKeyTheme(
            id: existingID,
            backgroundColor: .color(background),
            picture: patternImage.map { .uiImage($0) } ?? .none,
            textColor: .color(text),
            textFont: bold ? .bold : .regular,
            resultTextColor: .color(text),
            resultBackgroundColor: .color(background),
            borderColor: .color(text.opacity(0.08)),
            borderWidth: borderWidth,
            normalKeyFillColor: .color(keyFill),
            specialKeyFillColor: .color(specialFill),
            pushedKeyFillColor: .color(keyFill.opacity(0.72)),
            keyShadow: shadow ? .init(color: .color(.black.opacity(0.12)), radius: 1, x: 0, y: 1) : nil
        )
    }

    /// Tileable, low-contrast pattern drawn once per theme install.
    private var patternImage: UIImage? {
        guard pattern != .none else { return nil }
        let size = CGSize(width: 72, height: 72)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            let ink = UIColor(text).withAlphaComponent(0.08)
            ink.setStroke()
            ink.setFill()
            switch pattern {
            case .none:
                break
            case .dots:
                for x in stride(from: 9.0, to: size.width, by: 18) {
                    for y in stride(from: 9.0, to: size.height, by: 18) {
                        context.cgContext.fillEllipse(in: CGRect(x: x, y: y, width: 3, height: 3))
                    }
                }
            case .grid:
                context.cgContext.setLineWidth(0.6)
                for x in stride(from: 0.0, to: size.width, by: 18) {
                    context.cgContext.move(to: CGPoint(x: x, y: 0))
                    context.cgContext.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in stride(from: 0.0, to: size.height, by: 18) {
                    context.cgContext.move(to: CGPoint(x: 0, y: y))
                    context.cgContext.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.cgContext.strokePath()
            case .waves:
                context.cgContext.setLineWidth(1)
                for y in stride(from: 10.0, to: size.height, by: 24) {
                    let path = UIBezierPath()
                    path.move(to: CGPoint(x: 0, y: y))
                    var x = 0.0
                    while x < size.width {
                        path.addQuadCurve(to: CGPoint(x: x + 18, y: y), controlPoint: CGPoint(x: x + 9, y: y - 6))
                        x += 18
                    }
                    path.stroke()
                }
            }
        }
    }
}

enum KeyboardThemeCatalog {
    static let all: [KeyboardThemeSpec] = [
        .init(id: "default", name: "いつものキーボード", subtitle: "標準のキーボード配色。",
              backgroundColor: "F6F3EA", keyFillColor: "FFFFFF", specialKeyFillColor: "E6E1D6",
              textColor: "262139", cornerRadius: 6, borderWidth: 0, shadow: false, pattern: .none, bold: false),
        .init(id: "theme_soda", name: "ソーダ", subtitle: "しゅわっと軽やかなキーボード。",
              backgroundColor: "E8F7FB", keyFillColor: "FFFFFF", specialKeyFillColor: "CDEEF7",
              textColor: "133A4A", cornerRadius: 10, borderWidth: 0, shadow: false, pattern: .dots, bold: false),
        .init(id: "sakura", name: "さくら", subtitle: "やわらかな春色のキーボード。",
              backgroundColor: "FFF0F5", keyFillColor: "FFFFFF", specialKeyFillColor: "FFD9E7",
              textColor: "4A2333", cornerRadius: 12, borderWidth: 0, shadow: false, pattern: .waves, bold: false),
        .init(id: "night", name: "よるのしずく", subtitle: "落ち着いた夜のキーボード。",
              backgroundColor: "1B1B2F", keyFillColor: "2E2E4A", specialKeyFillColor: "232338",
              textColor: "F7F3EA", cornerRadius: 10, borderWidth: 1, shadow: true, pattern: .grid, bold: true)
    ]

    static func spec(id: String) -> KeyboardThemeSpec? {
        all.first { $0.id == id }
    }
}

/// Writes themes into the azooKey App Group container and remembers which catalog item
/// produced each theme file so repeated applications overwrite instead of piling up.
enum KeyboardThemeStore {
    static let selectedThemeKey = "pf_keyboard_theme_id"
    static let cornerRadiusKey = "pf_keyboard_corner_radius"
    private static func indexKey(_ id: String) -> String { "pf_keyboard_theme_index_" + id }
    static var defaults: UserDefaults? { UserDefaults(suiteName: PositiveActivityStore.appGroupID) }

    static func cornerRadius() -> CGFloat {
        guard let value = defaults?.object(forKey: cornerRadiusKey) as? Double else { return 6 }
        return CGFloat(max(0, min(16, value)))
    }

    static var selectedThemeID: String {
        defaults?.string(forKey: selectedThemeKey) ?? "default"
    }

    @discardableResult
    static func install(_ spec: KeyboardThemeSpec) throws -> Int {
        var manager = ThemeIndexManager.load()
        let stored = defaults?.integer(forKey: indexKey(spec.id)) ?? 0
        let theme = spec.makeTheme(existingID: stored > 0 ? stored : nil)
        let index = try manager.saveTheme(theme: theme)
        manager.select(at: index)
        defaults?.set(index, forKey: indexKey(spec.id))
        defaults?.set(spec.cornerRadius, forKey: cornerRadiusKey)
        defaults?.set(spec.id, forKey: selectedThemeKey)
        return index
    }

    static func resetToDefault() {
        var manager = ThemeIndexManager.load()
        manager.select(at: 0)
        defaults?.set(6.0, forKey: cornerRadiusKey)
        defaults?.set("default", forKey: selectedThemeKey)
    }

    /// Applies the server profile on launch when it differs from the local keyboard.
    static func reconcile(profileTheme: String, isOwned: Bool) {
        let target = (profileTheme == "default" || isOwned) ? profileTheme : "default"
        guard target != selectedThemeID else { return }
        if target == "default" {
            resetToDefault()
        } else if let spec = KeyboardThemeCatalog.spec(id: target) {
            try? install(spec)
        }
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

/// A lightweight mock so shoppers can compare themes without summoning the keyboard.
struct KeyboardThemePreview: View {
    let spec: KeyboardThemeSpec

    private let rows = [["あ", "か", "さ", "た", "な"], ["は", "ま", "や", "ら", "わ"]]

    var body: some View {
        VStack(spacing: 7) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { key in
                        Text(key)
                            .font(.system(size: 15, weight: spec.bold ? .bold : .regular, design: .rounded))
                            .foregroundStyle(spec.text)
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(spec.keyFill, in: RoundedRectangle(cornerRadius: spec.cornerRadius))
                            .overlay(RoundedRectangle(cornerRadius: spec.cornerRadius)
                                .stroke(spec.borderWidth > 0 ? spec.text.opacity(0.15) : .clear, lineWidth: spec.borderWidth))
                    }
                }
            }
            HStack(spacing: 6) {
                Text("ABC").font(.system(size: 11, weight: .bold, design: .rounded))
                Text("space").font(.system(size: 11, weight: .bold, design: .rounded)).frame(maxWidth: .infinity)
                Text("return").font(.system(size: 11, weight: .bold, design: .rounded))
            }
            .foregroundStyle(spec.text)
            .frame(height: 30)
            .background(spec.specialFill, in: RoundedRectangle(cornerRadius: spec.cornerRadius))
        }
        .padding(12)
        .background {
            ZStack {
                spec.background
                if spec.pattern != .none {
                    ThemePatternView(pattern: spec.pattern, color: spec.text)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("キーボードテーマ、\(spec.name)")
    }
}

private struct ThemePatternView: View {
    let pattern: KeyboardThemeSpec.Pattern
    let color: Color

    var body: some View {
        Canvas { context, size in
            let ink = color.opacity(0.08)
            switch pattern {
            case .none:
                break
            case .dots:
                for x in stride(from: 8.0, to: size.width, by: 20) {
                    for y in stride(from: 8.0, to: size.height, by: 20) {
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3)), with: .color(ink))
                    }
                }
            case .grid:
                for x in stride(from: 0.0, to: size.width, by: 18) {
                    context.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) }, with: .color(ink), lineWidth: 0.6)
                }
                for y in stride(from: 0.0, to: size.height, by: 18) {
                    context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(ink), lineWidth: 0.6)
                }
            case .waves:
                for y in stride(from: 10.0, to: size.height, by: 22) {
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: y))
                    var x = 0.0
                    while x < size.width {
                        path.addQuadCurve(to: CGPoint(x: x + 18, y: y), control: CGPoint(x: x + 9, y: y - 6))
                        x += 18
                    }
                    context.stroke(path, with: .color(ink), lineWidth: 1)
                }
            }
        }
        .allowsHitTesting(false)
    }
}
