import SwiftUI

extension Level {
    var tint: Color {
        switch self {
        case .critical: .red
        case .high: .orange
        case .moderate: .yellow
        case .low: .teal
        case .taste: .pink
        }
    }
}

struct SymbolBadge: View {
    var symbol: String
    var size: CGFloat = 38
    var tint: Color = .cyan
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
        Image(systemName: symbol).font(.system(size: size * 0.47, weight: .medium))
            .foregroundStyle(scheme == .dark ? tint.mix(with: .white, by: 0.25) : tint.mix(with: .black, by: 0.32))
            .frame(width: size, height: size)
            .background(shape.fill(tint.opacity(0.115)))
            .overlay(shape.strokeBorder(tint.opacity(0.15), lineWidth: 0.6))

    }
}
struct EmptyPanel: View {
    let title: String, text: String, icon: String, button: String
    let action: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            PrismShield(size: 205, symbol: icon)
            Text(title).font(.system(size: 28, weight: .bold, design: .rounded))
            Text(text).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 355)
            Button(button, action: action).buttonStyle(LuminousAction())
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
struct Headline: View {
    var title: String
    var subtitle: String
    init(_ title: String, _ subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 26, weight: .semibold)).tracking(-0.55).lineLimit(2)
                .truncationMode(.middle).help(title)
            Text(subtitle).font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
extension View {
    func panel(_ padding: CGFloat = 18) -> some View {
        self.padding(padding).background(FrostSurface())
    }
    func primaryCTA() -> some View { self.buttonStyle(.glassProminent).controlSize(.large) }
}
struct HoverRow: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Display(content: configuration.label, pressed: configuration.isPressed)
    }
    private struct Display<Content: View>: View {
        var content: Content
        var pressed: Bool
        @State var hovered = false
        @Environment(\.accessibilityReduceMotion) var reduce
        var body: some View {
            content.contentShape(Rectangle()).background(
                .primary.opacity(pressed ? 0.12 : hovered ? 0.065 : 0), in: RoundedRectangle(cornerRadius: 11)
            ).onHover { hovered = $0 }.animation(reduce ? nil : .easeOut(duration: 0.15), value: hovered).animation(
                reduce ? nil : .easeOut(duration: 0.15), value: pressed)
        }
    }
}

// The document stays in a native SwiftUI scroll view. Only its indicator is
// replaced, so wheels, keyboards and trackpads still use system scrolling.
struct WorkspaceScroll<Content: View>: View {
    private let axes: Axis.Set
    private let content: Content
    @State private var position = ScrollPosition()
    @State private var metrics = ScrollMetrics()
    @State private var moving = false

    init(_ axes: Axis.Set = .vertical, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.content = content()
    }

    var body: some View {
        ScrollView(axes) { content }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.never)
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollMetrics.self) { geometry in
                ScrollMetrics(
                    size: geometry.contentSize, viewport: geometry.containerSize,
                    offset: geometry.contentOffset)
            } action: { _, next in
                metrics = next
            }
            .onScrollPhaseChange { _, phase in moving = phase != .idle }
            .overlay(alignment: .trailing) {
                if axes.contains(.vertical) && metrics.size.height > metrics.viewport.height + 1 {
                    ScrollThumb(
                        length: metrics.viewport.height, total: metrics.size.height, offset: metrics.offset.y,
                        moving: moving, horizontal: false
                    ) { position.scrollTo(y: $0) }
                }
            }
            .overlay(alignment: .bottom) {
                if axes.contains(.horizontal) && metrics.size.width > metrics.viewport.width + 1 {
                    ScrollThumb(
                        length: metrics.viewport.width, total: metrics.size.width, offset: metrics.offset.x,
                        moving: moving, horizontal: true
                    ) { position.scrollTo(x: $0) }
                }
            }
    }
}

private struct ScrollMetrics: Equatable {
    var size: CGSize = .zero
    var viewport: CGSize = .zero
    var offset: CGPoint = .zero
}

private struct ScrollThumb: View {
    let length: CGFloat
    let total: CGFloat
    let offset: CGFloat
    let moving: Bool
    let horizontal: Bool
    let scroll: (CGFloat) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hovered = false
    @State private var origin: CGFloat?
    @GestureState private var dragging = false

    var body: some View {
        let track = max(1, length - 26)
        let thumb = min(track, max(28, track * length / total))
        let travel = max(1, track - thumb)
        let range = max(1, total - length)
        let fraction = min(1, max(0, offset / range))
        let start = 13 + fraction * travel
        let emphasized = hovered || dragging
        let width: CGFloat = emphasized ? 5 : 3
        let alpha = emphasized || contrast == .increased ? 0.68 : moving ? 0.42 : 0.16
        Capsule().fill(.primary.opacity(alpha))
            .frame(width: horizontal ? thumb : width, height: horizontal ? width : thumb)
            .frame(width: horizontal ? thumb : 14, height: horizontal ? 14 : thumb)
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global).updating($dragging) { _, state, _ in
                    state = true
                }
                .onChanged { value in
                    let initial = origin ?? fraction
                    origin = initial
                    let delta = horizontal ? value.translation.width : value.translation.height
                    scroll(min(1, max(0, initial + delta / travel)) * range)
                }.onEnded { _ in origin = nil }
            )
            .onChange(of: dragging) { if !dragging { origin = nil } }
            .accessibilityLabel(horizontal ? "Horizontal scroll position" : "Vertical scroll position")
            .accessibilityValue(Double(fraction).formatted(.percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                let increment = direction == .increment ? length * 0.8 : -length * 0.8
                scroll(min(range, max(0, offset + increment)))
            }
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: emphasized)
            .animation(reduced ? nil : .easeOut(duration: 0.25), value: moving)
            .offset(x: horizontal ? start : 0, y: horizontal ? 0 : start)
            .frame(width: horizontal ? length : 14, height: horizontal ? 14 : length, alignment: .topLeading)
    }
}

struct SearchBox: View {
    let prompt: String
    @Binding var text: String
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    init(_ prompt: String, text: Binding<String>) {
        self.prompt = prompt
        _text = text
    }
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(
                focused ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            TextField(prompt, text: $text).textFieldStyle(.plain).focused($focused)
            if !text.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") {
                    text = ""
                    focused = true
                }
                .buttonStyle(.plain).labelStyle(.iconOnly).foregroundStyle(.secondary).help("Clear search")
            }
        }.font(.system(size: 14)).padding(.horizontal, 14).frame(height: 37)
            .background(.primary.opacity(0.065), in: Capsule())
            .overlay(Capsule().strokeBorder(focused ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.10))))
            .contentShape(Capsule()).onTapGesture { focused = true }
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: focused)
    }
}

extension View {
    func workspaceInput() -> some View {
        textFieldStyle(.plain).padding(.horizontal, 12).padding(.vertical, 9)
            .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.12)))
    }
    func rowDivider(last: Bool, inset: CGFloat = 69) -> some View {
        overlay(alignment: .bottom) {
            if !last {
                Rectangle().fill(.primary.opacity(0.075)).frame(height: 0.5).padding(.leading, inset).padding(
                    .trailing, 22)
            }
        }
    }

    func collectionSurface() -> some View {
        clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .background(FrostSurface(radius: 20, strong: true))
    }
}
