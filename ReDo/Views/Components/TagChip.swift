import SwiftData
import SwiftUI

/// Figma `.tag`: class label pill.
struct TagChip: View {
    let text: String

    var body: some View {
        Text(text)
            .textStyle(.tag)
            .tracking(0.2)
            .lineLimit(1)
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, Spacing.xs)
            .background(Palette.accentSoft, in: Capsule())
    }
}

#Preview { TagChip(text: "CS 189").padding() }
