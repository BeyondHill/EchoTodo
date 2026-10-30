import SwiftUI
import UIKit

enum NotebookTheme {
    static let page = adaptive(0xFFFFFF, 0x191B18)
    static let paper = adaptive(0xFFFDF6, 0x25271F)
    static let ink = adaptive(0x30312F, 0xEEEFE7)
    static let pencil = adaptive(0x42433D, 0xB9BBAA)
    static let butter = adaptive(0xF9E5A0, 0x514626)
    static let grass = adaptive(0xD6E2AF, 0x35452D)
    static let line = adaptive(0xDEDED5, 0x45473D)
    static let accent = adaptive(0x52613D, 0xB5CA94)

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1
            )
        })
    }
}

struct NotebookPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.isEnabled) private var isEnabled
    var reduceMotion = false

    func makeBody(configuration: Configuration) -> some View {
        let reduceMotion = systemReduceMotion || self.reduceMotion
        return configuration.label
            .opacity(!isEnabled ? 0.4 : (configuration.isPressed ? 0.72 : 1))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PencilBorder: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(12.0, min(rect.width, rect.height) * 0.2)
        path.move(to: CGPoint(x: radius, y: 1))
        path.addLine(to: CGPoint(x: rect.width - radius, y: 0))
        path.addQuadCurve(to: CGPoint(x: rect.width - 1, y: radius), control: CGPoint(x: rect.width, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height - radius))
        path.addQuadCurve(to: CGPoint(x: rect.width - radius, y: rect.height - 1), control: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: radius, y: rect.height))
        path.addQuadCurve(to: CGPoint(x: 1, y: rect.height - radius), control: CGPoint(x: 0, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: radius))
        path.addQuadCurve(to: CGPoint(x: radius, y: 1), control: .zero)
        path.closeSubpath()
        return path
    }
}

private struct NotebookCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(NotebookTheme.paper, in: RoundedRectangle(cornerRadius: 12))
            .overlay { PencilBorder().stroke(NotebookTheme.pencil, lineWidth: 1.2) }
            .shadow(color: NotebookTheme.line.opacity(0.65), radius: 0, x: 2, y: 3)
    }
}

private struct NotebookList: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(NotebookTheme.page)
    }
}

extension View {
    func notebookCard() -> some View { modifier(NotebookCard()) }
    func notebookList() -> some View { modifier(NotebookList()) }
}

struct NotebookHeading: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.system(.headline, design: .serif))
            .foregroundStyle(NotebookTheme.ink)
            .padding(.vertical, 4)
            .textCase(nil)
    }
}

struct NotebookRule: View {
    var body: some View {
        GeometryReader { geometry in
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: geometry.size.width, y: 0))
            }
            .stroke(NotebookTheme.line, style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }
}
