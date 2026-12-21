import SwiftUI

/// Glass behind a transparent window (Liquid Glass on macOS 26, a material before that,
/// a plain colour when Reduce Transparency is on).
struct WindowBackdrop: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .padding(.top, 28) // room for the transparent title bar
            .background {
                if reduceTransparency {
                    Color(nsColor: .windowBackgroundColor)
                } else if #available(macOS 26, *) {
                    Color.clear.glassEffect(.regular, in: .rect(cornerRadius: 0))
                } else {
                    Rectangle().fill(.regularMaterial)
                }
            }
            .ignoresSafeArea()
    }
}

extension View {
    func windowBackdrop() -> some View { modifier(WindowBackdrop()) }
}

/// Same glass for the menu-bar popover.
struct MenuBackdrop: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content.background {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else if #available(macOS 26, *) {
                Color.clear.glassEffect(.regular, in: .rect(cornerRadius: 12))
            } else {
                Rectangle().fill(.regularMaterial)
            }
        }
    }
}

extension View {
    func menuBackdrop() -> some View { modifier(MenuBackdrop()) }
}
