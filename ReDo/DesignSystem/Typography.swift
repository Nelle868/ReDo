import SwiftUI

/// Type scale from the Figma Make CSS. Every token scales with Dynamic Type
/// relative to the closest system text style.
struct TextToken {
    let size: CGFloat
    let weight: Font.Weight
    var design: Font.Design = .default
    let relativeTo: Font.TextStyle

    static let largeTitle    = TextToken(size: 34, weight: .bold, design: .rounded, relativeTo: .largeTitle)
    static let completeTitle = TextToken(size: 30, weight: .bold, relativeTo: .largeTitle)
    static let heroNumber    = TextToken(size: 53, weight: .heavy, design: .rounded, relativeTo: .largeTitle)
    static let summaryTitle  = TextToken(size: 25, weight: .bold, relativeTo: .title)
    static let sectionTitle  = TextToken(size: 21, weight: .bold, design: .rounded, relativeTo: .title2)
    static let ringNumber    = TextToken(size: 21, weight: .bold, relativeTo: .title3)
    static let streakTitle   = TextToken(size: 20, weight: .semibold, relativeTo: .title3)
    static let selfCheck     = TextToken(size: 19, weight: .semibold, relativeTo: .title3)
    static let emptyTitle    = TextToken(size: 18, weight: .semibold, relativeTo: .headline)
    static let cardTitle     = TextToken(size: 17, weight: .semibold, relativeTo: .headline)
    static let button        = TextToken(size: 17, weight: .semibold, relativeTo: .headline)
    static let badgeNumber   = TextToken(size: 16, weight: .bold, relativeTo: .callout)
    static let body          = TextToken(size: 16, weight: .regular, relativeTo: .body)
    static let bodyStrong    = TextToken(size: 16, weight: .semibold, relativeTo: .body)
    static let rowTitle      = TextToken(size: 15, weight: .semibold, relativeTo: .subheadline)
    static let paperBody     = TextToken(size: 15, weight: .regular, design: .serif, relativeTo: .body)
    static let callout       = TextToken(size: 14, weight: .regular, relativeTo: .subheadline)
    static let calloutStrong = TextToken(size: 14, weight: .bold, relativeTo: .subheadline)
    static let caption       = TextToken(size: 13, weight: .regular, relativeTo: .footnote)
    static let captionStrong = TextToken(size: 13, weight: .semibold, relativeTo: .footnote)
    static let gradeLabel    = TextToken(size: 13, weight: .bold, relativeTo: .footnote)
    static let eyebrow       = TextToken(size: 13, weight: .bold, relativeTo: .footnote)
    static let small         = TextToken(size: 12, weight: .regular, relativeTo: .caption)
    static let smallStrong   = TextToken(size: 12, weight: .semibold, relativeTo: .caption)
    static let rankNumber    = TextToken(size: 12, weight: .bold, relativeTo: .caption)
    static let overline      = TextToken(size: 11, weight: .bold, relativeTo: .caption2)
    static let meta          = TextToken(size: 11, weight: .regular, relativeTo: .caption2)
    static let metaStrong    = TextToken(size: 11, weight: .semibold, relativeTo: .caption2)
    static let tag           = TextToken(size: 10, weight: .bold, relativeTo: .caption2)
    static let tabLabel      = TextToken(size: 10, weight: .semibold, relativeTo: .caption2)
    static let paperLabel    = TextToken(size: 8, weight: .semibold, design: .monospaced, relativeTo: .caption2)
}

private struct ScaledFont: ViewModifier {
    let token: TextToken
    @ScaledMetric private var size: CGFloat

    init(_ token: TextToken) {
        self.token = token
        _size = ScaledMetric(wrappedValue: token.size, relativeTo: token.relativeTo)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: token.weight, design: token.design))
    }
}

extension View {
    func textStyle(_ token: TextToken) -> some View { modifier(ScaledFont(token)) }
}
