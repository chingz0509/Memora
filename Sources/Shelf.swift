import SwiftUI

// Leave a gap in the card outline so it stays distinct from the lens at 17 pt.
private struct CardLens: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 7, y: 12.75))
        path.addLine(to: CGPoint(x: 3, y: 12.75))
        path.addQuadCurve(to: CGPoint(x: 1, y: 10.75), control: CGPoint(x: 1, y: 12.75))
        path.addLine(to: CGPoint(x: 1, y: 4))
        path.addQuadCurve(to: CGPoint(x: 3, y: 2), control: CGPoint(x: 1, y: 2))
        path.addLine(to: CGPoint(x: 13.5, y: 2))
        path.addQuadCurve(to: CGPoint(x: 15.5, y: 4), control: CGPoint(x: 15.5, y: 2))
        path.addLine(to: CGPoint(x: 15.5, y: 6.25))
        path.addEllipse(in: CGRect(x: 8.6, y: 7.3, width: 5.9, height: 5.9))
        path.move(to: CGPoint(x: 13.64, y: 12.34))
        path.addLine(to: CGPoint(x: 16.2, y: 14.9))
        let scale = min(rect.width, rect.height) / 17
        return path.applying(CGAffineTransform(translationX: rect.midX - 8.5 * scale, y: rect.midY - 8.5 * scale)
            .scaledBy(x: scale, y: scale))
    }
}

// Use the same SwiftUI label renderer for buttons and menus. The native
// borderless menu style substitutes its own symbol size and label layout.
private struct PanelToolStyle: ButtonStyle {
    var active = false
    var inSearch = false

    func makeBody(configuration: Configuration) -> some View {
        Control(configuration: configuration, active: active, inSearch: inSearch)
    }

    private struct Control: View {
        let configuration: ButtonStyleConfiguration
        let active: Bool
        let inSearch: Bool
        @Environment(\.isEnabled) private var enabled
        private typealias HoverState = State<Bool>
        @HoverState private var hovering = false

        var body: some View {
            let tint = active ? Color.accentColor : Color.primary
            let highlight = configuration.isPressed ? 0.14 : hovering ? 0.07 : 0
            configuration.label
                .font(.system(size: 15, weight: .regular))
                .imageScale(.medium)
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(tint.opacity(active ? 1 : 0.8))
                .frame(minWidth: 32, minHeight: 32)
                .background(tint.opacity(active && !inSearch ? 0.10 + highlight : highlight),
                            in: RoundedRectangle(cornerRadius: inSearch ? 16 : 8, style: .continuous))
                .contentShape(Rectangle())
                .opacity(enabled ? 1 : 0.38)
                .onHover { hovering = $0 }
        }
    }
}

struct Shelf: View {
    @ObservedObject var model: Controller
    @FocusState private var focused: Bool
    private typealias BoardChange = State<Int?>
    @BoardChange private var clearRequest: Int?

    private var recordLabel: String {
        model.locked ? "解锁历史…" : model.demo ? "开启记录" : model.recording ? "暂停记录" : "继续记录"
    }

    private var options: some View {
        Menu {
            Button(model.captureKeyAvailable ? "区域截图　" + model.prefs.captureKey.0 : "区域截图",
                   action: model.captureRegion).disabled(model.demo)
            Button("新建文字记录…", action: model.newDraft).keyboardShortcut("n").disabled(model.demo || model.locked)
            Button("软件更新…", action: model.showUpdates)
            Button("设置…", action: model.openSettings).keyboardShortcut(",")
            Button("顺序粘贴", action: model.openSequence).disabled(model.locked)
            Button(recordLabel, action: model.record)
            if model.recording || model.pauseHint != nil {
                Menu(model.pauseHint ?? "定时暂停") { PauseOptions(model: model) }
            }
            if model.recording {
                Button(model.skipNext ? "取消跳过下一次复制" : "跳过下一次复制", action: model.toggleSkip)
            }
            if model.prefs.appLock == true { Button("立即锁定", action: model.lockNow) }
            Toggle("保持面板打开", isOn: $model.keepOpen)
            Button("收起面板", action: model.dismiss).keyboardShortcut("w")
            Divider()
            if let clip = model.selected {
                Button("多选…", action: model.beginSelection)
                Button("内容详情…") { model.detailTarget = clip }
                Button("预览") { model.togglePreview() }.keyboardShortcut("y")
                if !model.demo && clip.editableText != nil {
                    Button("编辑后复制…") { model.startEditing(clip) }.keyboardShortcut("e")
                }
                Button(clip.star ? "取消收藏" : "收藏") { model.favorite(clip) }.keyboardShortcut("d")
                Button(clip.work ? "移出工作" : "加入工作") { model.toggleWork(clip) }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                if !model.demo {
                    Button(clip.pinnedAt == nil ? "置顶" : "取消置顶") { model.togglePin(clip) }
                    MembershipMenu(model: model, ids: [clip.id])
                }
            }
            if let undo = model.undoBatch, undo.deadline > Date() {
                Button("撤销删除 \(undo.clips.count) 条记录  ⌘Z", action: model.undoDeletion)
            }
            Button("清空系统剪贴板…") { clearRequest = model.pasteboard.changeCount }.disabled(model.demo)
            Button("清空全部记录…") { model.prepareClear(); model.clear = true }.disabled(model.history.clips.isEmpty && model.groups.isEmpty && model.draft == nil && model.undoBatch == nil)
            Divider()
            Text(model.retentionHint)
            Text(model.shortcut ? model.prefs.hotkey.0 + (model.prefs.paste ? " 唤出　↩ 尝试粘贴" : " 唤出　↩ 复制　⌘V 粘贴") : "快捷键不可用，请点菜单栏图标")
            Button("退出 Memora") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis")
        }
        .menuStyle(.button).menuIndicator(.hidden)
        .accessibilityLabel("更多操作").help("更多操作")
    }

    private var filterMenu: some View {
        Menu {
            Picker("类型", selection: $model.kind) {
                Text("全部类型").tag(Kind?.none)
                ForEach(Kind.allCases, id: \.self) { kind in
                    Label(kind.rawValue, systemImage: kind.icon).tag(Optional(kind))
                }
            }.pickerStyle(.inline)
            Divider()
            Picker("来源应用", selection: $model.sourceFilter) {
                Text("全部应用").tag(String?.none)
                ForEach(model.sources, id: \.self) { source in
                    Text(verbatim: source.isEmpty ? "未知来源" : source).tag(Optional(source))
                }
            }.pickerStyle(.menu)
            Menu("复制日期 · " + model.dateFilter.title) {
                ForEach([DayFilter.all, .today, .yesterday, .week, .month], id: \.title) { option in
                    Button((option == model.dateFilter ? "✓ " : "") + option.title) { model.dateFilter = option }
                }
                Button("自定日期范围…") { model.datePickerOpen = true }
            }
            if model.tab == .favorites {
                Picker("收藏排序", selection: $model.favoriteSort) {
                    ForEach(FavoriteSort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
            if model.hasFilters {
                Button("清除筛选", action: model.resetFilters)
            }
        } label: {
            Image(systemName: model.hasFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .menuStyle(.button).menuIndicator(.hidden)
        .buttonStyle(PanelToolStyle(active: model.hasFilters, inSearch: true)).fixedSize()
        .accessibilityLabel("筛选类型、来源应用、日期和收藏排序").help((model.kind?.rawValue ?? "全部类型") + " · " + model.dateFilter.title + " · " + (model.sourceFilter ?? "全部应用"))
    }

    private func filterChip(_ label: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            HStack(spacing: 5) {
                Text(label).lineLimit(1)
                Image(systemName: "xmark").font(.caption2.weight(.semibold))
            }.padding(.horizontal, 8).padding(.vertical, 4)
                .background(.primary.opacity(0.07), in: Capsule())
        }.buttonStyle(.plain)
            .accessibilityLabel("移除筛选：\(label)")
            .help("移除「\(label)」筛选")
    }

    private var activeFilters: some View {
        HStack(spacing: 6) {
            if let kind = model.kind { filterChip(kind.rawValue) { model.kind = nil } }
            if let source = model.sourceFilter {
                filterChip(source.isEmpty ? "未知来源" : source) { model.sourceFilter = nil }
            }
            if model.dateFilter != .all { filterChip(model.dateFilter.title) { model.dateFilter = .all } }
            Button("清除筛选", action: model.resetFilters).buttonStyle(.link).fixedSize()
        }.font(.callout).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.bottom, 6)
    }

    private var sequenceButton: some View {
        Button("顺序粘贴", action: model.openSequence)
            .buttonStyle(.bordered).fixedSize().disabled(model.locked)
            .help("把多条记录按顺序复制或粘贴")
    }

    private var panelTools: some View {
        HStack(spacing: 4) {
            Button { model.keepOpen.toggle() } label: {
                Image(systemName: model.keepOpen ? "pin.fill" : "pin")
            }
            .buttonStyle(PanelToolStyle(active: model.keepOpen))
            .accessibilityLabel("保持面板打开").help("保持面板打开")
            .accessibilityValue(model.keepOpen ? "已开启" : "已关闭")
            if !model.demo, model.selected != nil {
                Button(action: model.togglePreview) {
                    CardLens().stroke(lineWidth: 1.18).frame(width: 17, height: 17)
                }.accessibilityLabel("预览选中卡片").help("预览选中卡片  ⌘Y")
            }
            if !model.visible.isEmpty, model.sequenceSession == nil {
                Button("多选", action: model.beginSelection).help("⌘ 点选或 ⇧ 连选")
            }
            Button(action: model.captureRegion) {
                Image(systemName: "camera.viewfinder")
            }.disabled(model.demo).accessibilityLabel("区域截图").help(model.captureHint)
            Button(action: model.openSettings) {
                Image(systemName: "gearshape")
            }.accessibilityLabel("设置").help("设置  ⌘,")
        }
        .buttonStyle(PanelToolStyle()).fixedSize()
    }

    private func toolbar(width: CGFloat) -> some View {
        let compact = width < 760
        let oneRow = width >= 1040
        return Group {
            if oneRow {
                HStack(spacing: 12) {
                    MemoraWordmark(compact: true, markSize: 22).fixedSize()
                    GroupTabs(model: model, compact: true, mini: false)
                    searchField
                    if model.sequenceSession == nil { sequenceButton }
                    panelTools
                    recordingButton
                    options.buttonStyle(PanelToolStyle()).fixedSize()
                }
            } else {
                VStack(spacing: 5) {
                    HStack(spacing: 10) {
                        MemoraWordmark(compact: width < 480, markSize: 22).fixedSize()
                        Spacer(minLength: 0)
                        if model.sequenceSession == nil { sequenceButton }
                        recordingButton
                        options.buttonStyle(PanelToolStyle()).fixedSize()
                    }
                    HStack(spacing: 10) {
                        GroupTabs(model: model, compact: true, mini: compact)
                        searchField
                        if !compact { panelTools }
                    }
                }
            }
        }
        .padding(.horizontal, compact ? 14 : 20)
        .frame(height: oneRow ? 49 : 80)
    }

    private var searchField: some View {
        HStack(spacing: 4) {
            filterMenu
            TextField("搜索复制过的内容", text: $model.query).textFieldStyle(.plain)
                .focused($focused)
                .frame(minWidth: 92)
                .onAppear { focused = true }
                .onChange(of: model.focus) { _ in focused = true }
                .simultaneousGesture(TapGesture().onEnded { model.navigating = false })
            if !model.query.isEmpty {
                Text("\(model.visible.isEmpty ? 0 : model.index + 1)/\(model.visible.count)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary).fixedSize()
                    .help("当前位置 / 匹配记录数")
                Button(action: model.clearQuery) { Image(systemName: "xmark.circle") }
                    .buttonStyle(PanelToolStyle(inSearch: true)).accessibilityLabel("清除搜索")
            }
        }
        .font(.system(size: 14))
        .padding(.leading, 3).padding(.trailing, model.query.isEmpty ? 10 : 3)
        .frame(minHeight: 32)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
        .help("搜索复制过的内容  ⌘F")
        .layoutPriority(1)
    }

    private var recordingButton: some View {
        Button(action: model.record) {
            HStack(spacing: 6) {
                if model.recording {
                    Circle().fill(Color.green).frame(width: 6, height: 6)
                }
                Text(model.recording ? "记录中" : recordLabel)
                    .font(.system(size: 13, weight: .medium))
            }.padding(.horizontal, 8)
        }
        .buttonStyle(PanelToolStyle(active: model.demo))
        .fixedSize()
        .accessibilityLabel(recordLabel)
        .accessibilityValue(model.recording ? "记录中" : "")
        .help([model.pauseHint, recordLabel].compactMap { $0 }.joined(separator: " · "))
        .contextMenu {
            Button(recordLabel, action: model.record)
            PauseOptions(model: model)
        }
    }

    private var emptyHint: String {
        if let source = model.sourceFilter { return "当前条件下没有来自「" + (source.isEmpty ? "未知来源" : source) + "」的记录" }
        if model.dateFilter != .all { return "所选日期内没有匹配的记录" }
        if let kind = model.kind { return "当前条件下没有匹配的" + kind.rawValue }
        if !model.query.isEmpty {
            return model.recognizing ? "正在本机识别图片文字，结果会自动更新" : "没有匹配的内容，试试其他关键词"
        }
        switch model.tab {
        case .pinned: return "右键卡片，选择「置顶」"
        case .favorites: return "按 ⌘D 或点卡片上的星标来收藏"
        case .group: return "右键卡片或多选后，选择「分组」加入这里"
        case .work: return "右键点击卡片，选择「加入工作」"
        case .history:
            if model.demo { return "点「开启记录」开始使用 Memora" }
            if model.locked { return "存档未解锁，记录已暂停" }
            return model.recording ? "去其他应用复制一段文字，再回来看看" : "记录已暂停"
        }
    }

    @ViewBuilder private func cards(height: CGFloat) -> some View {
        let items = model.visible
        let order = model.selecting && !model.demo ? model.orderedIDs(in: items) : []
        let numbers = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0 + 1) })
        let queuePositions = Dictionary(uniqueKeysWithValues: model.sequenceIDs.enumerated().map { ($1, $0 + 1) })
        if items.isEmpty {
            let pausedHistory = model.tab == .history && model.query.isEmpty && !model.hasFilters
                && !model.demo && !model.locked && !model.recording
            VStack(spacing: 8) {
                Image(systemName: model.query.isEmpty ? "square.on.square.dashed" : "magnifyingglass")
                    .font(.system(size: 26)).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(emptyHint).font(.headline)
                if pausedHistory {
                    Text("继续记录后，新复制的内容会出现在这里。")
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button(recordLabel, action: model.record).buttonStyle(.borderedProminent)
                } else if model.hasFilters {
                    Button("清除筛选", action: model.resetFilters).buttonStyle(.link)
                } else if model.locked && model.tab == .history && model.query.isEmpty {
                    Button(recordLabel, action: model.record).buttonStyle(.borderedProminent)
                }
            }.padding(.horizontal, 12).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, clip in
                            if model.sequenceSession != nil && !model.selecting {
                                sequenceCard(clip, position: queuePositions[clip.id], height: height).id(clip.id)
                            } else {
                                Tile(item: clip, active: model.selecting ? model.markedIDs.contains(clip.id) : model.index == i,
                                 pin: { model.favorite(clip) }, shortcut: !model.selecting && i < 9 ? i + 1 : nil,
                                 selecting: model.selecting, mergeNumber: numbers[clip.id],
                                 cardHeight: height,
                                 dragModel: model.demo || model.selecting ? nil : model,
                                 query: model.query, groupNames: model.groups.filter { clip.groupIDs?.contains($0.id) == true }.map(\.name))
                                .overlay {
                                    if model.selecting && model.index == i {
                                        RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1, dash: [4]))
                                    }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) { if !model.selecting { model.choose(clip) } }
                                .onTapGesture { model.click(clip, modifiers: NSEvent.modifierFlags) }
                                .highPriorityGesture(TapGesture().modifiers(.command).onEnded {
                                    model.click(clip, modifiers: .command)
                                })
                                .highPriorityGesture(TapGesture().modifiers(.shift).onEnded {
                                    model.click(clip, modifiers: .shift)
                                })
                                .contextMenu { ClipMenu(model: model, clip: clip) }
                                .modifier(CardDrop(model: model, destination: .favoritePosition(clip.id)))
                                .id(clip.id)
                            }
                        }
                    }.padding(.horizontal, 15)
                }
                .onAppear { if let id = model.selected?.id { reader.scrollTo(id) } }
                .onChange(of: model.selected?.id) { id in if let id { reader.scrollTo(id) } }
                .onChange(of: model.index) { _ in if let id = model.selected?.id { reader.scrollTo(id) } }
            }
        }
    }

    private func sequenceCard(_ clip: Clip, position: Int?, height: CGFloat) -> some View {
        Button {
            model.toggleSequenceItem(clip)
        } label: {
            Tile(item: clip, active: position != nil, pin: {}, mergeNumber: position,
                 cardHeight: height,
                 query: model.query, sequencePicker: true)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!model.canEditSequenceOrder)
        .accessibilityHint(position == nil ? "加入顺序队列" : "从顺序队列移出")
    }

    private var hasStorageWarning: Bool {
        !model.storageMessage.isEmpty || model.accessDenied || !model.capacityWarning.isEmpty
    }

    private var showPasteAccess: Bool {
        model.needsPasteAccess && (model.prefs.paste || model.prefs.quickPaste == true)
    }

    private var warningHeight: CGFloat {
        (hasStorageWarning ? 28 : 0) + (model.demo || !model.shortcutWarning.isEmpty ? 32 : 0) + (showPasteAccess ? 28 : 0)
    }

    private func warningText(_ message: String, short: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(message).fixedSize()
            Text(short)
        }
        .accessibilityLabel(message)
        .help(message)
    }

    // Persistent failures need their own space, even during a timed undo or a draft.
    @ViewBuilder private var warnings: some View {
        if !model.shortcutWarning.isEmpty || model.demo {
            LaunchHint(model: model)
        }
        if showPasteAccess {
            Button("直接粘贴需要授权 · 前往设置") {
                model.settingsPage = 0
                model.openSettings()
            }.buttonStyle(.link).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                .padding(.horizontal, 14)
        }
        if hasStorageWarning {
            HStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                if !model.storageMessage.isEmpty {
                    Button(action: model.showHistorySettings) {
                        warningText(model.storageMessage, short: model.locked ? "存档未解锁" : "保存异常 · 查看设置")
                    }
                }
                if model.accessDenied {
                    warningText("无法读取剪贴板，请在系统设置中允许 Memora 访问后重新复制", short: "无剪贴板访问权限")
                }
                if !model.capacityWarning.isEmpty {
                    Button(action: model.showHistorySettings) {
                        warningText(model.capacityWarning, short: String(model.capacityWarning.prefix { $0 != "，" && $0 != "。" }))
                    }
                }
            }
            .lineLimit(1).font(.callout).buttonStyle(.link)
            .padding(.horizontal, 16).frame(maxWidth: .infinity).frame(height: 28)
            .background(.orange.opacity(0.10))
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        GeometryReader { geometry in
            VStack(spacing: 0) {
                if model.draft != nil {
                    warnings
                    ClipEditor(model: model)
                } else if model.previewing, let clip = model.selected {
                    warnings
                    ClipPreview(model: model, clip: clip).id(clip.id)
                } else {
                    if model.selecting {
                        SelectionBar(model: model)
                    } else {
                        toolbar(width: geometry.size.width)
                        if model.hasFilters && model.sequenceSession == nil { activeFilters }
                    }
                    Divider().padding(.horizontal, 14).opacity(0.55)
                    warnings
                    HStack(spacing: 0) {
                        let pins = model.history.clips.filter { $0.pinnedAt != nil }.count
                        let showing = model.tab == .pinned
                        if !model.selecting && (showing || (pins > 0 && model.tab == .history)) {
                            Button { model.tab = showing ? .history : .pinned } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: showing ? "chevron.backward" : "pin.fill")
                                    Text(showing ? "返回" : "置顶")
                                    Text(String(pins)).monospacedDigit()
                                }.font(.callout).frame(width: 46).padding(.vertical, 10)
                                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(.plain).padding(.leading, 12)
                                .help(showing ? "返回全部历史" : "只查看置顶记录")
                        }
                        GeometryReader { gallery in
                            cards(height: max(1, gallery.size.height - 20))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    if model.sequenceSession != nil {
                        SequenceControls(model: model)
                    }
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor), in: shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.09)))
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                if !model.note.isEmpty {
                    Text(model.note).font(.callout).padding(.horizontal, 16).padding(.vertical, 9)
                        .background(.thickMaterial, in: Capsule()).shadow(radius: 4)
                        .padding(.bottom, 12).allowsHitTesting(false)
                        .task(id: model.note) {
                            try? await Task.sleep(for: .seconds(3))
                            if !Task.isCancelled { model.note = "" }
                        }
                }
                if model.draft == nil && !model.selecting {
                    HStack(spacing: 8) {
                        if model.skipNext {
                            Button("将跳过下一次复制 · 取消", action: model.toggleSkip)
                                .buttonStyle(.plain).padding(9).background(.regularMaterial, in: Capsule())
                        }
                        if let undo = model.undoBatch, !model.previewing {
                            Button("已删除 \(undo.clips.count) 条 · 撤销  ⌘Z", action: model.undoDeletion)
                                .buttonStyle(.plain).padding(.horizontal, 14).padding(.vertical, 8)
                                .background(.thickMaterial, in: Capsule()).shadow(radius: 3)
                        }
                    }.padding(.bottom, 10)
                    if !model.previewing && model.note.isEmpty && !model.skipNext && model.sequenceSession == nil &&
                        model.undoBatch == nil && warningHeight == 0 {
                        UpdateReminder(checker: model.updates, show: model.showUpdates)
                    }
                }
            }
        }
        .onChange(of: model.previewing) { if $0 { focused = false } }
        .sheet(isPresented: $model.firstRecordingPrompt) {
            FirstRecordingSheet(model: model)
        }
        .alert(model.deletion?.promptTitle ?? "", isPresented: Binding(
            get: { model.deletion != nil }, set: { if !$0 { model.deletion = nil } }
        ), presenting: model.deletion) { request in
            Button(request.removesStar ? "保留收藏" : "取消", role: .cancel) {}
            Button(request.removesStar ? "取消收藏" : "删除", role: .destructive) { model.confirmDeletion(request) }
        } message: { request in
            Text(request.promptMessage)
        }
        .alert("联网获取网页信息？", isPresented: Binding(
            get: { model.linkRequest != nil }, set: { if !$0 { model.linkRequest = nil } }
        ), presenting: model.linkRequest) { clip in
            Button("取消", role: .cancel) {}
            Button("获取") { model.fetchLink(clip) }
        } message: { clip in
            Text("将通过系统访问此完整网址及其资源，包括可能含有私人信息的参数。标题和图标随记录保存。\n" + String(clip.content.prefix(180)))
        }
        .alert("部分文件已失效", isPresented: Binding(
            get: { model.partialFiles != nil }, set: { if !$0 { model.partialFiles = nil } }
        ), presenting: model.partialFiles) { request in
            Button("取消", role: .cancel) {}
            Button(request.reveal ? "显示可用文件" : "仅复制可用文件") { model.confirmPartial(request) }
        } message: { request in
            Text("共 \(request.original.files.count) 项，其中 \(request.available.count) 项可用。原记录和文件不会改变。")
        }
        .alert("撤销需要腾出空间", isPresented: Binding(
            get: { model.undoProposal != nil }, set: { if !$0 { model.undoProposal = nil } }
        ), presenting: model.undoProposal) { proposal in
            Button("取消", role: .cancel) {}
            Button("清理并撤销", role: .destructive) { model.confirmUndo(proposal) }
        } message: { proposal in
            Text("将清理 \(proposal.removals.count) 条普通记录，清理无法撤销。将保留新复制、重新复制和受保护的记录。也可取消并提高历史上限。")
        }
        .sheet(item: $model.groupDrop) { GroupDropSheet(model: model, clip: $0) }
        .sheet(item: $model.expiryTarget) { ExpirySheet(model: model, clip: $0) }
        .sheet(item: $model.detailTarget) { ClipDetails(model: model, clip: $0) }
        .clipboardConfirmation(model, request: $clearRequest)
        .sheet(item: $model.memoTarget) { MemoSheet(model: model, clip: $0) }
        .sheet(isPresented: $model.datePickerOpen) { DayRangeSheet(model: model) }
        .sheet(isPresented: $model.newGroupPrompt, onDismiss: {
            model.pendingGroupMembers = []
            model.groupName = ""
        }) {
            NewGroupSheet(model: model)
        }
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
        .alert("清空所有记录、收藏和自定义分组？", isPresented: $model.clear) {
            Button("取消", role: .cancel) { model.clearReview = nil }
            Button("清空", role: .destructive) { model.confirmClearHistory() }
        } message: { Text(model.clearReview?.clearMessage ?? "") }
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

private struct LaunchHint: View {
    @ObservedObject var model: Controller
    private var failed: Bool { !model.shortcutWarning.isEmpty }

    var body: some View {
        HStack(spacing: 10) {
            if failed {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(model.shortcutWarning + "，可点菜单栏 M 图标打开")
                Button("重试", action: model.retryPanelKey)
                Button("更换快捷键…") {
                    model.settingsPage = 0
                    model.openSettings()
                }
            } else {
                Image(systemName: "info.circle").foregroundStyle(Color.accentColor)
                Text("下面是示例。开启记录后，会显示你新复制的内容。")
            }
        }
        .font(.callout).lineLimit(1).buttonStyle(.link)
        .padding(.horizontal, 12).frame(maxWidth: .infinity).frame(height: 32)
        .background((failed ? Color.orange : Color.primary).opacity(failed ? 0.08 : 0.035))
    }
}

private extension DeletionRequest {
    var removesStar: Bool { action == .unstar || action == .unstarSingle }

    var promptTitle: String {
        if removesStar { return "取消 \(count) 条收藏？" }
        return action == .single ? "删除这条受保护的记录？" : "删除选中的 \(count) 条记录？"
    }

    var promptMessage: String {
        if removesStar { return "仅保存收藏时，这些记录会从加密存档移除。当前面板仍可使用到退出。" }
        let detail = action != .single && protectedCount > 0 ? "其中 \(protectedCount) 条已收藏、置顶或加入分组。" : ""
        return detail + "记录会从历史、收藏和所有分组中移除。30 秒内可撤销最近一次删除。原文件不受影响。"
    }
}
