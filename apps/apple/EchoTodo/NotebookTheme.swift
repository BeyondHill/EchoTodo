import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum NotebookTheme {
    static let page = adaptive(0xFCFAF4, 0x171F2E)
    static let paper = adaptive(0xFFFEFA, 0x242F41)
    static let ink = adaptive(0x2B3D50, 0xF8F2E5)
    static let pencil = adaptive(0x637080, 0xBDC6D3)
    static let butter = adaptive(0xF8CC63, 0xFBC35F)
    static let marker = adaptive(0xFFDC86, 0xAD7345)
    static let softBlue = adaptive(0xE5EFF6, 0x314864)
    static let line = adaptive(0xE3E3DA, 0x3E4B60)
    static let accent = adaptive(0x285E89, 0xA5D4F6)
    static let onAccent = adaptive(0xFFFEFA, 0x171F2E)
    static let seal = adaptive(0xB04C36, 0xFFAE91)
    static let softSeal = adaptive(0xFBE9DC, 0x493635)

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        #if canImport(UIKit)
        return Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1
            )
        })
        #elseif canImport(AppKit)
        return Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1
            )
        })
        #endif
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

// Fixed control points keep every pen stroke steady while the view refreshes.
private struct MarkerStroke: Shape {
    func path(in rect: CGRect) -> Path {
        var stroke = Path()
        stroke.move(to: CGPoint(x: 1, y: 3))
        stroke.addCurve(to: CGPoint(x: 99, y: 1), control1: CGPoint(x: 26, y: 1), control2: CGPoint(x: 77, y: 2))
        stroke.addLines([CGPoint(x: 98, y: 5), CGPoint(x: 100, y: 7), CGPoint(x: 96, y: 9)])
        stroke.addQuadCurve(to: CGPoint(x: 0, y: 10), control: CGPoint(x: 32, y: 8))
        stroke.addLine(to: CGPoint(x: 2, y: 7))
        stroke.closeSubpath()
        return stroke.applying(CGAffineTransform(scaleX: rect.width / 100, y: rect.height / 10))
    }
}

struct InkLoop: Shape {
    func path(in rect: CGRect) -> Path {
        var loop = Path()
        loop.move(to: CGPoint(x: 25, y: 3))
        loop.addCurve(to: CGPoint(x: 2, y: 18), control1: CGPoint(x: 14, y: -1), control2: CGPoint(x: 3, y: 7))
        loop.addCurve(to: CGPoint(x: 18, y: 34), control1: CGPoint(x: 0, y: 29), control2: CGPoint(x: 9, y: 35))
        loop.addCurve(to: CGPoint(x: 34, y: 16), control1: CGPoint(x: 27, y: 34), control2: CGPoint(x: 35, y: 26))
        loop.addCurve(to: CGPoint(x: 14, y: 5), control1: CGPoint(x: 33, y: 5), control2: CGPoint(x: 24, y: 2))
        return loop.applying(CGAffineTransform(scaleX: rect.width / 36, y: rect.height / 36))
    }
}

struct PaperOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var edge = Path()
        edge.move(to: CGPoint(x: 12, y: 2))
        edge.addQuadCurve(to: CGPoint(x: w - 12, y: 1), control: CGPoint(x: w * 0.55, y: 0))
        edge.addQuadCurve(to: CGPoint(x: w - 1, y: 11), control: CGPoint(x: w - 2, y: 1))
        edge.addLine(to: CGPoint(x: w - 2, y: h - 10))
        edge.addQuadCurve(to: CGPoint(x: w - 13, y: h - 2), control: CGPoint(x: w - 3, y: h))
        edge.addQuadCurve(to: CGPoint(x: 11, y: h - 1), control: CGPoint(x: w * 0.42, y: h))
        edge.addQuadCurve(to: CGPoint(x: 1, y: h - 12), control: CGPoint(x: 1, y: h - 2))
        edge.addLine(to: CGPoint(x: 2, y: 12))
        edge.addQuadCurve(to: CGPoint(x: 12, y: 2), control: CGPoint(x: 1, y: 2))
        edge.closeSubpath()
        return edge
    }
}

private struct NotebookCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(NotebookTheme.paper, in: PaperOutline())
            .overlay { PaperOutline().stroke(NotebookTheme.line, lineWidth: 1.2).allowsHitTesting(false) }
    }
}

private struct NotebookList: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .listStyle(.plain)
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .background(NotebookTheme.page)
        #else
        content
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(NotebookTheme.page)
        #endif
    }
}

extension View {
    func notebookCard() -> some View { modifier(NotebookCard()) }
    func notebookList() -> some View { modifier(NotebookList()) }

    func saveFailureAlert(_ error: Binding<String?>) -> some View {
        alert("修改尚未保存", isPresented: Binding(
            get: { error.wrappedValue != nil },
            set: { if !$0 { error.wrappedValue = nil } }
        )) {
            Button("知道了", role: .cancel) { error.wrappedValue = nil }
        } message: {
            Text(error.wrappedValue ?? "")
        }
    }
}

struct NotebookHeading: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.system(.headline, design: .serif).weight(.semibold))
            .foregroundStyle(NotebookTheme.ink)
            .background(alignment: .bottomLeading) {
                MarkerStroke().fill(NotebookTheme.marker.opacity(0.76))
                    .frame(width: 35, height: 7)
                    .offset(x: -1, y: -1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            .textCase(nil)
    }
}
