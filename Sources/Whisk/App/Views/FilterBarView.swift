import AppKit
import SwiftUI

/// One chip row above the search field, three groups separated by thin
/// bars — the pinned toggle, then source applications, then content
/// categories. Several chips can be active at once; the focused chip is
/// the keyboard cursor (↑/↓ reach the row, ←/→ move, Return toggles) and
/// hovering moves that same focus with the mouse.
struct FilterBarView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The viewport's width, so a row that fits can be stretched to it.
    @State private var rowWidth: CGFloat = 0
    private static let horizontalMargin: CGFloat = 16
    let filters: FilterBarViewState
    var closeRevision = 0
    @State var appsExpanded = false
    @State private var keyboardTarget: String?
    @Environment(\.colorScheme) private var scheme
    /// One cursor at a time: vim's search mode swallows the chip focus.
    var cursorSuppressed = false
    let onToggleApp: (String) -> Void
    let onToggleKind: (String) -> Void
    let onFocusApp: (String) -> Void
    let onFocusKind: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            if appsExpanded && !filters.apps.isEmpty {
                applicationStack.padding(.leading, Self.horizontalMargin)
            }
            chipRail
        }
        .onChange(of: closeRevision) { appsExpanded = false }
        .onChange(of: filters.apps.isEmpty) { if filters.apps.isEmpty { appsExpanded = false } }
    }

    private var chipRail: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(filters.pinned) { chip in
                        ChipButton(
                            chip: chip,
                            focusVisible: !cursorSuppressed,
                            onToggle: { onToggleKind(chip.id) },
                            onFocus: { onFocusKind(chip.id) }
                        ) {
                            HStack(spacing: 5) {
                                chipIcon(chip.icon)
                                Text(chip.label)
                            }
                        }
                        .id(chip.id)
                    }
                    if !filters.pinned.isEmpty && !(filters.apps.isEmpty && filters.kinds.isEmpty) {
                        separator
                    }
                    if !filters.apps.isEmpty {
                        if appsExpanded {
                            ForEach(filters.apps) { chip in
                                ChipButton(
                                    chip: chip,
                                    baseTint: SourceAppStyle.resolve(bundleID: chip.sourceBundleID)
                                        .surfaceTint(dark: scheme == .dark),
                                    focusVisible: !cursorSuppressed,
                                    onToggle: { onToggleApp(chip.id) },
                                    onFocus: { onFocusApp(chip.id) }
                                ) {
                                    HStack(spacing: 5) {
                                        appIcon(chip, size: 18)
                                        Text(chip.label).lineLimit(1)
                                    }
                                }.id(chip.id)
                            }
                        } else {
                            applicationStack.id("source-apps")
                        }
                    }
                    if !filters.apps.isEmpty && !filters.kinds.isEmpty {
                        separator
                    }
                    ForEach(filters.kinds) { chip in
                        ChipButton(
                            chip: chip,
                            focusVisible: !cursorSuppressed,
                            onToggle: { onToggleKind(chip.id) },
                            onFocus: { onFocusKind(chip.id) }
                        ) {
                            HStack(spacing: 5) {
                                chipIcon(chip.icon)
                                Text(chip.label)
                            }
                        }
                        .id(chip.id)
                    }
                }
                .padding(.vertical, 3)
                // Centered under the search capsule while the chips fit: a
                // scroll view hugs the leading edge otherwise. Stretched to
                // the viewport, the stack centers its content; a wider row
                // scrolls as before.
                .frame(minWidth: max(0, rowWidth - 2 * Self.horizontalMargin))
                .background { RailInput(limit: 1150) }
            }
            .contentMargins(.horizontal, Self.horizontalMargin, for: .scrollContent)
            .scrollClipDisabled(!appsExpanded)
            .defaultScrollAnchor(.leading)
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { rowWidth = geometry.size.width }
                        .onChange(of: geometry.size.width) { _, width in rowWidth = width }
                }
            }
            .onChange(of: appsExpanded) { _, expanded in
                if expanded {
                    if let keyboardTarget {
                        proxy.scrollTo(keyboardTarget)
                        self.keyboardTarget = nil
                    } else if let first = filters.pinned.first ?? filters.apps.first {
                        proxy.scrollTo(first.id, anchor: .leading)
                    }
                } else {
                    proxy.scrollTo("source-apps")
                }
            }
            .onChange(of: filters.focusedChipID) { _, id in
                guard let id else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                    if !appsExpanded, !cursorSuppressed, filters.apps.contains(where: { $0.id == id }) {
                        keyboardTarget = id
                        appsExpanded = true
                    } else {
                        proxy.scrollTo(id)
                    }
                }
            }
        }
    }

    @ViewBuilder private func appIcon(_ chip: FilterChip, size: CGFloat) -> some View {
        if let icon = SourceAppStyle.resolve(bundleID: chip.sourceBundleID).icon {
            Image(nsImage: icon).resizable().frame(width: size, height: size)
        } else {
            Text(String(chip.label.prefix(1))).font(.system(size: size * 0.58, weight: .semibold))
                .frame(width: size - 3, height: size - 3)
                .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
        }
    }

    private var applicationStack: some View {
        let active = filters.apps.filter(\.isActive)
        let ink: Color = active.isEmpty ? .primary : .matcha
        return Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { appsExpanded.toggle() }
        } label: {
            HStack(spacing: 5) {
                HStack(spacing: -7) {
                    ForEach(filters.apps.prefix(3)) { chip in
                        appIcon(chip, size: 24)
                            .shadow(color: .black.opacity(0.25), radius: 1, x: -1)
                    }
                }
                if !active.isEmpty {
                    Text(String(active.count)).font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(scheme == .dark ? Color.black : .white)
                        .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                        .background(Color.matcha, in: Capsule())
                }
                Image(systemName: appsExpanded ? "chevron.left" : "chevron.down")
                    .font(.system(size: 9, weight: .bold)).foregroundStyle(ink)
            }
            .padding(.leading, 7).padding(.trailing, 10).frame(height: 32)
            .background(ink.opacity(active.isEmpty ? 0.08 : 0.14), in: Capsule())
            .overlay { Capsule().stroke(ink.opacity(active.isEmpty ? 0.14 : 0.7)) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).fixedSize().linkPointer()
        .accessibilityLabel(localized("Apps"))
        .accessibilityValue(active.map(\.label).joined(separator: ", "))
        .help((active.isEmpty ? Array(filters.apps.prefix(3)) : active).map(\.label).joined(separator: ", "))
    }

    private var separator: some View {
        Rectangle()
            .fill(.white.opacity(0.25))
            .frame(width: 1, height: 16)
            .padding(.horizontal, 4)
            .accessibilityHidden(true)
    }

    @ViewBuilder private func chipIcon(_ icon: ChipIcon?) -> some View {
        switch icon {
        case .resource(let name, let fallback):
            if let image = CategoryIcons.image(named: name) {
                Image(nsImage: image)
                    .resizable()
                    .frame(width: 16, height: 16)
            } else {
                symbol(fallback)
            }
        case .symbol(let name):
            symbol(name)
        case nil:
            EmptyView()
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
    }
}

/// One chip. Like the cards: hovering moves the shared keyboard focus onto
/// it, and focus or an active filter zooms it slightly.
private struct ChipButton<Label: View>: View {
    let chip: FilterChip
    var baseTint: Color?
    var focusVisible = true
    let onToggle: () -> Void
    let onFocus: () -> Void
    @ViewBuilder let label: () -> Label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isFocused: Bool {
        chip.isFocused && focusVisible
    }

    private var zoomed: Bool {
        isFocused || chip.isActive
    }

    var body: some View {
        Button(action: onToggle) {
            label()
        }
        .buttonStyle(FilterChipStyle(isActive: chip.isActive, isFocused: isFocused))
        .accessibilityLabel(chip.accessibilityLabel)
        .accessibilityAddTraits(chip.isActive ? .isSelected : [])
        .linkPointer()
        .scaleEffect(zoomed ? 1.06 : 1)
        // The frosted capsule is an AppKit view and ignores transforms, so
        // it grows geometrically in a measured background — oversize does
        // not push neighbors — while the content scales above it.
        .background {
            GeometryReader { proxy in
                Color.clear
                    .liquidGlass(
                        in: Capsule(),
                        tint: chip.isActive ? Color.matcha.opacity(0.28) : baseTint
                    )
                    .frame(
                        width: proxy.size.width * (zoomed ? 1.06 : 1),
                        height: proxy.size.height * (zoomed ? 1.06 : 1)
                    )
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isFocused)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: chip.isActive)
        .onContinuousHover { phase in
            if case .active = phase, MouseActivity.movedRecently {
                onFocus()
            }
        }
    }
}

private struct FilterChipStyle: ButtonStyle {
    let isActive: Bool
    let isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(isActive ? .semibold : .regular))
            .foregroundStyle(isActive ? Color.matcha : .primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(
                Capsule().strokeBorder(borderColor, lineWidth: isFocused ? 2 : 1)
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
    }

    private var borderColor: Color {
        if isFocused {
            return Color.matcha
        }
        if isActive {
            return Color.matcha.opacity(0.8)
        }
        return .clear
    }
}
