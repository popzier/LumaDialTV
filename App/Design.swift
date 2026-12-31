import SwiftUI

func u(_ points: CGFloat) -> CGFloat {
    #if os(tvOS)
    return points * 1.65
    #else
    return points
    #endif
}

extension Color {
    init(rgb: Int) {
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
    static let sea = Color(rgb: 0x75F0D0)
    static let night = Color(rgb: 0x0C1120)
    static let muted = Color(rgb: 0xBFCBE1)
    static let warning = Color(rgb: 0xFFAB88)
}

struct Backdrop: View {
    var body: some View {
        LinearGradient(colors: [Color(rgb: 0x102535), .night, Color(rgb: 0x101225)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                GeometryReader { bounds in
                    let radius = bounds.size.width * 0.74
                    RadialGradient(colors: [Color(rgb: 0x137E8B).opacity(0.38), .clear],
                                   center: .topLeading, startRadius: 0, endRadius: radius)
                    RadialGradient(colors: [Color(rgb: 0x5851A6).opacity(0.36), .clear],
                                   center: .topTrailing, startRadius: 0, endRadius: radius)
                }
            }
            .ignoresSafeArea()
    }
}

struct GlassGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        if #available(tvOS 26, macOS 26, iOS 26, *) {
            GlassEffectContainer(spacing: u(8)) { content() }
        } else { content() }
    }
}

enum SectionTab: String, Identifiable, CaseIterable {
    case all = "直播", cctv = "央视", starred = "收藏", sources = "订阅源"
    var id: Self { self }
}

struct GlassTabs: View {
    @Binding var tab: SectionTab
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedTab: SectionTab?

    // The tab bar draws a single moving capsule. The standard tvOS button
    // style would also draw its own, larger focus background.
    private struct TabStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
        }
    }

    private var items: some View {
        HStack(spacing: u(3)) {
            ForEach(SectionTab.allCases) { page in
                let selected = tab == page
                let focus = page == focusedTab
                Button {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.32)) { tab = page }
                } label: {
                    HStack(spacing: u(6)) {
                        if page == .all {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .accessibilityHidden(true)
                        }
                        Text(page.rawValue).lineLimit(1).fixedSize()
                    }
                    .font(.ui(size: u(18), weight: .semibold))
                    .foregroundStyle(focus ? Color.night : .white.opacity(selected ? 1 : 0.86))
                    .frame(minWidth: u(page == .all ? 100 : 86), minHeight: u(42))
                    .contentShape(Capsule())
                    .background {
                        if (focusedTab ?? tab) == page {
                            Capsule().fill(.white.opacity(focus ? 1 : 0.23))
                                .matchedGeometryEffect(id: "activeTab", in: selection)
                                .shadow(color: .black.opacity(focus ? 0.18 : 0), radius: u(4), y: u(2))
                        }
                    }
                }
                .buttonStyle(TabStyle())
                .focusEffectDisabled()
                .focused($focusedTab, equals: page)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(u(5)).fixedSize()
        #if os(tvOS)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: focusedTab)
        .onChange(of: focusedTab) { previous, page in
            guard let page, tab != page else { return }
            // Returning from the grid should land on the current tab.
            if previous == nil { focusedTab = tab }
            else { tab = page }
        }
        #endif
    }

    var body: some View {
        if #available(tvOS 26, macOS 26, iOS 26, *) {
            items.glassEffect(.regular, in: Capsule())
        } else {
            items.background(.thinMaterial, in: Capsule())
        }
    }
}

struct Mark: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 40, y: size.height / 40)
            for i in 0...1 {
                let x = CGFloat(i) * 10 + 2
                var path = Path()
                path.move(to: CGPoint(x: x, y: 6))
                path.addQuadCurve(to: CGPoint(x: x + 5, y: 3), control: CGPoint(x: x, y: 1))
                path.addLine(to: CGPoint(x: x + 25, y: 17))
                path.addQuadCurve(to: CGPoint(x: x + 25, y: 23), control: CGPoint(x: x + 29, y: 20))
                path.addLine(to: CGPoint(x: x + 5, y: 37))
                path.addQuadCurve(to: CGPoint(x: x, y: 34), control: CGPoint(x: x, y: 39))
                path.closeSubpath()
                context.fill(path, with: .linearGradient(
                    Gradient(colors: i == 0 ? [.sea, Color(rgb: 0x1299C6)] : [.white, .sea]),
                    startPoint: .zero, endPoint: CGPoint(x: 30, y: 36)))
            }
        }
    }
}

struct Artwork: View {
    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { i in
                RoundedRectangle(cornerRadius: u(20))
                    .fill(LinearGradient(colors: [i == 0 ? .sea.opacity(0.34) : .indigo, Color(rgb: 0x293B65)],
                                         startPoint: .topTrailing, endPoint: .bottomLeading))
                    .overlay(RoundedRectangle(cornerRadius: u(20)).stroke(.white.opacity(0.22)))
                    .rotationEffect(.degrees(i == 0 ? 10 : 4))
                    .offset(x: u(i == 0 ? 24 : 12), y: u(i == 0 ? -35 : -18))
            }
            Canvas { ctx, size in
                ctx.scaleBy(x: size.width / 440, y: size.height / 275)
                func paint(_ path: Path, _ colors: [Int], _ top: CGFloat, _ bottom: CGFloat) {
                    ctx.fill(path, with: .linearGradient(Gradient(colors: colors.map(Color.init(rgb:))),
                        startPoint: CGPoint(x: 210, y: top), endPoint: CGPoint(x: 210, y: bottom)))
                }
                paint(Path(CGRect(x: 0, y: 0, width: 440, height: 275)), [0x34307E,0x8F72C8,0xFF9695,0xFFCB8A], 0, 188)
                for i in 1...46 {
                    let point = CGRect(x: (i * 103) % 436, y: (i * i * 31) % 94, width: 2, height: 2)
                    ctx.fill(Path(ellipseIn: point), with: .color(.white.opacity(Double(i % 6) / 8)))
                }
                paint(Path(ellipseIn: CGRect(x: 258, y: 72, width: 108, height: 108)), [0xFFF8CD,0xFFAA6F], 70, 157)
                func ridge(_ points: [CGPoint], _ colors: [Int]) {
                    var path = Path()
                    path.addLines(points)
                    path.addLine(to: CGPoint(x: 440, y: 275))
                    path.addLine(to: CGPoint(x: 0, y: 275))
                    path.closeSubpath()
                    paint(path, colors, 90, 275)
                }
                ridge([.init(x:0,y:105),.init(x:62,y:88),.init(x:161,y:158),.init(x:216,y:124),
                       .init(x:328,y:183),.init(x:440,y:118)], [0x7957AB,0xF3848D])
                ridge([.init(x:0,y:176),.init(x:70,y:147),.init(x:202,y:192),.init(x:307,y:165),
                       .init(x:344,y:173),.init(x:440,y:98)], [0x564991,0x323477])
                paint(Path(CGRect(x: 0, y: 186, width: 440, height: 89)),[0xDC93C4,0x644CA9,0x33347E],186,275)
                for i in 0..<16 {
                    let width = CGFloat(11 + i * 23 % 46)
                    let x = CGFloat(301 + (i * 39 % 24)) - width/2
                    let rect = CGRect(x: x, y: 188 + CGFloat(i)*3.5, width: width, height: 1.5)
                    ctx.fill(Path(rect), with: .color(.orange.opacity(0.45 - Double(i)/40)))
                }
                ridge([.init(x:0,y:91),.init(x:81,y:156),.init(x:121,y:161),.init(x:197,y:208),
                       .init(x:252,y:223),.init(x:0,y:227),.init(x:0,y:275),.init(x:440,y:275)], [0x273772,0x17204F])
                ridge([.init(x:0,y:207),.init(x:118,y:246),.init(x:275,y:270),.init(x:351,y:239),
                       .init(x:440,y:197)], [0x19255C,0x0C183E])
            }
            .clipShape(RoundedRectangle(cornerRadius: u(20)))
            .overlay(RoundedRectangle(cornerRadius: u(20)).stroke(.white.opacity(0.3)))
            .shadow(color: .black.opacity(0.36), radius: u(22), y: u(16))
            .overlay {
                Image(systemName: "play.fill").font(.ui(size: u(23))).padding(.leading, u(3))
                    .frame(width: u(68), height: u(68)).background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.4)))
            }
            .rotationEffect(.degrees(-3))
        }.aspectRatio(1.6, contentMode: .fit).accessibilityHidden(true)
    }
}

struct TileStyle: ButtonStyle {
    var selected = false
    var primary = false
    var radius: CGFloat = 19
    func makeBody(configuration: Configuration) -> some View {
        Face(content: configuration.label, pressed: configuration.isPressed, style: self)
    }

    private struct Face: View {
        let content: ButtonStyleConfiguration.Label
        let pressed: Bool
        let style: TileStyle
        @Environment(\.isFocused) private var focused
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: u(style.radius), style: .continuous)
            content
                .foregroundStyle(style.primary ? Color.night : (style.selected ? Color.sea : Color.white))
                .background {
                    shape.fill(style.primary ? Color.sea : style.selected ? Color.sea.opacity(0.14) :
                               Color.white.opacity(0.068))
                    shape.fill(Color.white.opacity(focused || hovered ? 0.12 : 0))
                    shape.strokeBorder(focused ? Color.white : style.selected ? Color.sea.opacity(0.5) :
                                         .white.opacity(style.primary ? 0 : 0.065), lineWidth: focused ? u(2.5) : 1)
                }
                .glassFocus(active: focused, shape: shape)
                .contentShape(shape)
                .scaleEffect(reduceMotion ? 1 : pressed ? 0.97 : (focused ? 1.025 : 1))
                .shadow(color: .black.opacity(focused ? 0.24 : 0), radius: u(10))
                .opacity(enabled ? 1 : 0.42)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: focused)
                #if os(macOS)
                .onHover { hovered = $0 }
                #endif
        }
    }
}

struct MoreMenu<Content: View>: View {
    var label = "更多"
    @ViewBuilder var content: () -> Content

    private var menu: some View {
        Menu(content: content) {
            Image(systemName: "ellipsis").font(.system(size: u(17), weight: .semibold))
                .frame(width: u(20), height: u(20))
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .accessibilityLabel(label)
        .help(label)
    }

    var body: some View {
        if #available(tvOS 26, macOS 26, iOS 26, *) {
            menu.buttonStyle(.glass).buttonBorderShape(.circle)
                #if os(tvOS)
                .controlSize(.small)
                #else
                .controlSize(.large)
                #endif
        } else {
            menu.buttonStyle(.bordered).buttonBorderShape(.circle)
        }
    }
}

struct Action: View {
    let title: String
    let icon: String
    var primary = false
    var selected = false
    let perform: () -> Void
    init(_ title: String, _ icon: String, primary: Bool = false, selected: Bool = false, perform: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.primary = primary; self.selected = selected; self.perform = perform
    }
    private var label: some View {
        HStack(spacing: u(8)) {
            Image(systemName: icon)
            if !title.isEmpty { Text(title).lineLimit(1) }
        }.font(.ui(size: u(16), weight: .semibold))
    }

    var body: some View {
        if #available(tvOS 26, macOS 26, iOS 26, *) {
            Group {
                if primary {
                    Button(action: perform) { label.foregroundStyle(Color.night) }
                        .buttonStyle(.glassProminent).tint(Color.sea)
                } else if selected {
                    Button(action: perform) { label }
                        .buttonStyle(.glass(.regular.tint(Color.sea.opacity(0.28))))
                } else {
                    Button(action: perform) { label }
                        .buttonStyle(.glass)
                }
            }
            .buttonBorderShape(title.isEmpty ? .circle : .capsule)
            #if os(tvOS)
            .controlSize(.small)
            #else
            .controlSize(.large)
            #endif
        } else {
            Button(action: perform) {
                label.padding(.horizontal, u(title.isEmpty ? 13 : 18)).frame(height: u(46))
            }.buttonStyle(TileStyle(selected: selected, primary: primary, radius: 24))
        }
    }
}

extension View {
    @ViewBuilder func glassFocus<S: Shape>(active: Bool, shape: S) -> some View {
        #if os(tvOS)
        if #available(tvOS 26, *) {
            self.glassEffect(active ? .regular.interactive() : .identity, in: shape)
        } else { self }
        #else
        self
        #endif
    }
}

extension Font {
    static func ui(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        #if os(tvOS)
        let size = max(23, size)
        #endif
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["PREVIEW_FONT"] != nil {
            return .custom("STHeitiSC-Medium", fixedSize: size).weight(weight)
        }
        #endif
        return .system(size: size, weight: weight, design: design)
    }
}
