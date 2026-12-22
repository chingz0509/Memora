import SwiftUI

// These prompts can also disappear when history changes, a draft expires
// or the app locks. A sheet avoids ending an NSAlert from inside SwiftUI's
// layout pass, which can re-enter AppKit's display cycle during dismissal.
struct PanelConfirmation: View {
    let title: String
    let message: String
    var cancelTitle = "取消"
    let confirmTitle: String
    var destructive = true
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            Text(message).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(cancelTitle, role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button(confirmTitle, role: destructive ? .destructive : nil, action: confirm)
            }.padding(.top, 6)
        }
        .padding(20).frame(width: 380)
    }
}

private struct SelectionPinButton: View {
    @ObservedObject var model: Controller
    var body: some View {
        Button(model.allSelectedPinned ? "取消置顶" : "置顶", action: model.pinSelection)
            .disabled(model.markedIDs.isEmpty).help("置顶或取消置顶所选记录  ⌘P")
    }
}

private struct SelectionFavoriteButton: View {
    @ObservedObject var model: Controller
    var body: some View {
        Button(model.allSelectedStarred ? "取消收藏" : "收藏", action: model.toggleSelectedFavorites)
            .disabled(model.markedIDs.isEmpty).help("全部已收藏时取消收藏，否则收藏未加星的记录  ⌘D")
    }
}

struct ClipMenu: View {
    @ObservedObject var model: Controller
    let clip: Clip

    var body: some View {
        if model.selecting {
            Button(model.markedIDs.contains(clip.id) ? "取消选中" : "选中") { model.mark(clip) }
            if !model.demo {
                Button("加入顺序队列", action: model.enqueueSelection).disabled(model.markedIDs.isEmpty)
                SelectionPinButton(model: model)
                SelectionFavoriteButton(model: model)
                MembershipMenu(model: model, ids: model.markedIDs)
                MergeMenu(model: model)
            }
            Button("删除选中的记录…", role: .destructive, action: model.requestDeletion)
                .disabled(model.markedIDs.isEmpty)
        } else {
            Button("预览") {
                if let i = model.visible.firstIndex(where: { $0.id == clip.id }) {
                    model.select(i)
                    model.togglePreview()
                }
            }
            Button("内容详情…") { model.detailTarget = clip }
            Button("复制到剪贴板") { model.choose(clip, copyOnly: true) }.disabled(model.demo)
            if !model.demo {
                if !model.masksPreview(clip) {
                    let fields = ExtractedField.items(in: clip)
                    if !fields.isEmpty {
                        Menu("提取并复制") {
                            ForEach(fields, id: \.self) { field in
                                Button(field.label) { model.copyField(field, from: clip) }
                            }
                        }
                    }
                }
                Button("加入顺序队列") { model.appendToSequence([clip.id]) }
                    .disabled(model.sequenceIDs.contains(clip.id))
                Button(clip.pinnedAt == nil ? "置顶  ⌘P" : "取消置顶  ⌘P") { model.togglePin(clip) }
                Button(clip.expiresAt == nil ? "设置到期时间…" : "修改到期时间…") { model.expiryTarget = clip }
                Button(clip.memo == nil ? "添加备注…" : "编辑备注…") { model.memoTarget = clip }
                if model.tab == .favorites {
                    Button("收藏前移") { model.moveFavorite(clip, offset: -1) }
                    Button("收藏后移") { model.moveFavorite(clip, offset: 1) }
                }
                if clip.canPasteRichText {
                    Button(model.prefs.directPaste ? "按原格式粘贴  ⌥↩" : "按原格式复制  ⌥↩") {
                        model.choose(clip, plainOnly: false)
                    }
                    Button(model.prefs.directPaste ? "粘贴纯文本  ⇧↩" : "复制纯文本  ⇧↩") {
                        model.choose(clip, plainOnly: true)
                    }
                }
                if clip.editableText != nil {
                    Button(clip.kind == .picture ? "编辑图片文字后复制…" : "编辑后复制…") { model.startEditing(clip) }
                }
                if clip.kind == .link { LinkCommands(model: model, clip: clip) }
                if clip.kind == .files {
                    Divider()
                    if clip.files.count == 1 {
                        Button("打开文件") { model.accessFiles(clip, reveal: false) }
                    }
                    Button("在访达中显示") { model.accessFiles(clip, reveal: true) }
                    ForEach(clip.files.indices, id: \.self) { i in
                        if !FileManager.default.fileExists(atPath: clip.files[i].path) {
                            Button("重新定位「\(clip.files[i].lastPathComponent)」…") { model.findReplacement(clip, at: i) }
                        }
                    }
                    Button("复制文件路径") { model.copyPaths(clip) }
                }
                if clip.kind == .picture {
                    Divider()
                    if !model.masksPreview(clip), let hit = clip.recognition.matches(for: model.matchQuery, limit: 1, locate: false).first {
                        Button("复制首个命中行") { model.copyMatchedLine(clip, hit: hit) }
                    }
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
            if !model.demo { MembershipMenu(model: model, ids: [clip.id]) }
            Divider()
            Button("多选…") { model.beginSelection(); model.mark(clip) }
            Button(clip.protected && !model.demo ? "删除…" : "删除", role: .destructive) { model.delete(clip) }
        }
    }
}

struct SelectionBar: View {
    @ObservedObject var model: Controller
    var body: some View {
        HStack(spacing: 10) {
            Text("已选 \(model.markedIDs.count) / \(model.visible.count)").font(.headline).monospacedDigit()
            Button(model.markedIDs.count == model.visible.count ? "取消全选" : "全选") {
                if model.markedIDs.count == model.visible.count { model.markedIDs = []; model.selectionOrder = [] }
                else { model.markAll() }
            }.buttonStyle(.link)
            Spacer(minLength: 0)
            if !model.demo {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Button("加入顺序队列", action: model.enqueueSelection).disabled(model.markedIDs.isEmpty)
                            .help("按卡片编号追加到顺序粘贴队列")
                        SelectionPinButton(model: model)
                        SelectionFavoriteButton(model: model)
                        MembershipMenu(model: model, ids: model.markedIDs)
                        MergeMenu(model: model)
                    }.fixedSize()
                    Menu("操作") {
                        SelectionPinButton(model: model)
                        Button("加入顺序队列", action: model.enqueueSelection).disabled(model.markedIDs.isEmpty)
                        SelectionFavoriteButton(model: model)
                        MembershipMenu(model: model, ids: model.markedIDs)
                        MergeMenu(model: model)
                    }.fixedSize()
                }
            }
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
    private typealias Confirm = State<Bool>
    @Confirm private var confirmReplace = false

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Text(model.draftContext?.heading ?? "编辑文字").font(.headline)
                Spacer()
                Button("取消") { model.cancelDraft() }.help("取消编辑  Esc")
                Menu("保存选项") {
                    Button("保存为新记录", action: model.saveDraft)
                        .disabled(model.draft?.isEmpty != false)
                    Button("保存为新记录并复制") { model.commitDraft(copy: true) }
                        .disabled(model.draft?.isEmpty != false)
                    if model.draftContext?.editableID != nil {
                        Button("替换原记录…") { confirmReplace = true }.disabled(!model.draftChanged)
                    }
                }.fixedSize()
                Button("复制文字", action: model.copyDraft)
                    .disabled(model.draft?.isEmpty != false)
                    .buttonStyle(.borderedProminent)
                    .help("复制编辑后的文字  ⌘↩")
            }
            TextEditor(text: Binding(get: { model.draft ?? "" }, set: {
                if model.draft != nil { model.draft = $0 }
            }))
            .font(.system(size: 16)).focused($editing).scrollContentBackground(.hidden)
            .padding(10).background(.background, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityLabel("编辑副本")
            HStack {
                if let expiry = model.draftContext?.expiry {
                    Text("草稿随原记录到期 · " + expiry.formatted(date: .abbreviated, time: .shortened))
                } else { Text("收起保留草稿，退出后清空。") }
                if !model.sequenceIDs.isEmpty { Text("顺序粘贴已暂停 · 剩余 \(model.sequenceIDs.count) 条") }
                Spacer()
                Text("\(model.draft?.count ?? 0) 字").monospacedDigit()
            }.font(.callout).foregroundStyle(.secondary)
        }
        .padding(18)
        .onAppear { editing = true }
        .sheet(isPresented: $model.discardPrompt) {
            PanelConfirmation(title: "丢弃未保存的修改？", message: "丢弃后无法恢复这次编辑，原记录不受影响。",
                              cancelTitle: "继续编辑", confirmTitle: "丢弃", cancel: {
                model.discardPrompt = false
                editing = true
            }, confirm: model.discardDraft)
        }
        .alert("更新原记录？", isPresented: $confirmReplace) {
            Button("取消", role: .cancel) {}
            Button("更新", role: .destructive) { model.commitDraft(replacing: true) }
        } message: {
            Text("原内容将替换为纯文本，原有格式和附带图片将移除。收藏、备注、分组和到期时间保留。")
        }
    }
}
