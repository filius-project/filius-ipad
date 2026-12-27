import SwiftUI
import UIKit

/// Redesign tokens, taken from the Figma file "Round 2 · A + layer lens" (frame R1).
enum FiliusTheme {
    static let brandRed = Color(hex: 0xD90F1B)
    // Light and dark pairs. Classic pins light, so it always gets the first value.
    static let ink = Color(light: 0x17203F, dark: 0xE6E9F2)
    /// Dark text for surfaces that stay white in both modes (selected chips, file icons).
    static let inkOnLight = Color(hex: 0x17203F)
    static let secondaryText = Color(light: 0x596170, dark: 0xAEB4C0)
    static let disabledText = Color(light: 0xA0A4B0, dark: 0x5B6170)
    static let canvasBackground = Color(light: 0xF3F4F7, dark: 0x0F1320)
    /// Solid panels and node tiles.
    static let panel = Color(light: 0xFFFFFF, dark: 0x1C2233)
    /// Canvas dot grid and cables.
    static let gridDot = Color(light: 0xC9CDD6, dark: 0x2A3144)
    static let cable = Color(light: 0x404040, dark: 0x8A93A8)
    static let shadow = Color(hex: 0x0F1733)
    /// Simulate mode accent (Figma R2).
    /// Text links such as "See all"; passes 4.5:1 on white and on the dark panel.
    static let link = Color(light: 0x1D4ED8, dark: 0x60A5FA)
    static let simulateGreen = Color(hex: 0x15803D)

    enum Radius {
        static let badge: CGFloat = 6
        static let tile: CGFloat = 10
        static let button: CGFloat = 14
        static let node: CGFloat = 18
        static let bar: CGFloat = 22
        static let pill: CGFloat = 28
    }
}

/// OSI layers as the layer lens shows them.
enum FiliusLayer: Int, CaseIterable, Identifiable {
    case physical = 1, dataLink = 2, network = 3, transport = 4, application = 7

    var id: Int { rawValue }

    /// The highest layer a device works on, which colours its tile.
    static func highest(for kind: TopologyNodeKind) -> FiliusLayer {
        switch kind {
        case .pc, .notebook: .application
        case .router, .gateway: .network
        case .networkSwitch: .dataLink
        case .remoteLink, .unsupported: .physical
        }
    }
    var badge: String { "L\(rawValue)" }

    var color: Color {
        switch self {
        case .physical: Color(hex: 0x64748B)
        case .dataLink: Color(hex: 0x7C3AED)
        case .network: Color(hex: 0xC2410C)
        case .transport: Color(hex: 0x2563EB)
        case .application: Color(hex: 0x15803D)
        }
    }
}

/// SF Symbols for the redesigned chrome. Every use pairs the symbol with a text label.
enum FiliusSymbol: String {
    case sidebar = "sidebar.left"
    case design = "pencil"
    case simulate = "play"
    case document = "book"
    case undo = "arrow.uturn.backward"
    case redo = "arrow.uturn.forward"
    case share = "square.and.arrow.up"
    case more = "ellipsis"
    case select = "cursorarrow"
    case cable = "point.topleft.down.to.point.bottomright.curvepath"
    case pan = "hand.raised"
    case note = "note.text"
    case lensOff = "xmark"
    case pause = "pause.fill"
    case resume = "play.fill"
    case dataExchange = "list.bullet.rectangle"
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }

    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

private struct FiliusGlass<S: Shape>: ViewModifier {
    let shape: S

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(FiliusTheme.panel.opacity(0.7), lineWidth: 1))
                .shadow(color: FiliusTheme.shadow.opacity(0.1), radius: 15, y: 10)
        }
    }
}

extension View {
    /// Floating glass chrome: Liquid Glass on iPadOS 26, material on iPadOS 17 to 18.
    func filiusGlass(cornerRadius: CGFloat = FiliusTheme.Radius.bar) -> some View {
        modifier(FiliusGlass(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)))
    }
}

/// Icon above a text label; the label is required so no icon ships without one.
struct LabeledIconButtonStyle: ButtonStyle {
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.verticalIconAndTitle)
            .foregroundStyle(isSelected ? Color.white : FiliusTheme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isSelected ? FiliusTheme.brandRed : Color.clear)
            )
            // The whole padded button takes taps, including the gap between icon and title.
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct VerticalIconAndTitleLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 3) {
            configuration.icon.font(.system(size: 18, weight: .medium))
            configuration.title.font(.system(size: 11, weight: .semibold))
        }
        .lineLimit(1)
        .fixedSize()
    }
}

extension LabelStyle where Self == VerticalIconAndTitleLabelStyle {
    static var verticalIconAndTitle: VerticalIconAndTitleLabelStyle { .init() }
}

/// Applies the app's light/dark choice to the whole window, so sheets, menus and full-screen
/// device views follow it too (a SwiftUI colour scheme preference stops at each presentation).
struct FiliusWindowAppearance: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> WindowStyleView {
        let view = WindowStyleView()
        view.style = style
        return view
    }

    func updateUIView(_ uiView: WindowStyleView, context: Context) {
        uiView.style = style
    }

    final class WindowStyleView: UIView {
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { apply() }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            guard let window, window.overrideUserInterfaceStyle != style else { return }
            window.overrideUserInterfaceStyle = style
        }
    }
}

extension FiliusAppearance {
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}
