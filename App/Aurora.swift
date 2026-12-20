import SwiftUI

extension Color {
    static func rgb(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

extension Destination {
    var lighting: (glow: Color, base: Color, highlight: Color) {
        switch self {
        case .overview: (.rgb(0x9639ee), .rgb(0x200d62), .rgb(0x56bfff))
        case .projects: (.rgb(0x008a94), .rgb(0x052a4d), .rgb(0x50f6cb))
        case .reviews: (.rgb(0xc14b64), .rgb(0x431137), .rgb(0xffb565))
        case .agent: (.rgb(0x295bd3), .rgb(0x0b1959), .rgb(0x64e4ff))
        case .skills: (.rgb(0x8750af), .rgb(0x241537), .rgb(0xf19bfe))
        }
    }
}

struct Aurora: View {
    @Environment(\.colorScheme) var scheme
    @AppStorage("workspaceAppearance") var appearance = "Aurora"
    @Environment(\.accessibilityReduceMotion) var reduced
    var hero = false
    var page: Destination = .overview

    var body: some View {
        let night = scheme == .dark
        let light = page.lighting
        let vivid = appearance == "Aurora"
        ZStack {
            (night ? Color.rgb(0x090d20) : .rgb(0xf6f7ff))
            GeometryReader { geo in
                let w = geo.size.width
                ZStack {
                    LinearGradient(
                        colors: [light.base, .rgb(0x090c24)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    RadialGradient(
                        colors: [light.glow, .clear], center: .init(x: 0.46, y: 0.06), startRadius: 0,
                        endRadius: w * 0.65)
                    RadialGradient(
                        colors: [light.glow.opacity(0.7), .clear], center: .bottomLeading, startRadius: 0,
                        endRadius: w * 0.48)
                    RadialGradient(
                        colors: [light.highlight.opacity(0.46), .clear], center: .init(x: 0.38, y: 0.43),
                        startRadius: 0, endRadius: w * 0.34)
                }.opacity(night ? (hero ? (vivid ? 1 : 0.6) : (vivid ? 0.45 : 0.22)) : (hero ? 0.2 : 0.1))
            }.id(page).transition(.opacity)
            LightTrails().opacity(hero ? 0.14 : 0.035)
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
            .animation(reduced ? nil : .easeInOut(duration: 0.4), value: page)
            .animation(reduced ? nil : .easeInOut(duration: 0.32), value: hero)
    }
}

// Deterministic paths keep the background still while reading or when the window is idle.
private struct LightTrails: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: w * x, y: h * y) }
            let left = Color.rgb(0x47faff)
            let right = Color.rgb(0xff99f0)
            for i in 0..<2 {
                let tint = i == 0 ? left : right
                func curve(_ k: Double) -> Path {
                    Path { p in
                        if i == 0 {
                            p.move(to: point(-0.02, 0.12 + k * 0.48))
                            p.addCurve(
                                to: point(1.06, 0.67 - k * 0.5), control1: point(0.34, 0.93 - k * 0.2),
                                control2: point(0.63, 0.08 + k * 0.76))
                        } else {
                            p.move(to: point(-0.05, 0.88 - k * 0.43))
                            p.addCurve(
                                to: point(1.04, 0.04 + k * 0.33), control1: point(0.4, 0.07 + k * 0.58),
                                control2: point(0.68, 1.08 - k * 0.51))
                        }
                    }
                }
                let paint = GraphicsContext.Shading.linearGradient(
                    Gradient(stops: [
                        .init(color: tint.opacity(i == 0 ? 1 : 0.1), location: 0),
                        .init(color: tint.opacity(i == 0 ? 1 : 0.15), location: 0.25),
                        .init(color: tint.opacity(0.08), location: 0.57),
                        .init(color: tint.opacity(i == 1 ? 1 : 0.28), location: 1),
                    ]), startPoint: .zero, endPoint: point(1, 0))
                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: 22))
                    layer.opacity = 0.42
                    layer.stroke(curve(0.33), with: paint, lineWidth: 36)
                }
                context.drawLayer { halo in
                    halo.addFilter(.blur(radius: 5))
                    halo.opacity = 0.63
                    halo.stroke(curve(0.254), with: paint, lineWidth: 6)
                }
                for n in 0..<66 {
                    let k = Double(n) / 65
                    var stroke = context
                    stroke.opacity = (0.046 + 0.32 * pow(1 - k, 3))
                    stroke.stroke(curve(0.25 + k * k * 0.73), with: paint, lineWidth: n == 0 ? 1.9 : 0.72)
                }
            }
            for i in 1...165 {
                let x = Double(i * 619 % 997) / 997
                let y = Double(i * i * 719 % 983) / 983
                let r = i % 17 == 0 ? 2.5 : 1.15
                let alpha = max(0, 0.56 - y * 0.64)
                context.fill(
                    Path(ellipseIn: .init(x: x * w, y: y * h, width: r, height: r)), with: .color(.white.opacity(alpha))
                )
            }
        }
    }
}

private struct Crest: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .init(x: 100, y: 0))
        path.addCurve(to: .init(x: 10, y: 31), control1: .init(x: 82, y: 0), control2: .init(x: 38, y: 26))
        path.addQuadCurve(to: .init(x: 0, y: 46), control: .init(x: 0, y: 33))
        path.addCurve(to: .init(x: 92, y: 218), control1: .init(x: 2, y: 139), control2: .init(x: 14, y: 163))
        path.addQuadCurve(to: .init(x: 108, y: 218), control: .init(x: 100, y: 224))
        path.addCurve(to: .init(x: 200, y: 46), control1: .init(x: 186, y: 163), control2: .init(x: 198, y: 139))
        path.addQuadCurve(to: .init(x: 190, y: 31), control: .init(x: 200, y: 33))
        path.addCurve(to: .init(x: 100, y: 0), control1: .init(x: 162, y: 26), control2: .init(x: 118, y: 0))
        path.closeSubpath()
        return path.applying(.init(a: rect.width / 200, b: 0, c: 0, d: rect.height / 221, tx: rect.minX, ty: rect.minY))
    }
}

struct PrismShield: View {
    var size: CGFloat
    var scanning = false
    var progress: Double? = nil
    var symbol = "checkmark"
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @State private var entered = false
    @State private var hover = false
    private let cyan = Color.rgb(0x65ffff)
    private let violet = Color.rgb(0xc283ff)
    private var unit: CGFloat { size / 370 }
    var body: some View {
        ZStack {
            RadialGradient(
                colors: [cyan.opacity(0.54), Color.rgb(0x498aff).opacity(0.32), .clear], center: .center,
                startRadius: 20 * unit, endRadius: 184 * unit)
            ForEach(0..<3) { i in
                let span = CGFloat(258 + 45 * i) * unit
                Circle().stroke(.white.opacity([0.24, 0.15, 0.1][i]), lineWidth: 1 * unit).frame(
                    width: span, height: span
                )
                .overlay {
                    Circle().fill(i == 1 ? cyan : .white).frame(width: (i == 1 ? 7 : 4) * unit)
                        .shadow(color: cyan, radius: 5 * unit).offset(y: span / 2).rotationEffect(
                            .degrees([62, -117, 145][i]))
                }
                .rotationEffect(.degrees(reduced || !entered ? 0 : (hover ? 32 : 12)))
            }
            if let progress {
                Circle().trim(from: 0, to: min(1, max(0, progress))).stroke(
                    AngularGradient(colors: [cyan, .white, violet], center: .center),
                    style: StrokeStyle(lineWidth: 7 * unit, lineCap: .round)
                ).frame(width: 258 * unit, height: 258 * unit).rotationEffect(.degrees(-90))
                    .animation(reduced ? nil : .easeInOut(duration: 0.32), value: progress)
            }
            shield
                .rotationEffect(.degrees(!reduced && hover ? 3 : 0))
                .offset(y: reduced ? 0 : hover ? -6 * unit : 0)
                .scaleEffect(!reduced && !entered ? 0.87 : 1)
            if scanning && !reduced {
                ScannerArc(unit: unit)
            }
        }.frame(width: size, height: size)
            .onAppear { entered = true }
            .onHover { hover = $0 }
            .animation(reduced ? nil : .smooth(duration: 0.42), value: entered)
            .animation(reduced ? nil : .smooth(duration: 0.32), value: hover)
            .accessibilityHidden(true)
    }
    private var shield: some View {
        let rim = AngularGradient(
            colors: [.white, cyan, .blue, .white, violet, .white, .blue, cyan, .white], center: .center)
        return ZStack {
            Crest().fill(rim).offset(x: 4 * unit, y: 6 * unit).shadow(
                color: .rgb(0x121668).opacity(0.68), radius: 24 * unit, y: 16 * unit)
            Crest().fill(
                LinearGradient(
                    colors: [.white, cyan, .rgb(0x4775f5), .rgb(0xf5c4ff)], startPoint: .topLeading,
                    endPoint: .bottomTrailing)
            )
            .overlay(Crest().stroke(rim, lineWidth: 3 * unit))
            Crest().fill(
                LinearGradient(
                    colors: [.rgb(0x168de2), .rgb(0x4647ca), .rgb(0x903dfa)], startPoint: .topLeading,
                    endPoint: .bottomTrailing)
            )
            .overlay(Crest().stroke(.white.opacity(0.8), lineWidth: 1 * unit)).scaleEffect(0.948)
            ZStack {
                LinearGradient(
                    colors: [.rgb(0x84faff), .rgb(0x3297fb), .rgb(0x273bca), .rgb(0xc75eff)], startPoint: .topLeading,
                    endPoint: .bottomTrailing)
                RadialGradient(
                    colors: [.rgb(0x102287), .clear], center: .init(x: 0.68, y: 0.55), startRadius: 0,
                    endRadius: 118 * unit)
                Path { p in
                    p.move(to: .zero)
                    p.addLine(to: .init(x: 100 * unit, y: 0))
                    p.addLine(to: .init(x: 100 * unit, y: 221 * unit))
                    p.addLine(to: .init(x: 0, y: 165 * unit))
                    p.closeSubpath()
                }.fill(
                    LinearGradient(
                        colors: [.white.opacity(0.42), cyan.opacity(0.12), .clear], startPoint: .top, endPoint: .bottom)
                )
                Path { p in
                    p.move(to: .zero)
                    p.addLine(to: .init(x: 200 * unit, y: 0))
                    p.addLine(to: .init(x: 200 * unit, y: 48 * unit))
                    p.addQuadCurve(to: .init(x: 0, y: 132 * unit), control: .init(x: 102 * unit, y: 68 * unit))
                    p.closeSubpath()
                }.fill(
                    LinearGradient(
                        colors: [.white.opacity(0.06), .white.opacity(0.32)], startPoint: .top, endPoint: .bottom))
                if !reduced {
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing
                    )
                    .frame(width: 42 * unit, height: 320 * unit).rotationEffect(.degrees(24))
                    .offset(x: (hover ? 182 : -182) * unit)
                }
                Crest().stroke(rim, lineWidth: 10 * unit).blur(radius: 8 * unit)
            }.frame(width: 200 * unit, height: 221 * unit).clipShape(Crest()).overlay(
                Crest().stroke(rim, lineWidth: 2 * unit)
            ).scaleEffect(
                0.88)
            Image(systemName: symbol).contentTransition(reduced ? .identity : .symbolEffect(.replace)).font(
                .system(size: (symbol == "checkmark" ? 79 : 65) * unit, weight: .heavy, design: .rounded)
            )
            .foregroundStyle(LinearGradient(colors: [.white, .rgb(0xbdefff)], startPoint: .top, endPoint: .bottom))
            .shadow(color: .rgb(0x1b318d), radius: 1 * unit, y: 4 * unit).shadow(
                color: cyan.opacity(0.8), radius: 13 * unit
            )
            .offset(y: -6 * unit)
        }.frame(width: 200 * unit, height: 221 * unit).compositingGroup()
    }
}

private struct ScannerArc: View {
    var unit: CGFloat
    @State var turn = false
    var body: some View {
        Circle().trim(from: 0, to: 0.3)
            .stroke(
                AngularGradient(
                    colors: [.clear, .cyan, .white], center: .center, startAngle: .degrees(0), endAngle: .degrees(108)),
                style: .init(lineWidth: 5 * unit, lineCap: .round)
            )
            .frame(width: 303 * unit, height: 303 * unit).shadow(color: .cyan, radius: 5)
            .rotationEffect(.degrees(turn ? 360 : 0))
            .onAppear { withAnimation(.linear(duration: 2.8).repeatForever(autoreverses: false)) { turn = true } }
    }
}

struct FrostSurface: View {
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceTransparency) var opaque
    var radius: CGFloat = 18
    var strong = false
    var body: some View {
        let night = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill((night ? Color.rgb(0x0d142a) : .white).opacity(opaque ? 1 : strong ? 0.64 : 0.42))
            .overlay(
                shape.fill(
                    LinearGradient(
                        colors: [.white.opacity(night ? 0.052 : 0.32), .white.opacity(0.012)], startPoint: .topLeading,
                        endPoint: .bottomTrailing))
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(night ? 0.15 : 0.86), .white.opacity(0.06),
                            Color.rgb(0xb1b5ff).opacity(0.10),
                        ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            )
            .shadow(color: Color.rgb(0x050928).opacity(night ? 0.07 : 0.035), radius: 14, y: 7)
    }
}

struct LuminousAction: ButtonStyle {
    var primary = true
    func makeBody(configuration: Configuration) -> some View {
        Face(content: configuration.label, pressed: configuration.isPressed, primary: primary)
    }
    private struct Face<Content: View>: View {
        let content: Content
        let pressed: Bool
        let primary: Bool
        @State var hovered = false
        @Environment(\.accessibilityReduceMotion) var reduced
        @Environment(\.colorScheme) var scheme
        @Environment(\.isEnabled) var enabled
        var body: some View {
            let night = scheme == .dark
            let palette: [Color] =
                primary
                ? (night ? [.rgb(0xbaffff), .rgb(0x64eafe), .rgb(0x68bbff)] : [.rgb(0x2159cd), .rgb(0x5338d5)])
                : [Color.primary.opacity(0.13), Color.primary.opacity(0.05)]
            content.font(.system(size: 15, weight: .semibold)).foregroundStyle(
                primary ? (night ? Color.rgb(0x081b41) : .white) : Color.primary
            )
            .padding(.horizontal, 24).frame(height: 50)
            .background(
                Capsule().fill(LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(Capsule().strokeBorder(.white.opacity(primary ? 0.6 : 0.28)))
            .shadow(color: Color.cyan.opacity(primary && night ? 0.26 : 0), radius: 17, y: 6)
            .contentShape(Capsule()).onHover { hovered = $0 }
            .opacity(enabled ? pressed ? 0.8 : 1 : 0.45)
            .scaleEffect(reduced ? 1 : pressed ? 0.975 : hovered ? 1.035 : 1)
            .animation(reduced ? nil : .smooth(duration: 0.18), value: hovered)
            .animation(reduced ? nil : .smooth(duration: 0.15), value: pressed)
        }
    }
}

struct ModuleIntro: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(Store.self) private var store
    @State private var entered = false
    let page: Destination
    private var details: (String, String, [(String, String)]) {
        switch page {
        case .overview:
            (
                "Code review", "Local checks run on your Mac by default. Your code, findings and undo history stay here.",
                [
                    ("doc.text.fill", "If you enable Codex review, it receives the files you approve, their paths and selected skill instructions."),
                    ("wrench.fill", "For a Codex fix, it receives the full affected file, its path, finding titles and suggested fixes."),
                    ("terminal.fill", "Agents use their own permissions and can access files you kept local."),
                ]
            )
        case .projects:
            (
                "Projects", "Choose where your code lives, or drop it anywhere in this window.",
                [
                    ("folder.fill", "Files, folders and apps"),
                    ("point.3.connected.trianglepath.dotted", "GitHub repositories"), ("link", "Git URLs"),
                ]
            )
        case .reviews:
            (
                "Review history", "Start a review to follow its progress and see what changes over time.",
                [
                    ("waveform.path.ecg", "Live progress"), ("flag.fill", "Findings by priority"),
                    ("clock.arrow.circlepath", "Previous reviews"),
                ]
            )
        case .agent:
            (
                "Coding agent", "Connect a local folder to work with a coding agent in your project.",
                [("terminal.fill", "Codex"), ("chevron.left.forwardslash.chevron.right", "Claude Code")]
            )
        case .skills:
            ("Skills", "Choose what to check.", [])
        }
    }

    var body: some View {
        let (heading, subtitle, items) = details
        let connected = !store.library.projects.isEmpty
        let light = page.lighting
        GeometryReader { geo in
            let compact = geo.size.width < 790 || geo.size.height < 600
            let welcome = page == .overview
            let size = min(400, geo.size.width * (welcome ? 0.35 : 0.43), geo.size.height * 0.66)
            VStack(spacing: 0) {
                HStack(spacing: compact ? 12 : 32) {
                    ModuleArt(page: page, size: size)
                    VStack(alignment: .leading, spacing: compact ? 13 : 17) {
                        Text(heading).font(.system(size: compact ? 34 : 43, weight: .regular)).tracking(-1)
                            .minimumScaleFactor(0.82).lineLimit(1)
                        Text(subtitle).font(.system(size: compact ? 16 : 18)).foregroundStyle(.primary.opacity(0.8))
                            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, compact ? 8 : 18)
                        ForEach(items.indices, id: \.self) { i in
                            let item = items[i]
                            HStack(spacing: 15) {
                                Image(systemName: item.0).font(.system(size: 14, weight: .semibold)).foregroundStyle(
                                    .white
                                )
                                .frame(width: 30, height: 30)
                                .background(
                                    LinearGradient(
                                        colors: [light.highlight, light.glow, light.base], startPoint: .topLeading,
                                        endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 9)
                                )
                                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.25)))
                                .shadow(color: light.base.opacity(0.24), radius: 4, y: 3)
                                .accessibilityHidden(true)
                                Text(item.1).font(.system(size: compact ? 14 : 16, weight: welcome ? .regular : .semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .opacity(entered || reduced ? 1 : 0)
                            .offset(x: entered || reduced ? 0 : 12)
                            .animation(reduced ? nil : .easeOut(duration: 0.23).delay(Double(i) * 0.06), value: entered)
                        }
                        if welcome {
                            Button("Try sample project", systemImage: "key.fill") { store.modal = .sample }
                                .buttonStyle(.glass).controlSize(.large)
                        }
                    }.frame(width: welcome ? min(460, geo.size.width * 0.55) : min(364, geo.size.width * 0.43), alignment: .leading)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                Button(connected ? "Review" : "Connect") {
                    if page == .agent { store.modal = .agentConnect } else { store.setup([]) }
                }
                .buttonStyle(OrbAction(page: page))
                .help(connected ? "Choose projects and start a review" : "Connect local files or a repository")
                .accessibilityLabel(connected ? "New review" : "Connect project")
                .padding(.bottom, compact ? 22 : 32)
            }
        }.onAppear { entered = true }
    }
}

private struct OrbAction: ButtonStyle {
    let page: Destination
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        let light = page.lighting
        let pressed = configuration.isPressed
        return configuration.label.font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
            .shadow(color: .black.opacity(0.42), radius: 3, y: 1)
            .frame(width: 98, height: 98)
            .background {
                Circle().fill(
                    LinearGradient(
                        colors: [light.highlight, light.glow, light.base], startPoint: .topLeading,
                        endPoint: .bottomTrailing)
                )
                .overlay(
                    Circle().fill(
                        RadialGradient(
                            colors: [light.base.opacity(0.62), .clear, .white.opacity(0.25)], center: .center,
                            startRadius: 10, endRadius: 50))
                )
                .overlay(Circle().strokeBorder(.white.opacity(hovered ? 1 : 0.72), lineWidth: 1.6))
                .shadow(color: light.glow.opacity(0.85), radius: hovered ? 26 : 15)
                .shadow(color: light.highlight.opacity(0.45), radius: 18, y: -4)
            }.contentShape(Circle()).onHover { hovered = $0 }
            .brightness(pressed ? -0.1 : hovered ? 0.06 : 0)
            .scaleEffect(reduced ? 1 : pressed ? 0.94 : hovered ? 1.07 : 1)
            .animation(reduced ? nil : .smooth(duration: 0.2), value: hovered)
            .animation(reduced ? nil : .smooth(duration: 0.15), value: pressed)
    }
}

private struct ModuleArt: View {
    let page: Destination
    let size: CGFloat
    @State private var hovered = false
    @State private var entered = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let light = page.lighting
        let raised = hovered && !reduced
        ZStack {
            if page == .overview {
                PrismShield(size: size * 1.14)
            } else {
                let tile = RoundedRectangle(cornerRadius: size * 0.13, style: .continuous)
                let w = size * 0.72
                let h = size * 0.58
                ForEach(0..<3, id: \.self) { i in
                    let depth = CGFloat(2 - i)
                    tile.fill(
                        LinearGradient(
                            colors: [light.highlight, light.glow, light.base], startPoint: .topLeading,
                            endPoint: .bottomTrailing)
                    )
                    .overlay {
                        if i == 2 {
                            Image(systemName: page.symbol).font(.system(size: size * 0.29, weight: .medium))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [.white, .white.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                                )
                                .shadow(color: light.base, radius: 5, y: 5)
                        }
                    }
                    .overlay(
                        tile.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(0.42), location: 0),
                                    .init(color: .white.opacity(0.08), location: 0.46),
                                    .init(color: .clear, location: 0.465),
                                ], startPoint: .topLeading, endPoint: .bottom))
                    )
                    .overlay(
                        tile.strokeBorder(
                            LinearGradient(
                                colors: [.white, light.highlight, .white.opacity(0.15), light.highlight],
                                startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: size * 0.008)
                    )
                    .frame(width: w, height: h)
                    .shadow(color: light.base.opacity(0.55), radius: size * 0.05, y: size * 0.035)
                    .rotation3DEffect(.degrees(raised ? 7 : 16), axis: (x: 0.4, y: 1, z: 0))
                    .rotationEffect(.degrees(Double(depth) * (raised ? 10 : 6) - 6))
                    .offset(x: (depth - 1) * size * 0.035, y: (1 - depth) * size * (raised ? 0.12 : 0.075))
                }
            }
        }.frame(width: size, height: size)
            .contentShape(Rectangle()).onHover { hovered = $0 }
            .scaleEffect(reduced || entered ? 1 : 0.86)
            .onAppear { entered = true }
            .animation(reduced ? nil : .smooth(duration: 0.4), value: entered)
            .animation(reduced ? nil : .smooth(duration: 0.32), value: hovered)
            .accessibilityHidden(true)
    }
}

struct ReviewBanner<Content: View>: View {
    var symbol = "checkmark"
    var scanning = false
    var progress: Double? = nil
    @ViewBuilder var content: () -> Content
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.colorScheme) var scheme
    var body: some View {
        HStack(spacing: 18) {
            PrismShield(size: 146, scanning: scanning, progress: progress, symbol: symbol)
            VStack(alignment: .leading, spacing: 16) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.horizontal, 18).padding(.vertical, 13)
            .background {
                ZStack {
                    Aurora(hero: true, page: .agent)
                    LinearGradient(
                        colors: [.clear, (scheme == .dark ? Color.rgb(0x0b1130) : Color.white).opacity(0.82)],
                        startPoint: .leading, endPoint: .trailing)
                }.clipShape(RoundedRectangle(cornerRadius: 24))
            }.overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.21)))
            .animation(reduced ? nil : .smooth(duration: 0.35), value: symbol)
    }
}

struct SheetAtmosphere: View {
    var page: Destination = .skills
    @Environment(\.colorScheme) var scheme
    var body: some View {
        ZStack {
            Aurora(page: page)
            LinearGradient(
                colors: [.clear, scheme == .dark ? Color.rgb(0x10142b).opacity(0.87) : Color.white.opacity(0.75)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}
