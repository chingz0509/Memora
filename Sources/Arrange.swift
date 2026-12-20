import SwiftUI
import UniformTypeIdentifiers

private let cardType = UTType(exportedAs: "local.memora.card-id", conformingTo: .data)
enum DropDestination { case favorite, group, favoritePosition(UUID) }

struct InternalCardDrag: ViewModifier {
    let clip: Clip
    let enabled: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if enabled {
            content.contentShape(Rectangle()).onDrag {
                let provider = NSItemProvider()
                let bytes = Data(clip.id.uuidString.utf8)
                provider.registerDataRepresentation(forTypeIdentifier: cardType.identifier, visibility: .ownProcess) { completion in
                    completion(bytes, nil)
                    return nil
                }
                return provider
            } preview: {
                Label("整理记录", systemImage: "rectangle.stack").padding(8).background(.regularMaterial)
            }
        } else { content }
    }
}

struct CardDrop: ViewModifier {
    @ObservedObject var model: Controller
    let destination: DropDestination
    private typealias Flag = State<Bool>
    @Flag private var targeted = false

    @ViewBuilder func body(content: Content) -> some View {
        if model.canArrange && accepts {
            content.overlay {
                if targeted { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.accentColor, lineWidth: 2).allowsHitTesting(false) }
            }.onDrop(of: [cardType], isTargeted: $targeted) { providers in
                guard let provider = providers.first else { return false }
                provider.loadDataRepresentation(forTypeIdentifier: cardType.identifier) { data, _ in
                    guard let data, let id = UUID(uuidString: String(decoding: data, as: UTF8.self)) else { return }
                    DispatchQueue.main.async { model.placeCard(id, at: destination) }
                }
                return true
            }
        } else { content }
    }

    private var accepts: Bool {
        if case .favoritePosition = destination { return model.tab == .favorites }
        return true
    }
}

@MainActor extension Controller {
    var canArrange: Bool { !demo && !locked && !interfaceLocked && !selecting && draft == nil && deletion == nil }

    func placeCard(_ id: UUID, at destination: DropDestination) {
        guard canArrange, let clip = history.clips.first(where: { $0.id == id && !$0.expired }) else { return }
        switch destination {
        case .favorite:
            if !clip.star { favorite(clip) } else { note = "已在收藏中" }
        case .group:
            if groups.isEmpty {
                if clip.work { note = "已在工作分组中" }
                else { toggleWork(clip) }
            } else { groupDrop = clip }
        case .favoritePosition(let target):
            moveFavorite(clip, to: target)
        }
    }
}

struct GroupDropSheet: View {
    @ObservedObject var model: Controller
    let clip: Clip

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("将记录加入分组").font(.headline)
            List {
                Button("工作") {
                    if model.canArrange && !clip.expired && !model.history.clips.contains(where: { $0.id == clip.id && $0.work }) {
                        model.toggleWork(clip)
                    }
                    model.groupDrop = nil
                }.disabled(clip.work)
                ForEach(model.groups) { group in
                    Button(group.name) {
                        if model.canArrange && !clip.expired && model.history.clips.contains(where: { $0.id == clip.id }) {
                            model.setMembers([clip.id], group: group.id, included: true)
                        }
                        model.groupDrop = nil
                    }.disabled(clip.groupIDs?.contains(group.id) == true)
                }
            }.frame(height: 156)
            Button("取消") { model.groupDrop = nil }.keyboardShortcut(.cancelAction)
        }.padding(18).frame(width: 300)
    }
}
