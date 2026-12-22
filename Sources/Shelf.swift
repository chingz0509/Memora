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
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorSchemeContrast) private var contrast

    private func options(compact: Bool = false) -> some View {
        Menu {
            Button("新建文字记录…", action: model.newDraft).keyboardShortcut("n").disabled(model.demo || model.locked)
            Button("区域截图", action: model.captureRegion).disabled(model.demo).help(model.captureHint)
            if compact {
                if !model.demo, model.selected != nil { Button("预览选中卡片", action: model.togglePreview) }
                if !model.visible.isEmpty, model.sequenceSession == nil { Button("多选", action: model.beginSelection) }
                Toggle("保持面板打开", isOn: $model.keepOpen)
            }
            Divider()
            Button("隐私中心…") {
                model.settingsPage = 2
                model.openSettings()
            }
            Button("设置…", action: model.openSettings).keyboardShortcut(",")
            if model.prefs.appLock == true { Button("立即锁定", action: model.lockNow) }
            Button("收起面板", action: model.dismiss).keyboardShortcut("w")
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
            if showsActions, let clip = model.selected {
                Spacer(minLength: 0)
                ReturnAction(model: model, clip: clip)
                    .frame(maxWidth: 164, alignment: .trailing).layoutPriority(1)
            }
        }.font(.callout).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.bottom, 6)
    }

    private var sequenceButton: some View {
        Button("顺序粘贴", action: model.openSequence)
            .buttonStyle(.bordered).fixedSize().disabled(model.locked)
            .help("按顺序粘贴多条记录")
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
                    options().buttonStyle(PanelToolStyle()).fixedSize()
                }
            } else {
                VStack(spacing: 5) {
                    HStack(spacing: 10) {
                        MemoraWordmark(compact: width < 480, markSize: 22).fixedSize()
                        Spacer(minLength: 0)
                        if model.sequenceSession == nil { sequenceButton }
                        recordingButton
                        options(compact: compact).buttonStyle(PanelToolStyle()).fixedSize()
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
            if let date = model.searchIntent.date {
                Image(systemName: "calendar").foregroundStyle(Color.accentColor)
                    .help("按复制日期筛选 · " + date).accessibilityLabel("复制日期" + date)
            }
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
        .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(model.query.isEmpty ? Color.primary.opacity(0.06) : Color.accentColor.opacity(0.58))
            .animation(still ? nil : .easeOut(duration: 0.14), value: model.query.isEmpty)
            .allowsHitTesting(false))
        .help("搜索复制过的内容  ⌘F\n试试「昨天的截图」「上周 链接」或「重庆银行」的拼音首字母 cqyh。用英文双引号搜索日期原文。")
        .layoutPriority(1)
    }

    private var recordingButton: some View {
        Button(action: model.record) {
            HStack(spacing: 6) {
                if model.recording {
                    Circle().fill(Color.green).frame(width: 6, height: 6)
                }
                Text(model.recording ? "记录中" : model.recordingActionTitle)
                    .font(.system(size: 13, weight: .medium))
            }.padding(.horizontal, 8)
        }
        .buttonStyle(PanelToolStyle(active: model.demo))
        .fixedSize()
        .accessibilityLabel(model.recordingActionTitle)
        .accessibilityValue(model.recording ? "记录中" : "")
        .help([model.pauseHint, model.recordingActionTitle].compactMap { $0 }.joined(separator: " · "))
        .contextMenu {
            Button(model.recordingActionTitle, action: model.record)
            PauseOptions(model: model)
            if model.recording {
                Divider()
                Button(model.skipNext ? "取消跳过" : "跳过下一次复制", action: model.toggleSkip)
            }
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
            return model.recording ? "去其他应用复制一段文字，再回来看看" : (model.pauseHint ?? "记录已暂停")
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
                    Button(model.recordingActionTitle, action: model.record).buttonStyle(.borderedProminent)
                } else if model.hasFilters {
                    Button("清除筛选", action: model.resetFilters).buttonStyle(.link)
                } else if model.locked && model.tab == .history && model.query.isEmpty {
                    Button(model.recordingActionTitle, action: model.record).buttonStyle(.borderedProminent)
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
                                 query: model.matchQuery, masked: model.masksPreview(clip), groupNames: model.groups.filter { clip.groupIDs?.contains($0.id) == true }.map(\.name))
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
                 query: model.matchQuery, masked: model.masksPreview(clip), sequencePicker: true)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!model.canEditSequenceOrder)
        .accessibilityHint(position == nil ? "加入顺序队列" : "从顺序队列移出")
    }

    private var hasStorageWarning: Bool {
        !model.storageMessage.isEmpty || model.accessDenied || !model.capacityWarning.isEmpty
    }

    private var showsActions: Bool {
        !model.demo && !model.selecting && model.selected != nil && !model.skipNext &&
        model.undoBatch == nil && model.sequenceIDs.isEmpty && warningHeight == 0
    }

    private var warningHeight: CGFloat {
        (hasStorageWarning ? 28 : 0) + (model.demo || !model.shortcutWarning.isEmpty ? 32 : 0)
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
                    Divider().padding(.horizontal, 14).opacity(0.32)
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
                    if showsActions, model.sequenceSession == nil, !model.hasFilters, let clip = model.selected {
                        CardActions(model: model, clip: clip)
                    }
                }
            }
        }
        .background {
            if solid || contrast == .increased {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else {
                shape.fill(LinearGradient(colors: [.indigo.opacity(0.105), .white.opacity(0.045), .pink.opacity(0.075)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .overlay(shape.strokeBorder(contrast == .increased ? Color.primary.opacity(0.6) :
                                    Color.white.opacity(scheme == .dark ? 0.24 : 0.78), lineWidth: 1))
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
                        UpdateReminder(checker: model.updates, show: model.showAbout)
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
        .sheet(item: $model.linkRequest) { clip in
            PanelConfirmation(title: "联网获取网页信息？",
                              message: "将通过系统访问此完整网址及其资源，包括可能含有私人信息的参数。标题和图标随记录保存。\n" + String(clip.content.prefix(180)),
                              confirmTitle: "获取", destructive: false, cancel: { model.linkRequest = nil }, confirm: {
                guard !model.interfaceLocked, model.linkRequest?.id == clip.id else { return }
                model.linkRequest = nil
                model.fetchLink(clip)
            })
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
