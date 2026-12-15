// Render the campaign from the app's own sample views. Build with -D PREVIEW.
import SwiftUI

struct Invitation: View {
    let page: Int
    let model: Controller
    let navy = Color(red: 0.065, green: 0.12, blue: 0.25)
    let blue = Color(red: 0.06, green: 0.33, blue: 0.97)
    let lilac = Color(red: 0.89, green: 0.86, blue: 1)
    let ice = Color(red: 0.76, green: 0.89, blue: 1)

    func headline(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(a)
            Text(b).foregroundStyle(blue)
        }.font(.system(size: 46, weight: .heavy)).tracking(-1.4).lineLimit(1)
            .minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
    }
    func row(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 24, weight: .semibold)).foregroundStyle(blue).frame(width: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 20, weight: .bold))
                Text(detail).font(.system(size: 15, weight: .medium)).opacity(0.76).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
    @ViewBuilder var feature: some View {
        switch page {
        case 1:
            headline("刚才复制的那句，", "去哪了？")
            Text("我给 Mac 做了一个有记忆的剪贴板。").font(.system(size: 21, weight: .medium)).padding(.top, 10)
            Spacer()
            ZStack {
                Tile(item: model.visible[0], active: false, pin: {})
                    .rotationEffect(.degrees(-10)).offset(x: -103, y: -12)
                Tile(item: model.visible[1], active: true, pin: {})
                    .rotationEffect(.degrees(7)).offset(x: 98, y: 15)
            }.frame(width: 464, height: 298)
                .shadow(color: navy.opacity(0.18), radius: 20, y: 16)
            Spacer()
            HStack {
                Text("招募 20 位 Mac 用户").font(.system(size: 21, weight: .bold))
                Spacer()
                Text("体验 7 天").font(.system(size: 18, weight: .semibold))
            }.padding(.horizontal, 22).frame(height: 62).foregroundStyle(.white).background(navy, in: Capsule())
        case 2:
            headline("复制了好几次，", "还能翻回第一条。")
            Spacer()
            Shelf(model: model).frame(width: 740, height: 324)
                .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 19))
                .shadow(color: navy.opacity(0.15), radius: 18, y: 12)
                .scaleEffect(0.627).frame(width: 464, height: 204)
            Spacer()
            VStack(spacing: 17) {
                row("command", "按 ⇧⌘V 打开历史", "先开启记录，再去复制文字、图片或链接。")
                row("magnifyingglass", "搜「东京」找回清单", "记得几个字就够了。常用内容可以点星收藏。")
                row("return", "回车复制，⌘V 粘贴", "也可以在设置里开启直接粘贴，需授权。")
            }
        default:
            headline("愿意试用一周吗？", "想听听真实感受。")
            Spacer()
            VStack(alignment: .leading, spacing: 21) {
                row("laptopcomputer", "20 位 Mac 用户", "M 系列芯片，macOS 14 或更高版本。")
                Divider()
                row("lock", "默认退出即清空", "可主动开启本机加密保存，普通记录默认保留 7 天。复制敏感信息前请暂停。")
                Divider()
                row("bubble.left.and.bubble.right", "第 7 天，聊聊用没用上", "用上了、忘了打开、装不上，都想听。无需提供剪贴板内容或截图。")
            }.padding(24).background(.white.opacity(0.86), in: RoundedRectangle(cornerRadius: 24))
            Spacer()
            Text("你最常想找回哪类内容？").font(.system(size: 26, weight: .bold))
            Text("评论区聊聊场景就好，别贴原文或联系方式。").font(.system(size: 16, weight: .medium)).padding(.top, 6)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                MemoraWordmark()
                Spacer()
                Text("内测招募     0" + String(page) + " / 03").font(.system(size: 14, weight: .semibold, design: .rounded)).opacity(0.7)
            }.padding(.bottom, 36)
            feature
        }.foregroundStyle(navy).padding(38).frame(width: 540, height: 720)
        .background {
            LinearGradient(colors: [Color.white, page == 2 ? lilac : ice, page == 2 ? ice : lilac], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [.white.opacity(0.92),.white.opacity(0)], center: .bottomLeading, startRadius: 20, endRadius: 440)
        }.environment(\.colorScheme, .light).environment(\.locale, Locale(identifier: "zh_CN"))
    }
}

@main struct Recruit {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let model = Controller()
        model.demo = false
        model.recording = true
        model.shortcut = true
        precondition(model.timer == nil)
        for i in 1...3 {
            let host = NSHostingView(rootView: Invitation(page: i, model: model))
            host.frame = NSRect(x: 0, y: 0, width: 540, height: 720)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Launch/v0.4/小红书/0\(i).png"))
        }
    }
}
