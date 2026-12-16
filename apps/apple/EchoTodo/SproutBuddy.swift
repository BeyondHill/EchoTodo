import SwiftUI

// Use the same 48 × 48 pen strokes as apps/web/src/assets/sprout.svg.
struct SproutBuddy: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 48
            context.translateBy(x: (size.width - 48 * scale) / 2, y: (size.height - 48 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            let ink = Color(red: 50 / 255, green: 64 / 255, blue: 100 / 255)
            let paper = Color(red: 1, green: 249 / 255, blue: 230 / 255)
            let blue = Color(red: 170 / 255, green: 191 / 255, blue: 241 / 255)
            let yellow = Color(red: 249 / 255, green: 215 / 255, blue: 120 / 255)
            let pen = StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round)

            var tile = Path()
            tile.move(to: CGPoint(x: 2.9, y: 24))
            tile.addQuadCurve(to: CGPoint(x: 10.2, y: 5.2), control: CGPoint(x: 2, y: 8))
            tile.addCurve(to: CGPoint(x: 39, y: 6), control1: CGPoint(x: 15.2, y: 2.4), control2: CGPoint(x: 33, y: 1.5))
            tile.addQuadCurve(to: CGPoint(x: 45, y: 25), control: CGPoint(x: 46, y: 10))
            tile.addCurve(to: CGPoint(x: 29, y: 45), control1: CGPoint(x: 45, y: 39), control2: CGPoint(x: 41, y: 44))
            tile.addCurve(to: CGPoint(x: 6, y: 40), control1: CGPoint(x: 21, y: 46), control2: CGPoint(x: 9, y: 45.2))
            tile.addQuadCurve(to: CGPoint(x: 2.9, y: 24), control: CGPoint(x: 2, y: 34))
            tile.closeSubpath()
            context.fill(tile, with: .color(paper))
            context.stroke(tile, with: .color(ink), style: pen)

            var right = Path()
            right.move(to: CGPoint(x: 23, y: 26))
            right.addCurve(to: CGPoint(x: 39, y: 10), control1: CGPoint(x: 21, y: 15), control2: CGPoint(x: 29, y: 9))
            right.addCurve(to: CGPoint(x: 23, y: 26), control1: CGPoint(x: 39, y: 19), control2: CGPoint(x: 33, y: 27))
            right.closeSubpath()
            context.fill(right, with: .color(blue))
            context.stroke(right, with: .color(ink), style: pen)

            var left = Path()
            left.move(to: CGPoint(x: 21, y: 29))
            left.addCurve(to: CGPoint(x: 9, y: 17), control1: CGPoint(x: 13, y: 30), control2: CGPoint(x: 9, y: 24))
            left.addCurve(to: CGPoint(x: 21, y: 29), control1: CGPoint(x: 17, y: 16.7), control2: CGPoint(x: 23, y: 20))
            left.closeSubpath()
            context.fill(left, with: .color(yellow))
            context.stroke(left, with: .color(ink), style: pen)

            var stem = Path()
            stem.move(to: CGPoint(x: 22, y: 37))
            stem.addQuadCurve(to: CGPoint(x: 33, y: 16), control: CGPoint(x: 21, y: 23))
            stem.move(to: CGPoint(x: 22, y: 32))
            stem.addQuadCurve(to: CGPoint(x: 14, y: 22), control: CGPoint(x: 19, y: 26))
            stem.move(to: CGPoint(x: 27, y: 11))
            stem.addLine(to: CGPoint(x: 26, y: 8))
            stem.move(to: CGPoint(x: 19, y: 14))
            stem.addLine(to: CGPoint(x: 17, y: 11))
            context.stroke(stem, with: .color(ink), style: pen)
        }
        .accessibilityHidden(true)
    }
}
