import SwiftUI

struct NewGroupSheet: View {
    @ObservedObject var model: Controller
    @FocusState private var focused: Bool

    private func submit() {
        guard model.newGroupPrompt else { return }
        let ids = model.pendingGroupMembers
        if let group = model.createGroup(model.groupName, members: ids) {
            if ids.isEmpty { model.tab = .group(group.id) }
            model.newGroupPrompt = false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("新建分组").font(.headline)
            TextField("分组名称", text: $model.groupName).focused($focused).onSubmit(submit)
            if !model.groupName.isEmpty && model.validName(model.groupName) == nil {
                Text("输入 1–30 个字符，不可重名。").foregroundStyle(.orange)
            }
            Text(model.retentionHint).font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("取消") { model.newGroupPrompt = false }.keyboardShortcut(.cancelAction)
                Button(model.pendingGroupMembers.isEmpty ? "新建" : "新建并加入", action: submit)
                    .disabled(model.validName(model.groupName) == nil).keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 340).onAppear { focused = true }
    }
}

struct GroupTabs: View {
    @ObservedObject var model: Controller
    let compact: Bool
    let mini: Bool
    @Environment(\.colorScheme) private var scheme

    private func label(_ title: String, active: Bool, menu: Bool = false) -> some View {
        HStack(spacing: 3) {
            Text(title).lineLimit(1).truncationMode(.tail)
            if menu { Image(systemName: "chevron.down").font(.system(size: 9, weight: .medium)) }
        }
        .font(.system(size: mini ? 13 : 15, weight: active ? .semibold : .regular))
        .frame(width: mini ? 44 : compact ? 60 : 92, height: 30)
        .background {
            if active {
                RoundedRectangle(cornerRadius: 9).fill(scheme == .dark ? Color(white: 0.32) : .white)
                    .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
            }
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    var body: some View {
        HStack(spacing: 0) {
            Button { model.tab = .history } label: { label("历史", active: model.tab == .history) }
            Button { model.tab = .favorites } label: { label("收藏", active: model.tab == .favorites) }
                .modifier(CardDrop(model: model, destination: .favorite))
            if model.demo {
                Button { model.tab = .work } label: { label("工作", active: model.tab == .work) }
            } else {
                Menu {
                    Button("工作") { model.tab = .work }
                    ForEach(model.groups) { group in
                        Button(group.name) { model.tab = .group(group.id) }
                    }
                    Divider()
                    Button("新建分组…") { model.promptForGroup() }.disabled(model.locked)
                    Button("管理分组…", action: model.showGroupSettings)
                } label: {
                    label(model.activeGroup?.name ?? "工作", active: model.tab == .work || model.activeGroup != nil, menu: true)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden)
                .frame(width: mini ? 54 : compact ? 76 : 104, height: 30).clipped()
                .background {
                    if model.tab == .work || model.activeGroup != nil {
                        RoundedRectangle(cornerRadius: 9).fill(scheme == .dark ? Color(white: 0.32) : .white)
                            .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
                    }
                }
                .modifier(CardDrop(model: model, destination: .group))
                .help(model.activeGroup?.name ?? "工作与自定义分组")
            }
        }
        .buttonStyle(.plain).padding(2)
        .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.primary.opacity(0.06)))
        .fixedSize()
    }
}

struct MembershipMenu: View {
    @ObservedObject var model: Controller
    let ids: Set<UUID>
    var body: some View {
        Menu("分组") {
            ForEach(model.groups) { group in
                let members = model.history.clips.filter { ids.contains($0.id) && $0.groupIDs?.contains(group.id) == true }
                if members.count < ids.count {
                    Button("加入「\(group.name)」") { model.setMembers(ids, group: group.id, included: true) }
                }
                if !members.isEmpty {
                    Button("移出「\(group.name)」") { model.setMembers(ids, group: group.id, included: false) }
                }
            }
            Divider()
            Button("新建分组并加入…") { model.promptForGroup(ids) }
            Button("管理分组…", action: model.showGroupSettings)
        }.fixedSize().disabled(ids.isEmpty)
    }
}

struct MergeMenu: View {
    @ObservedObject var model: Controller
    var body: some View {
        if model.markedIDs.count == 1 {
            Button("复制", action: model.copySelection).help("复制所选记录  ⌘C")
        } else {
            mergeOptions
        }
    }

    private var mergeOptions: some View {
        Menu("合并复制") {
            Button("合并复制  ⌘C") { model.mergeCopy() }
            Button("顺序粘贴", action: model.startSequence)
            Button("合并后编辑…") { model.mergeCopy(edit: true) }
            Divider()
            Picker("顺序", selection: $model.mergeOrder) {
                ForEach(MergeOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Picker("分隔符", selection: $model.mergeSeparator) {
                ForEach(MergeSeparator.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Text("图片使用识别文字，文件使用路径")
        }.fixedSize().disabled(model.markedIDs.count < 2)
    }
}
