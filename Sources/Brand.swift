import SwiftUI

struct Mark: View {
    var body: some View {
        ZStack {
            ForEach(0..<3) { i in
                RoundedRectangle(cornerRadius: 5).fill(
                    LinearGradient(colors: [Color(red: 0.37, green: 0.76, blue: 1), .blue, .indigo],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.4)))
                .opacity(i == 2 ? 1 : 0.35)
                .offset(x: CGFloat(i - 2) * 3, y: CGFloat(i - 2) * 1.5)
            }
            Text("M").font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(.white)
        }.frame(width: 27, height: 27).padding(.leading, 6)
    }
}

struct MemoraWordmark: View {
    var compact = false

    var body: some View {
        HStack(spacing: 12) {
            Mark()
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
