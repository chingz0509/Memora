import SwiftUI

@main struct Icon {
    @MainActor static func export<V: View>(_ view: V, scale: CGFloat, path: String, opaque: Bool = false) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = opaque
        guard let cg = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    @MainActor static func main() throws {
        let files = FileManager.default
        let promoOnly = CommandLine.arguments.contains("--promo")
        try files.createDirectory(atPath: "build/brand", withIntermediateDirectories: true)
        try export(Mark().environment(\.colorScheme, .light), scale: 32, path: "build/brand/mark.png")
        for dark in [false, true] {
            let scheme: ColorScheme = dark ? .dark : .light
            let logo = MemoraWordmark()
                .foregroundStyle(dark ? Color.white : Color(red: 0.067, green: 0.098, blue: 0.2))
                .environment(\.colorScheme, scheme)
            let suffix = dark ? "-dark" : ""
            try export(logo, scale: 6, path: "build/brand/wordmark\(suffix).png")
            if !promoOnly {
                let master = Mark(side: 512, square: true).environment(\.colorScheme, scheme)
                try export(master, scale: 2, path: "build/brand/square\(suffix).png", opaque: true)
            }
        }
        if promoOnly { return }

        // The standalone macOS bundle uses the traditional, already masked ICNS format.
        let dir = "build/Memora.iconset"
        try files.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let icon = Mark(side: 410).environment(\.colorScheme, .light)
            .shadow(color: .black.opacity(0.16), radius: 9, y: 7)
            .frame(width: 512, height: 512)
        for size in [16, 32, 128, 256, 512] {
            for density in 1...2 {
                let suffix = density == 1 ? "" : "@2x"
                try export(icon, scale: CGFloat(size * density) / 512,
                           path: "\(dir)/icon_\(size)x\(size)\(suffix).png")
            }
        }
    }
}
