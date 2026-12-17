import SwiftUI

@main struct Icon {
    @MainActor static func export<V: View>(_ view: V, scale: CGFloat, path: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let cg = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    @MainActor static func main() throws {
        let files = FileManager.default
        try files.createDirectory(atPath: "build/brand", withIntermediateDirectories: true)
        let mark = Mark().environment(\.colorScheme, .light)
        try export(mark, scale: 24, path: "build/brand/mark.png")
        for dark in [false, true] {
            let logo = MemoraWordmark()
                .foregroundStyle(dark ? Color.white : Color(red: 0.067, green: 0.098, blue: 0.2))
                .environment(\.colorScheme, dark ? .dark : .light)
            let suffix = dark ? "-dark" : ""
            try export(logo, scale: 6, path: "build/brand/wordmark\(suffix).png")
        }
        if CommandLine.arguments.contains("--promo") { return }
        let dir = "build/Memora.iconset"
        try files.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            for density in 1...2 {
                let px = size * density
                let suffix = density == 1 ? "" : "@2x"
                let small = px <= 32
                let icon = Mark(small: small).shadow(color: .black.opacity(0.18), radius: 0.8, y: 0.6)
                    .frame(width: 40, height: 40)
                try export(icon, scale: CGFloat(px) / 40,
                           path: "\(dir)/icon_\(size)x\(size)\(suffix).png")
            }
        }
    }
}
