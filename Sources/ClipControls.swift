import SwiftUI

struct ClipMenu: View {
    @ObservedObject var model: Controller
    let clip: Clip

    var body: some View {
        if model.selecting {
            Button(model.markedIDs.contains(clip.id) ? "取消选中" : "选中") { model.mark(clip) }
            Button("删除选中的记录…", role: .destructive, action: model.requestDeletion)
                .disabled(model.markedIDs.isEmpty)
        } else {
            Button("预览") {
                if let i = model.visible.firstIndex(where: { $0.id == clip.id }) {
                    model.select(i)
                    model.togglePreview()
                }
            }
            Button("复制到剪贴板") { model.choose(clip, copyOnly: true) }.disabled(model.demo)
            if !model.demo {
                if clip.editableText != nil {
                    Button(clip.kind == .picture ? "编辑图片文字后复制…" : "编辑后复制…") { model.startEditing(clip) }
                }
                if clip.kind == .files {
                    Divider()
                    if clip.files.count == 1 {
                        Button("打开文件") { model.accessFiles(clip, reveal: false) }
                    }
                    Button("在访达中显示") { model.accessFiles(clip, reveal: true) }
                    Button("复制文件路径") { model.copyPaths(clip) }
                }
                if clip.kind == .picture {
                    Divider()
                    if clip.recognizedText != nil {
                        Button("复制图片文字") { model.copyRecognizedText(clip) }
                    }
                    Button("复制为 PNG") { model.copyPNG(clip) }
                    Button("另存为 PNG…") { model.savePNG(clip) }
                }
            }
            Divider()
            Button(clip.star ? "取消收藏" : "收藏") { model.favorite(clip) }
            Button(clip.work ? "移出工作" : "加入工作") { model.toggleWork(clip) }
            Divider()
            Button("多选…") { model.beginSelection(); model.mark(clip) }
            Button("删除", role: .destructive) { model.delete(clip) }
        }
    }
}

struct SelectionBar: View {
    @ObservedObject var model: Controller
    var body: some View {
        HStack(spacing: 14) {
            Text("已选 \(model.markedIDs.count) / \(model.visible.count)").font(.headline).monospacedDigit()
            Button(model.markedIDs.count == model.visible.count ? "取消全选" : "全选") {
                if model.markedIDs.count == model.visible.count { model.markedIDs = [] }
                else { model.markAll() }
            }.buttonStyle(.link)
            Spacer(minLength: 0)
            Button(role: .destructive, action: model.requestDeletion) {
                Label("删除…", systemImage: "trash")
            }.disabled(model.markedIDs.isEmpty).help("删除选中的记录  ⌘⌫")
            Button("完成") { model.endSelection(); model.focus += 1 }.help("退出多选  Esc")
        }
        .padding(.horizontal, 20).frame(height: 62)
    }
}

struct ClipEditor: View {
    @ObservedObject var model: Controller
    @FocusState private var editing: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Text("编辑后复制").font(.headline)
                Spacer()
                Button("取消") { model.draft = nil; model.focus += 1 }.help("取消编辑  Esc")
                Button("复制  ⌘↩", action: model.copyDraft)
                    .disabled(model.draft?.isEmpty != false)
                    .buttonStyle(.borderedProminent)
            }
            TextEditor(text: Binding(get: { model.draft ?? "" }, set: {
                if model.draft != nil { model.draft = $0 }
            }))
            .font(.system(size: 16)).focused($editing).scrollContentBackground(.hidden)
            .padding(10).background(.background, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityLabel("编辑副本")
            HStack {
                Text("只复制修改后的文字，保留原记录。")
                Spacer()
                Text("\(model.draft?.count ?? 0) 字").monospacedDigit()
            }.font(.callout).foregroundStyle(.secondary)
        }
        .padding(18)
        .onAppear { editing = true }
    }
}
