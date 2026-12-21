import SwiftUI

struct SearchPicture: View {
    let image: NSImage
    let boxes: [CGRect]
    var thumbnail = false

    var body: some View {
        if thumbnail, let first = boxes.first {
            GeometryReader { proxy in
                let size = proxy.size
                let scale = max(size.width / image.size.width, size.height / image.size.height)
                let width = image.size.width * scale
                let height = image.size.height * scale
                // Keep the usual center crop unless it would cut off the first match.
                picture.frame(width: width, height: height)
                    .offset(x: offset(width, size.width, first.midX, first.width),
                            y: offset(height, size.height, 1 - first.midY, first.height))
            }
        } else {
            picture
        }
    }

    private func offset(_ length: CGFloat, _ viewport: CGFloat, _ center: CGFloat, _ span: CGFloat) -> CGFloat {
        let crop = (length - viewport) / 2
        let position = center * length - crop
        let margin = span * length / 2 + 2
        if position >= margin && position <= viewport - margin { return -crop }
        return min(0, max(viewport - length, viewport / 2 - center * length))
    }

    private var picture: some View {
        Image(nsImage: image).resizable().aspectRatio(contentMode: thumbnail ? .fill : .fit)
            .overlay {
                if !boxes.isEmpty {
                    GeometryReader { proxy in
                        let size = proxy.size
                        let marks = Path { path in
                            for box in boxes {
                                // Vision measures from the bottom left of the uncropped image.
                                let rect = CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height,
                                                  width: box.width * size.width, height: box.height * size.height)
                                path.addRoundedRect(in: rect.insetBy(dx: -0.5, dy: -0.5),
                                                    cornerSize: CGSize(width: 1.5, height: 1.5))
                            }
                        }
                        marks.fill(Color(red: 1, green: 0.85, blue: 0.37)).blendMode(.multiply)
                        marks.stroke(Color.orange.opacity(0.8), lineWidth: 1)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }
}
