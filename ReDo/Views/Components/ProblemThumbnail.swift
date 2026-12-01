import SwiftData
import SwiftUI

/// Figma `.problem-art`: the problem photo on a slightly tilted sheet of "paper"
/// with a tape strip. `large` is the Redo screen version (no tilt).
struct ProblemThumbnail: View {
    let data: Data
    let cacheKey: String
    var text: String = ""
    var label: String = ""
    var size: CGFloat = Metrics.thumb
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack(alignment: .topLeading) {
            Palette.paper
            if !data.isEmpty,
               let image = ThumbnailCache.shared.image(for: data, key: cacheKey,
                                                       maxPixel: size * displayScale * 1.5) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
            } else {
                // Text-only problem (e.g. a pasted LeetCode statement): Figma `.problem-art`.
                VStack(alignment: .leading, spacing: 6) {
                    if !label.isEmpty {
                        Text(label.uppercased())
                            .font(.system(size: 5, weight: .semibold, design: .monospaced))
                            .tracking(0.45)
                            .foregroundStyle(Palette.paperLabel)
                            .lineLimit(1)
                    }
                    Text(text)
                        .font(.system(size: 7, weight: .medium, design: .serif))
                        .foregroundStyle(Palette.paperInk)
                        .lineLimit(5)
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach([1.0, 0.76, 0.87], id: \.self) { width in
                            Rectangle().fill(Palette.paperLine)
                                .frame(width: (size - 16) * width, height: Metrics.hairline)
                        }
                    }
                }
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, 10)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous))
        .shadow(color: Palette.shadow.opacity(0.08), radius: 3.5, y: 2)
        .overlay(alignment: .top) { TapeStrip().offset(y: -2) }
        .rotationEffect(.degrees(Metrics.thumbTilt))
        .accessibilityHidden(true)
    }
}

/// Full-width paper sheet showing a whole photo (Redo screen, Add Problem).
struct PaperImage: View {
    let data: Data
    let cacheKey: String
    var maxHeight: CGFloat? = nil
    var label: String? = nil
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if let label {
                Text(label)
                    .textStyle(.paperLabel)
                    .tracking(0.7)
                    .foregroundStyle(Palette.paperLabel)
            }
            if let image = ThumbnailCache.shared.image(for: data, key: cacheKey,
                                                         maxPixel: 1400 * displayScale / 2) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: maxHeight)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: Radius.paper, style: .continuous))
        .shadow(color: Palette.shadow.opacity(0.1), radius: 12, y: 7)
    }
}

/// Pasted problem text on the Figma "paper" sheet (`.problem-art-large`).
struct PaperText: View {
    let text: String
    var label: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if let label {
                Text(label)
                    .textStyle(.paperLabel)
                    .tracking(0.7)
                    .foregroundStyle(Palette.paperLabel)
            }
            Text(text)
                .textStyle(.paperBody)
                .foregroundStyle(Palette.paperInk)
                .lineSpacing(3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(EdgeInsets(top: 22, leading: Spacing.xl, bottom: 22, trailing: Spacing.xl))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: Radius.paper, style: .continuous))
        .shadow(color: Palette.shadow.opacity(0.1), radius: 12, y: 7)
    }
}

/// Monospaced code / typed solution (Figma `.solution-paper` surface). Long
/// lines scroll sideways instead of wrapping so code keeps its shape.
struct CodeBlock: View {
    let text: String

    var body: some View {
        ScrollView(.horizontal) {
            Text(text)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(Palette.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: true, vertical: false)
                .padding(Spacing.xl)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.paper, style: .continuous))
    }
}

/// A problem or solution side: photo, text, or both.
struct ContentStack: View {
    enum Style { case paper, code }
    let image: Data
    let text: String
    let cacheKey: String
    var label: String? = nil
    var style: Style = .paper
    var maxImageHeight: CGFloat? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                switch style {
                case .paper: PaperText(text: trimmed, label: label)
                case .code: CodeBlock(text: trimmed)
                }
            }
            if !image.isEmpty {
                PaperImage(data: image, cacheKey: cacheKey, maxHeight: maxImageHeight,
                           label: trimmed.isEmpty ? label : nil)
            }
        }
    }
}

struct TapeStrip: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(Palette.accent.opacity(0.2))
            .frame(width: Metrics.tape.width, height: Metrics.tape.height)
            .rotationEffect(.degrees(1))
    }
}
