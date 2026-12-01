import SwiftData
import SwiftUI

/// Figma `.primary-button`.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.button)
            .foregroundStyle(Palette.onAccent)
            .frame(maxWidth: .infinity, minHeight: Metrics.primaryButton)
            .background(Palette.accent, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
            .accentShadow(opacity: isEnabled ? 0.24 : 0)
            .opacity(isEnabled ? 1 : 0.38)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.press, value: configuration.isPressed)
    }
}

/// Secondary action in the same footprint (accent-soft fill).
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.button)
            .foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity, minHeight: Metrics.primaryButton)
            .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.press, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle { static var primary: PrimaryButtonStyle { .init() } }
extension ButtonStyle where Self == SecondaryButtonStyle { static var secondary: SecondaryButtonStyle { .init() } }
extension ButtonStyle where Self == PressableStyle { static var pressable: PressableStyle { .init() } }

/// Figma `.icon-button` (40pt circle).
struct CircleIconButton: View {
    let systemName: String
    let label: String
    var size: CGFloat = Metrics.iconButton
    var fill: Color = Palette.headerButton
    var tint: Color = Palette.secondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(fill, in: Circle())
        }
        .buttonStyle(PressableStyle(scale: 0.92))
        .accessibilityLabel(label)
    }
}

/// Figma `.section-heading`.
struct SectionHeading: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .textStyle(.sectionTitle)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.s)
            if let detail {
                Text(detail)
                    .textStyle(.caption)
                    .foregroundStyle(Palette.secondary)
            }
        }
        .padding(.horizontal, Spacing.xxs)
    }
}

/// Figma `.filter-row button`.
struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .textStyle(.captionStrong)
                .lineLimit(1)
                .foregroundStyle(isSelected ? Palette.onAccent : Palette.secondary)
                .padding(.horizontal, 13)
                .frame(minHeight: Metrics.chip)
                .background(isSelected ? Palette.accent : Palette.surface, in: Capsule())
        }
        .buttonStyle(PressableStyle(scale: 0.95))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.easeOut(duration: 0.2), value: isSelected)
    }
}

/// Figma `.ring`: white conic progress around an accent disc.
struct ProgressRing: View {
    let done: Int
    let total: Int

    private var fraction: Double { total == 0 ? 1 : min(1, Double(done) / Double(total)) }

    var body: some View {
        ZStack {
            Circle().fill(Palette.onAccent.opacity(0.2))
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Palette.onAccent, style: StrokeStyle(lineWidth: Metrics.ringLine))
                .rotationEffect(.degrees(-90))
                .padding(Metrics.ringLine / 2)
            Circle().fill(Palette.accent).padding(Metrics.ringLine)
            VStack(spacing: Spacing.xs) {
                Text("\(done)").textStyle(.ringNumber).contentTransition(.numericText())
                Text("of \(total)").textStyle(.tag).fontWeight(.regular).opacity(0.7)
            }
            .foregroundStyle(Palette.onAccent)
        }
        .frame(width: Metrics.ring, height: Metrics.ring)
        .shadow(color: Palette.ringShadow.opacity(0.2), radius: 9, y: 5)
        .animation(.easeInOut(duration: 0.4), value: fraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(total) done today")
    }
}

/// Figma `.empty-small`.
struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .medium))
                .padding(.bottom, Spacing.s)
            Text(title).textStyle(.emptyTitle).foregroundStyle(Palette.text)
            Text(message).textStyle(.callout).multilineTextAlignment(.center)
        }
        .foregroundStyle(Palette.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .padding(.horizontal, Spacing.xl)
    }
}

/// Centers content and caps it at a readable width on iPad / wide windows.
struct ReadableWidth: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    var maxWidth: CGFloat = Metrics.readableWidth

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, sizeClass == .regular ? Spacing.screenRegular : Spacing.screen)
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    func readableWidth(_ maxWidth: CGFloat = Metrics.readableWidth) -> some View {
        modifier(ReadableWidth(maxWidth: maxWidth))
    }
}
