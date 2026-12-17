import SwiftUI

struct Mark: View {
    var small = false
    private var side: CGFloat { small ? 30 : 32 }

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 100, y: size.height / 100)
            let tile = Path(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                            cornerRadius: 22, style: .continuous)
            context.fill(tile, with: .linearGradient(Gradient(colors: [
                Color(red: 0.23, green: 0.82, blue: 1),
                Color(red: 0.05, green: 0.45, blue: 0.99),
                Color(red: 0.26, green: 0.16, blue: 0.84)
            ]), startPoint: CGPoint(x: 26, y: 0), endPoint: CGPoint(x: 74, y: 100)))
            context.clip(to: tile)
            context.fill(tile, with: .radialGradient(Gradient(colors: [Color(red: 0, green: 0.68, blue: 0.94).opacity(0.4), .clear]),
                center: CGPoint(x: 0, y: 88), startRadius: 0, endRadius: 65))
            context.stroke(tile, with: .linearGradient(Gradient(colors: [
                .white.opacity(0.5), .white.opacity(0.04), .white.opacity(0.16)
            ]), startPoint: .zero, endPoint: CGPoint(x: 30, y: 100)), lineWidth: 1.5)
            context.addFilter(.shadow(color: Color(red: 0, green: 0.11, blue: 0.52).opacity(0.36),
                                      radius: 3, y: 2))
            context.drawLayer { layer in
                drawFold(in: &layer)
            }
        }
        .frame(width: side, height: side)
        .accessibilityLabel("Memora")
    }

    private func drawFold(in context: inout GraphicsContext) {
        let crease = small
            ? Color(red: 0.58, green: 0.80, blue: 1)
            : Color(red: 0.22, green: 0.54, blue: 0.93)
        let blue = small
            ? Color(red: 0.85, green: 0.94, blue: 1)
            : Color(red: 0.62, green: 0.84, blue: 1)
        var page = Path()
        page.move(to: CGPoint(x: 17, y: 31))
        page.addLine(to: CGPoint(x: 17, y: 74))
        page.addCurve(to: CGPoint(x: 23, y: 77), control1: CGPoint(x: 17, y: 78),
                      control2: CGPoint(x: 20, y: 79))
        page.addLine(to: CGPoint(x: 30, y: 72))
        page.addQuadCurve(to: CGPoint(x: 33, y: 66), control: CGPoint(x: 33, y: 70))
        page.addLine(to: CGPoint(x: 33, y: 31))
        page.closeSubpath()
        let paper = GraphicsContext.Shading.linearGradient(Gradient(stops: [
            .init(color: crease, location: 0), .init(color: blue, location: 0.29),
            .init(color: .white, location: 1)
        ]), startPoint: CGPoint(x: 27, y: 45), endPoint: CGPoint(x: 10, y: 67))
        context.fill(page, with: paper)
        var reflected = context
        reflected.translateBy(x: 100, y: 0)
        reflected.scaleBy(x: -1, y: 1)
        reflected.fill(page, with: paper)

        // Extend the first turn under the second so the two faces meet at every scale.
        var left = Path()
        left.move(to: CGPoint(x: 17, y: 31))
        left.addCurve(to: CGPoint(x: 33, y: 25), control1: CGPoint(x: 17, y: 22),
                      control2: CGPoint(x: 27, y: 19))
        left.addLine(to: CGPoint(x: 55, y: 48.3))
        left.addLine(to: CGPoint(x: 43, y: 62))
        left.addLine(to: CGPoint(x: 20, y: 38))
        left.addQuadCurve(to: CGPoint(x: 17, y: 31), control: CGPoint(x: 17, y: 35))
        context.fill(left, with: .linearGradient(Gradient(stops: [
            .init(color: .white, location: 0), .init(color: blue, location: 0.74),
            .init(color: crease, location: 1)
        ]), startPoint: CGPoint(x: 30, y: 34), endPoint: CGPoint(x: 47, y: 51)))

        var right = Path()
        right.move(to: CGPoint(x: 43, y: 50.4))
        right.addLine(to: CGPoint(x: 67, y: 25))
        right.addCurve(to: CGPoint(x: 83, y: 31), control1: CGPoint(x: 73, y: 19),
                       control2: CGPoint(x: 83, y: 22))
        right.addQuadCurve(to: CGPoint(x: 80, y: 38), control: CGPoint(x: 83, y: 35))
        right.addLine(to: CGPoint(x: 57, y: 62))
        right.addCurve(to: CGPoint(x: 43, y: 62), control1: CGPoint(x: 53, y: 66),
                       control2: CGPoint(x: 47, y: 66))
        right.addCurve(to: CGPoint(x: 43, y: 50.4), control1: CGPoint(x: 39.5, y: 58.4),
                       control2: CGPoint(x: 40, y: 53.5))
        context.fill(right, with: .color(.white))
    }
}

struct MemoraWordmark: View {
    var compact = false

    var body: some View {
        HStack(spacing: 9) {
            Mark().accessibilityHidden(!compact)
            if !compact {
                Text("Memora").font(.system(size: 20, weight: .bold))
            }
        }.fixedSize()
    }
}

// The system menu bar uses a monochrome template to indicate recording state.
enum Brand {
    private static func drawStatus(in ctx: CGContext, side: CGFloat, filled: Bool) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.scaleBy(x: side / 1024, y: side / 1024)
        func roundRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat) -> CGPath {
            CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                   cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        let face = roundRect(242, 242, 540, 401, 75)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.translateBy(x: 512, y: 475)
        ctx.scaleBy(x: 1.52, y: 1.52)
        ctx.translateBy(x: -512, y: -512)
        ctx.setLineWidth(49)
        for i in 0...1 {
            let inset = CGFloat(i * 55)
            ctx.move(to: CGPoint(x: 315 + inset, y: 741 + inset * 1.65))
            ctx.addLine(to: CGPoint(x: 709 - inset, y: 741 + inset * 1.65))
            ctx.strokePath()
        }
        ctx.addPath(face)
        ctx.drawPath(using: filled ? .fillStroke : .stroke)
        if filled { ctx.setBlendMode(.clear) }
        ctx.setLineWidth(52)
        ctx.move(to: CGPoint(x: 380, y: 342))
        ctx.addLine(to: CGPoint(x: 380, y: 541))
        ctx.addLine(to: CGPoint(x: 512, y: 409))
        ctx.addLine(to: CGPoint(x: 644, y: 541))
        ctx.addLine(to: CGPoint(x: 644, y: 342))
        ctx.strokePath()
    }

    static func statusImage(side: CGFloat, filled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            drawStatus(in: ctx, side: side, filled: filled)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Memora"
        return image
    }
}
