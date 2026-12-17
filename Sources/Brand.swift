import SwiftUI

// The two strokes share a 100 × 100 design grid across all appearances.
private enum Monogram {
    static let left = Path { path in
        path.move(to: CGPoint(x: 15, y: 69.4))
        path.addCurve(to: CGPoint(x: 30.2, y: 24),
                      control1: CGPoint(x: 18, y: 49), control2: CGPoint(x: 16.5, y: 24))
        path.addCurve(to: CGPoint(x: 50, y: 48),
                      control1: CGPoint(x: 39.2, y: 24), control2: CGPoint(x: 43.6, y: 36.4))
        path.addLine(to: CGPoint(x: 53, y: 54))
        path.addLine(to: CGPoint(x: 45, y: 60.5))
        path.addCurve(to: CGPoint(x: 30.6, y: 35.4),
                      control1: CGPoint(x: 39.5, y: 50.2), control2: CGPoint(x: 34, y: 35.4))
        path.addCurve(to: CGPoint(x: 25.6, y: 70.8),
                      control1: CGPoint(x: 27.4, y: 35.4), control2: CGPoint(x: 27.7, y: 57))
        path.addCurve(to: CGPoint(x: 15, y: 69.4),
                      control1: CGPoint(x: 24.5, y: 78), control2: CGPoint(x: 13.9, y: 76.7))
        path.closeSubpath()
    }

    static let right = Path { path in
        path.move(to: CGPoint(x: 45, y: 60.5))
        path.addCurve(to: CGPoint(x: 50, y: 48),
                      control1: CGPoint(x: 43.2, y: 57.1), control2: CGPoint(x: 46.5, y: 54.4))
        path.addCurve(to: CGPoint(x: 69.8, y: 24),
                      control1: CGPoint(x: 56.4, y: 36.4), control2: CGPoint(x: 60.8, y: 24))
        path.addCurve(to: CGPoint(x: 85, y: 69.4),
                      control1: CGPoint(x: 83.5, y: 24), control2: CGPoint(x: 82, y: 49))
        path.addCurve(to: CGPoint(x: 74.4, y: 70.8),
                      control1: CGPoint(x: 86.1, y: 76.7), control2: CGPoint(x: 75.5, y: 78))
        path.addCurve(to: CGPoint(x: 69.4, y: 35.4),
                      control1: CGPoint(x: 72.3, y: 57), control2: CGPoint(x: 72.6, y: 35.4))
        path.addCurve(to: CGPoint(x: 55, y: 60.5),
                      control1: CGPoint(x: 66, y: 35.4), control2: CGPoint(x: 60.5, y: 50.2))
        path.addCurve(to: CGPoint(x: 45, y: 60.5),
                      control1: CGPoint(x: 52.8, y: 64.7), control2: CGPoint(x: 47.2, y: 64.7))
        path.closeSubpath()
    }
}

struct Mark: View {
    @Environment(\.colorScheme) private var scheme
    var side: CGFloat = 32
    var square = false

    private func gradient(_ colors: [Int], from start: CGPoint, to end: CGPoint) -> GraphicsContext.Shading {
        let stops = colors.map { rgb in
            Color(.sRGB, red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
                  blue: Double(rgb & 255) / 255)
        }
        return .linearGradient(Gradient(colors: stops), startPoint: start, endPoint: end)
    }

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 100, y: size.height / 100)
            let dark = scheme == .dark
            let tile = Path(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                            cornerRadius: square ? 0 : 22, style: .continuous)
            let background = dark ? [0x233C62, 0x112440, 0x141931] : [0x61D2FF, 0x288FFE, 0x616BFA]
            context.fill(tile, with: gradient(background, from: CGPoint(x: 21, y: 1), to: CGPoint(x: 79, y: 99)))

            // Unmasked masters leave the edge treatment and shadow to the system.
            if !square {
                context.clip(to: tile)
                context.stroke(tile, with: .linearGradient(Gradient(colors: [
                    .white.opacity(0.52), .white.opacity(0.08), .white.opacity(0.19)
                ]), startPoint: .zero, endPoint: CGPoint(x: 20, y: 100)), lineWidth: 1.4)
                context.addFilter(.shadow(color: Color(red: 6/255, green: 60/255, blue: 153/255).opacity(0.19),
                                          radius: 1.5, y: 1.3))
            }
            context.drawLayer { layer in
                let fold = dark ? [0x69CAFF, 0x549FFF, 0x4C68D3] : [0xFFFFFF, 0xE9F5FF, 0x91CAFF]
                layer.fill(Monogram.left, with: gradient(fold, from: CGPoint(x: 37, y: 37), to: CGPoint(x: 53, y: 44)))
                layer.fill(Monogram.right, with: dark
                    ? gradient([0x63DBFF, 0x64B0FF, 0x8990FF], from: CGPoint(x: 25, y: 19), to: CGPoint(x: 76, y: 85))
                    : .color(.white))
            }
        }
        .frame(width: side, height: side)
        .accessibilityLabel("Memora")
    }
}

struct MemoraWordmark: View {
    var compact = false
    var markSize: CGFloat = 32

    var body: some View {
        HStack(spacing: 9) {
            Mark(side: markSize).accessibilityHidden(!compact)
            if !compact {
                Text("Memora").font(.system(size: 20, weight: .semibold))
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
        // Fit the same M in the status card and invert its y-axis for AppKit.
        ctx.translateBy(x: 512, y: 442)
        ctx.scaleBy(x: 4.5, y: -4.5)
        ctx.translateBy(x: -50, y: -50)
        ctx.addPath(Monogram.left.cgPath)
        ctx.addPath(Monogram.right.cgPath)
        ctx.fillPath()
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
