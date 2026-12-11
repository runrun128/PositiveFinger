import SwiftUI

/// Lets the host app customise the key shape without forking every keyboard view.
public struct KeyboardKeyCornerRadiusKey: EnvironmentKey {
    public static let defaultValue: CGFloat = 8
}

public extension EnvironmentValues {
    var keyboardKeyCornerRadius: CGFloat {
        get { self[KeyboardKeyCornerRadiusKey.self] }
        set { self[KeyboardKeyCornerRadiusKey.self] = newValue }
    }
}

struct KeyBackground: View {
    var backgroundColor: Color
    var borderColor: Color
    var borderWidth: CGFloat
    var size: CGSize
    var shadow: (color: Color, radius: CGFloat, x: CGFloat, y: CGFloat)
    var blendMode: BlendMode
    @Environment(\.keyboardKeyCornerRadius) private var cornerRadius

    var body: some View {
        RoundedRectangle(cornerRadius: max(0, min(18, cornerRadius)))
            .strokeAndFill(
                fillContent: self.backgroundColor,
                strokeContent: self.borderColor,
                lineWidth: self.borderWidth
            )
            .frame(width: self.size.width, height: self.size.height)
            .compositingGroup()
            .shadow(
                color: self.shadow.color,
                radius: self.shadow.radius,
                x: self.shadow.x,
                y: self.shadow.y
            )
            .blendMode(self.blendMode)
    }
}
