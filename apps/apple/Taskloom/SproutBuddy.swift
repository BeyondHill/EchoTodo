import SwiftUI

// Drawn from the same original sprout companion used by Web's SketchArt.vue.
// Code-native artwork keeps the character crisp without adding image dependencies.
struct SproutBuddy: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 180, size.height / 160)
            context.translateBy(x: (size.width - 180 * scale) / 2, y: (size.height - 160 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            Self.draw(in: context)
        }
        .accessibilityHidden(true)
    }

    private static func draw(in context: GraphicsContext) {
        let ink = NotebookTheme.pencil
        let bodyColor = NotebookTheme.paper
        let leafColor = NotebookTheme.grass
        func paint(_ path: Path, fill: Color) {
            context.fill(path, with: .color(fill))
            context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
        }
        context.fill(Path(ellipseIn: CGRect(x: 43, y: 141, width: 96, height: 10)), with: .color(NotebookTheme.line))
        paint(Path { p in
            p.move(to: CGPoint(x: 71, y: 129))
            p.addLines([CGPoint(x: 69, y: 143), CGPoint(x: 84, y: 144), CGPoint(x: 86, y: 130)])
            p.closeSubpath()
        }, fill: bodyColor)
        paint(Path { p in
            p.move(to: CGPoint(x: 106, y: 129))
            p.addLines([CGPoint(x: 108, y: 143), CGPoint(x: 124, y: 142), CGPoint(x: 119, y: 129)])
            p.closeSubpath()
        }, fill: bodyColor)
        paint(Path { p in
            p.move(to: CGPoint(x: 58, y: 69))
            p.addCurve(to: CGPoint(x: 90, y: 29), control1: CGPoint(x: 52, y: 43), control2: CGPoint(x: 67, y: 28))
            p.addCurve(to: CGPoint(x: 129, y: 73), control1: CGPoint(x: 117, y: 27), control2: CGPoint(x: 132, y: 42))
            p.addLine(to: CGPoint(x: 134, y: 107))
            p.addCurve(to: CGPoint(x: 95, y: 136), control1: CGPoint(x: 136, y: 130), control2: CGPoint(x: 117, y: 138))
            p.addCurve(to: CGPoint(x: 53, y: 103), control1: CGPoint(x: 67, y: 138), control2: CGPoint(x: 47, y: 126))
            p.closeSubpath()
        }, fill: bodyColor)
        paint(Path { p in
            p.move(to: CGPoint(x: 89, y: 29))
            p.addQuadCurve(to: CGPoint(x: 93, y: 7), control: CGPoint(x: 86, y: 14))
            p.move(to: CGPoint(x: 90, y: 21))
            p.addCurve(to: CGPoint(x: 71, y: 6), control1: CGPoint(x: 75, y: 21), control2: CGPoint(x: 70, y: 13))
            p.addCurve(to: CGPoint(x: 90, y: 21), control1: CGPoint(x: 84, y: 5), control2: CGPoint(x: 91, y: 11))
            p.closeSubpath()
        }, fill: leafColor)
        paint(Path { p in
            p.move(to: CGPoint(x: 92, y: 19))
            p.addCurve(to: CGPoint(x: 120, y: 10), control1: CGPoint(x: 104, y: 3), control2: CGPoint(x: 117, y: 5))
            p.addCurve(to: CGPoint(x: 92, y: 19), control1: CGPoint(x: 114, y: 22), control2: CGPoint(x: 103, y: 26))
            p.closeSubpath()
        }, fill: leafColor)
        paint(Path { p in
            p.move(to: CGPoint(x: 59, y: 78))
            p.addCurve(to: CGPoint(x: 37, y: 56), control1: CGPoint(x: 41, y: 68), control2: CGPoint(x: 43, y: 57))
            p.addCurve(to: CGPoint(x: 38, y: 81), control1: CGPoint(x: 28, y: 57), control2: CGPoint(x: 31, y: 73))
            p.addQuadCurve(to: CGPoint(x: 57, y: 95), control: CGPoint(x: 48, y: 94))
        }, fill: bodyColor)
        paint(Path { p in
            p.move(to: CGPoint(x: 131, y: 81))
            p.addLine(to: CGPoint(x: 145, y: 67))
            p.move(to: CGPoint(x: 129, y: 92))
            p.addCurve(to: CGPoint(x: 150, y: 81), control1: CGPoint(x: 143, y: 96), control2: CGPoint(x: 151, y: 90))
            p.addQuadCurve(to: CGPoint(x: 138, y: 75), control: CGPoint(x: 149, y: 72))
        }, fill: bodyColor)
        paint(Path { p in
            p.move(to: CGPoint(x: 146, y: 56))
            p.addLines([CGPoint(x: 154, y: 39), CGPoint(x: 160, y: 42), CGPoint(x: 152, y: 60), CGPoint(x: 147, y: 63)])
            p.closeSubpath()
        }, fill: NotebookTheme.butter)
        paint(Path { p in
            p.move(to: CGPoint(x: 69, y: 105))
            p.addQuadCurve(to: CGPoint(x: 118, y: 104), control: CGPoint(x: 94, y: 112))
            p.addLines([CGPoint(x: 115, y: 117), CGPoint(x: 96, y: 115), CGPoint(x: 73, y: 118)])
            p.closeSubpath()
        }, fill: NotebookTheme.butter)
        let face = Path { p in
            p.move(to: CGPoint(x: 78, y: 64)); p.addLine(to: CGPoint(x: 78, y: 67))
            p.move(to: CGPoint(x: 107, y: 64)); p.addLine(to: CGPoint(x: 107, y: 67))
            p.move(to: CGPoint(x: 87, y: 76))
            p.addQuadCurve(to: CGPoint(x: 99, y: 75), control: CGPoint(x: 93, y: 83))
        }
        context.stroke(face, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        let cheeks = Path { p in
            p.move(to: CGPoint(x: 66, y: 76)); p.addLine(to: CGPoint(x: 71, y: 77))
            p.move(to: CGPoint(x: 113, y: 75)); p.addLine(to: CGPoint(x: 118, y: 74))
        }
        context.stroke(cheeks, with: .color(Color(red: 0.85, green: 0.63, blue: 0.56)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
    }
}
