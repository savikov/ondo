import SwiftUI
import TZCore

enum Studio {
    static let signal = Color(red: 0.20, green: 0.67, blue: 1)
    static let settle = Animation.timingCurve(0.18, 0.82, 0.19, 1, duration: 0.32)
    static let release = Animation.timingCurve(0.2, 0.78, 0.22, 1, duration: 0.18)
    static let reveal = AnyTransition.modifier(active: Unfold(amount: 1), identity: Unfold(amount: 0))
}

private struct Unfold: AnimatableModifier {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    func body(content: Content) -> some View {
        content.scaleEffect(1 - amount * 0.035, anchor: .top)
            .offset(y: amount * 9)
            .blur(radius: amount * 4)
            .opacity(1 - amount)
    }
}

struct ToolKey: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    var active = false
    var round = false
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .frame(width: 32, height: 32)
            .foregroundStyle(active ? Color(nsColor: .windowBackgroundColor) : .primary)
            .background {
                RoundedRectangle(cornerRadius: round ? 16 : 6, style: .continuous)
                    .fill(Color.primary.opacity(active ? 1 : (hovering ? 0.12 : 0.055)))
            }
            .opacity(enabled ? 1 : 0.32)
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.89 : 1)
            .animation(reduceMotion ? nil : Studio.release, value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

struct PanelGroup: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            configuration.label.font(.headline)
            configuration.content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
    }
}

extension ZoneKind {
    var symbol: String {
        switch self {
        case .button: return "square"
        case .grid: return "square.grid.3x3"
        case .input: return "character.cursor.ibeam"
        case .label: return "textformat"
        case .slider: return "slider.vertical.3"
        case .swipe: return "hand.draw"
        case .status: return "gauge"
        }
    }
}

extension SliderSource {
    var pigment: Color {
        switch self {
        case .volume: return Color(red: 0.11, green: 0.44, blue: 1)
        case .brightness: return Color(red: 0.13, green: 0.77, blue: 0.81)
        case .script: return Color(red: 0.51, green: 0.32, blue: 1)
        }
    }
}
