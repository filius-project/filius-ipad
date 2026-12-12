import SwiftUI

/// Redesign tokens, taken from the Figma file "Round 2 · A + layer lens" (frame R1).
enum FiliusTheme {
    static let brandRed = Color(hex: 0xD90F1B)
    static let ink = Color(hex: 0x17203F)
    static let secondaryText = Color(hex: 0x6B7280)
    static let disabledText = Color(hex: 0xA0A4B0)
    static let canvasBackground = Color(hex: 0xF3F4F7)
    static let shadow = Color(hex: 0x0F1733)
    /// Simulate mode accent (Figma R2).
    static let simulateGreen = Color(hex: 0x16A34A)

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
        case .network: Color(hex: 0xE8710A)
        case .transport: Color(hex: 0x2563EB)
        case .application: Color(hex: 0x16A34A)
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
                .overlay(shape.stroke(Color.white.opacity(0.7), lineWidth: 1))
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
