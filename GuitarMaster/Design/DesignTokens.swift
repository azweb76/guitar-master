import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// HIG-aligned design tokens shared with PianoMaster and Arizona Fit — Music restraint, system materials, SF Pro.
enum DesignTokens {
    static let accent = Color.accentColor

    static let spaceXXS: CGFloat = 4
    static let spaceXS: CGFloat = 8
    static let spaceSM: CGFloat = 12
    static let spaceMD: CGFloat = 16
    static let spaceLG: CGFloat = 24
    static let spaceXL: CGFloat = 32

    /// Continuous corner radius matching system grouped cards.
    static let cornerRadius: CGFloat = 12

    // Listening feedback — system hues, not neon.
    static let right = Color.green
    static let close = Color.orange
    static let wrong = Color.red

    enum TypeStyle {
        static let hero = Font.largeTitle.weight(.bold)
        static let title = Font.title2.weight(.semibold)
        static let body = Font.body
        static let caption = Font.caption
        /// Big note / chord names and numbers (tuner, current note, BPM).
        static func bigNumber(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .rounded) }
    }

    static var groupedBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemGroupedBackground)
        #else
        Color.gray.opacity(0.08)
        #endif
    }

    static var secondaryGroupedBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemGroupedBackground)
        #else
        Color.gray.opacity(0.12)
        #endif
    }
}

struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(DesignTokens.spaceMD)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DesignTokens.secondaryGroupedBackground, in: RoundedRectangle(cornerRadius: DesignTokens.cornerRadius, style: .continuous))
    }
}

extension View {
    func gmCard() -> some View {
        modifier(CardBackground())
    }
}
