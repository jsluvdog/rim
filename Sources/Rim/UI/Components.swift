import SwiftUI
import AppKit

/// Frosted window background that samples what is behind the window.
/// Popovers already have one, so only regular windows need it. Follows Reduce Transparency automatically.
struct GlassBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// A titled group of rows on one card. Put a `RowDivider` between rows.
struct RimSection<Accessory: View, Content: View>: View {
    private let title: String?
    private let accessory: Accessory
    private let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    private var shape: some InsettableShape { RoundedRectangle(cornerRadius: 12, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                HStack {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    accessory
                }
                .padding(.horizontal, 12)
            }
            VStack(spacing: 0) { content }
                .background(Color.rimCardFill)
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color.rimCardBorder, lineWidth: 1))
        }
    }
}

extension RimSection where Accessory == EmptyView {
    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, content: content) { EmptyView() }
    }
}

/// Hairline between rows, aligned with the row titles.
struct RowDivider: View {
    var body: some View {
        Divider().padding(.leading, 42)
    }
}

extension View {
    /// Padding shared by every row of a `RimSection`.
    func rimRowPadding() -> some View {
        padding(.horizontal, 12).padding(.vertical, 8)
    }
}

/// Symbol in the leading column of a row.
struct RowIcon: View {
    let name: String
    var isDimmed = false

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(isDimmed ? .tertiary : .secondary)
            .frame(width: 20)
            .accessibilityHidden(true)
    }
}

/// Icon, title and optional description with a control on the trailing side.
struct SettingsRow<Trailing: View>: View {
    let icon: String
    var isIconDimmed = false
    let title: String
    var subtitle: String? = nil
    /// Longer explanation, revealed by an info button.
    var info: String? = nil
    @ViewBuilder var trailing: Trailing

    @State private var showInfo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                RowIcon(name: icon, isDimmed: isIconDimmed)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(title).font(.system(size: 13))
                        if let info {
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) { showInfo.toggle() }
                            } label: {
                                Image(systemName: showInfo ? "info.circle.fill" : "info.circle")
                                    .font(.system(size: 11))
                                    .foregroundStyle(showInfo ? Color.rimAccent : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help(info)
                            .accessibilityLabel("More about \(title)")
                        }
                    }
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing.fixedSize()
            }

            if showInfo, let info {
                Text(info)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 30)
                    .transition(.opacity)
            }
        }
        .rimRowPadding()
    }
}

/// Row with a switch.
struct ToggleRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(icon: icon, title: title, subtitle: subtitle) {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(.rimAccent)
        }
    }
}

/// Row with a labelled slider and its current value.
struct ControlSliderRow: View {
    let icon: String
    let title: String
    var detail: String? = nil
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    let readout: String

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                RowIcon(name: icon)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title).font(.system(size: 13))
                    if let detail {
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(readout)
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            Slider(value: $value, in: range) { Text(title) }
                .labelsHidden()
                .controlSize(.small)
                .tint(.rimAccent)
                .accessibilityValue(readout)
                .padding(.leading, 30)
        }
        .rimRowPadding()
    }
}

/// Borderless button that shows a soft background only while hovered or pressed.
struct HoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverLabel(configuration: configuration)
    }

    private struct HoverLabel: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 6)
                .frame(minWidth: 26, minHeight: 26)
                .background(
                    Color.primary.opacity(configuration.isPressed ? 0.14 : isHovering ? 0.08 : 0),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .contentShape(Rectangle())
                .onHover { isHovering = $0 }
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }
    }
}

/// Layout shared by the popup's main page and Preferences: header, scrolling sections, footer.
struct RimPane<Content: View>: View {
    let title: String
    let navigationTitle: String
    let navigationIcon: String
    let onNavigate: () -> Void
    let onQuit: () -> Void
    var footnote: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                RimMark(size: 22)
                Text(title).font(.system(size: 15, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) { content }
                    .padding(.horizontal, 14)
                    .padding(.top, 2)
                    .padding(.bottom, 14)
            }

            Divider()

            HStack(spacing: 4) {
                Button(action: onNavigate) {
                    HStack(spacing: 5) {
                        Image(systemName: navigationIcon).font(.system(size: 12, weight: .medium))
                        Text(navigationTitle).font(.system(size: 13))
                        Text("⌘,").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(HoverButtonStyle())
                .focusable(false)
                .keyboardShortcut(",", modifiers: .command)

                Spacer()

                if let footnote {
                    Text(footnote).font(.system(size: 11)).foregroundStyle(.secondary)
                    Spacer()
                }

                MenuOptionsButton().frame(width: 26, height: 26)

                Button(action: onQuit) {
                    Image(systemName: "power").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .buttonStyle(HoverButtonStyle())
                .focusable(false)
                .help("Quit Rim (⌘Q)")
                .accessibilityLabel("Quit Rim")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
