import SwiftData
import SwiftUI

/// Figma `.tab-bar`: blurred bar, active icon sits on an accent-soft tile.
struct AppTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let isActive = tab == selection
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 1) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: Metrics.tabIcon, height: Metrics.tabIcon)
                            .background(isActive ? Palette.accentSoft : .clear,
                                        in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .offset(y: isActive ? -1 : 0)
                        Text(tab.title).textStyle(.tabLabel)
                    }
                    .foregroundStyle(isActive ? Palette.accent : Palette.tertiary)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(scale: 0.9))
                .accessibilityAddTraits(isActive ? [.isSelected] : [])
                .animation(.easeOut(duration: 0.2), value: isActive)
            }
        }
        .frame(maxWidth: 480)
        .padding(.horizontal, 34)
        .padding(.top, 9)
        .padding(.bottom, Spacing.xs)
        .frame(maxWidth: .infinity)
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Palette.background.opacity(0.6))
                .ignoresSafeArea(edges: .bottom)
        }
    }
}
