import SwiftUI

struct Shelf: View {
    @ObservedObject var model: Controller
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var scheme

    private var recordLabel: String {
        model.locked ? "解锁历史…" : model.demo ? "开启记录" : model.recording ? "暂停记录" : "继续记录"
    }

    private var options: some View {
        Menu {
            Button(model.captureKeyAvailable ? "区域截图　" + model.prefs.captureKey.0 : "区域截图",
                   action: model.captureRegion).disabled(model.demo)
            Button("软件更新…", action: model.showUpdates)
            Button("设置…", action: model.openSettings).keyboardShortcut(",")
            Button(recordLabel, action: model.record)
            Button("收起面板", action: model.dismiss).keyboardShortcut("w")
            Divider()
            if let clip = model.selected {
                Button("预览") { model.togglePreview() }.keyboardShortcut("y")
                Button(clip.star ? "取消收藏" : "收藏") { model.favorite(clip) }.keyboardShortcut("d")
                Button(clip.work ? "移出工作" : "加入工作") { model.toggleWork(clip) }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
            }
            Button("清空全部记录…") { model.clear = true }.disabled(model.history.clips.isEmpty)
            Divider()
            Text(model.retentionHint)
            Text(model.shortcut || model.demo ? model.prefs.hotkey.0 + (model.prefs.paste ? " 唤出　↩ 尝试粘贴" : " 唤出　↩ 复制　⌘V 粘贴") : "快捷键不可用，请点菜单栏图标")
            Button("退出 Memora") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .bold)).frame(width: 24, height: 28)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("更多操作")
    }

    private func toolbar(width: CGFloat) -> some View {
        let compact = width < 780
        let mini = width < 550
        return HStack(spacing: mini ? 6 : compact ? 12 : 24) {
            if !mini {
                MemoraWordmark(compact: compact)
            }
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索", text: $model.query).textFieldStyle(.plain).focused($focused)
                    .onAppear { focused = true }
                    .onChange(of: model.focus) { _ in focused = true }
                    .simultaneousGesture(TapGesture().onEnded { model.navigating = false })
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("清除搜索")
                }
            }
            .font(.system(size: 15)).padding(.horizontal, 13).frame(maxWidth: 236, minHeight: 34)
            .background(.primary.opacity(0.045), in: Capsule())
            .overlay(Capsule().strokeBorder(.primary.opacity(0.065)))
            .help("搜索内容、图片文字、来源或类型  ⌘F")
            .padding(.trailing, width > 960 ? 24 : 0)

            HStack(spacing: 0) {
                ForEach(ShelfTab.allCases, id: \.self) { tab in
                    let selected = tab == model.tab
                    Button { model.tab = tab } label: {
                        Text(tab.rawValue).font(.system(size: mini ? 13 : 15, weight: selected ? .semibold : .regular))
                            .frame(width: mini ? 44 : compact ? 60 : 92, height: 30)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 9)
                                        .fill(scheme == .dark ? Color(white: 0.32) : .white)
                                        .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
                                }
                            }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(2).background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.primary.opacity(0.06)))
            .fixedSize()
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                if width >= 980, model.selected != nil {
                    Button(action: model.togglePreview) {
                        Label(model.query.isEmpty ? "空格预览" : "⌘Y 预览", systemImage: "eye").font(.callout)
                    }.buttonStyle(.plain).foregroundStyle(.secondary).help("预览选中卡片  ⌘Y")
                }
                if !mini {
                    Button(action: model.captureRegion) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 18, weight: .medium))
                            .frame(width: 28, height: 28).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .disabled(model.demo)
                    .accessibilityLabel("区域截图")
                    .help(model.demo ? "开启记录后可用区域截图" : model.captureHint)
                }
                Button(action: model.record) {
                    HStack(spacing: 6) {
                        Circle().fill(model.recording ? Color.green : Color.orange).frame(width: 10, height: 10)
                        if !model.recording {
                            Text(model.demo && !compact ? "示例 · 开启记录" : recordLabel)
                                .font(.system(size: 13, weight: .medium))
                        }
                    }.frame(minWidth: 24, minHeight: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(recordLabel)
                .help(recordLabel + " · " + model.retentionHint)
                if !compact {
                    Button(action: model.openSettings) { Image(systemName: "gearshape").font(.system(size: 16)) }
                        .buttonStyle(.plain).help("设置  ⌘,")
                }
                options
            }.fixedSize()
        }
        .padding(.horizontal, mini ? 10 : 24).frame(height: 62)
    }

    private var emptyHint: String {
        if !model.query.isEmpty {
            return model.recognizing ? "正在本机识别图片文字，结果会自动更新" : "没有匹配的内容，试试其他关键词"
        }
        switch model.tab {
        case .favorites: return "按 ⌘D 或点卡片上的星标来收藏"
        case .work: return "右键点击卡片，选择「加入工作」"
        case .history:
            if model.demo { return "点「开启记录」开始使用 Memora" }
            if model.locked { return "存档未解锁，记录已暂停" }
            return model.recording ? "去其他应用复制一段文字，再回来看看" : "记录已暂停"
        }
    }

    @ViewBuilder private var cards: some View {
        let items = model.visible
        if items.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: model.query.isEmpty ? "square.on.square.dashed" : "magnifyingglass")
                    .font(.system(size: 30)).foregroundStyle(.secondary)
                Text(emptyHint).font(.headline)
                if model.query.isEmpty {
                    Button(model.retentionHint + " · 设置…", action: model.showHistorySettings).buttonStyle(.link)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, clip in
                            Tile(item: clip, active: model.index == i, pin: { model.favorite(clip) },
                                 shortcut: i < 9 ? i + 1 : nil)
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) { model.choose(clip) }
                                .onTapGesture { model.select(i) }
                                .contextMenu {
                                    Button("预览") { model.select(i); model.togglePreview() }
                                    Button("复制到剪贴板") { model.choose(clip, copyOnly: true) }.disabled(model.demo)
                                    if clip.recognizedText != nil {
                                        Button("复制图片文字") { model.copyRecognizedText(clip) }.disabled(model.demo)
                                    }
                                    Button(clip.star ? "取消收藏" : "收藏") { model.favorite(clip) }
                                    Button(clip.work ? "移出工作" : "加入工作") { model.toggleWork(clip) }
                                    Divider()
                                    Button("删除") { model.delete(clip) }
                                }.id(clip.id)
                        }
                    }.padding(.horizontal, 15)
                }
                .onAppear { if let id = model.selected?.id { reader.scrollTo(id) } }
                .onChange(of: model.selected?.id) { id in if let id { reader.scrollTo(id) } }
                .onChange(of: model.index) { _ in if let id = model.selected?.id { reader.scrollTo(id) } }
            }
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        GeometryReader { geometry in
            if model.previewing, let clip = model.selected {
                ClipPreview(model: model, clip: clip).id(clip.id)
            } else {
                VStack(spacing: 0) {
                    toolbar(width: geometry.size.width)
                    Divider().padding(.horizontal, 14).opacity(0.55)
                    cards.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(height: model.previewing ? nil : 324)
        .background(LinearGradient(colors: [.indigo.opacity(0.10), .white.opacity(0.04), .pink.opacity(0.08)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: shape)
        .background(.regularMaterial, in: shape)
        .overlay(shape.strokeBorder(.white.opacity(scheme == .dark ? 0.19 : 0.72)))
        .overlay(alignment: .bottom) {
            if !model.note.isEmpty {
                Text(model.note).font(.callout).padding(.horizontal, 16).padding(.vertical, 9)
                    .background(.thickMaterial, in: Capsule()).shadow(radius: 4)
                    .padding(.bottom, 12).allowsHitTesting(false)
                    .task(id: model.note) {
                        try? await Task.sleep(for: .seconds(3))
                        if !Task.isCancelled { model.note = "" }
                    }
            } else if !model.storageMessage.isEmpty {
                Button(model.storageMessage, action: model.showHistorySettings)
                    .padding(10).background(.regularMaterial, in: Capsule())
            } else if model.accessDenied {
                Text("无法读取剪贴板，请在系统设置中允许 Memora 访问后重新复制。")
                    .padding(10).background(.regularMaterial, in: Capsule())
            } else if !model.capacityWarning.isEmpty {
                Button(model.capacityWarning, action: model.showHistorySettings)
                    .padding(10).background(.regularMaterial, in: Capsule())
            } else if !model.previewing {
                UpdateReminder(checker: model.updates, show: model.showUpdates)
            }
        }
        .onChange(of: model.previewing) { if $0 { focused = false } }
        .alert("允许 Memora 截取屏幕区域", isPresented: $model.needsCapturePermission) {
            Button("取消", role: .cancel) {}
            Button("打开系统设置") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }
        } message: {
            Text("请在「隐私与安全性」的屏幕录制权限中允许 Memora，然后重新尝试截图。Memora 仅在你主动框选时截图。")
        }
        .alert("清空所有记录、收藏和工作分组？", isPresented: $model.clear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { model.clearHistory() }
        }
    }
}

private struct UpdateReminder: View {
    @ObservedObject var checker: UpdateChecker
    let show: () -> Void

    var body: some View {
        if let release = checker.reminder {
            HStack(spacing: 12) {
                Button(action: show) {
                    Label("发现新版本 " + release.version.label, systemImage: "arrow.down.circle")
                }
                Button(action: checker.skip) { Image(systemName: "xmark") }
                    .help("跳过此构建").accessibilityLabel("跳过此构建")
            }
            .buttonStyle(.plain).font(.callout).padding(.horizontal, 14).padding(.vertical, 8)
            .background(.thickMaterial, in: Capsule()).shadow(radius: 4).padding(.bottom, 10)
        }
    }
}
