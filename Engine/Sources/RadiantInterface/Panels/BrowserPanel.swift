// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The panel at the window's bottom with the game's textures, entities and models.
///
/// A click puts a texture on what is selected. Entities and models are dragged into the map, or added with a button.
struct BrowserPanel: View {
    /// The panel's height.
    static let height: CGFloat = 236

    /// The width of the list of groups.
    private static let listWidth: CGFloat = 148

    /// The window's model.
    let model: MapWindowModel

    /// The map as it is drawn, which has the pictures.
    let scene: MapScene

    /// What the browser shows.
    @Bindable var panels: PanelState

    /// The names that the map uses, which are only looked up when the map has come to rest.
    @State private var used: [String] = []

    /// Whether the search field has the keys.
    @FocusState private var isSearching: Bool

    var body: some View {
        let names = names
        GlassPanel(title: "Browser", width: nil) {
            panels.showsBrowser = false
        } accessory: {
            Picker("Show", selection: $panels.browserTab) {
                Text("Textures").tag(BrowserTab.textures)
                Text("Entities").tag(BrowserTab.entities)
                if scene.catalogs[.models] != nil { Text("Models").tag(BrowserTab.models) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            SearchField(title: searchTitle, text: search) { model.focusMap() }
                .focused($isSearching)
                .frame(minWidth: 120, maxWidth: 200)
                .onSubmit { if let first = names.first { choose(first) } }
        } content: {
            HStack(spacing: 12) {
                sections.frame(width: Self.listWidth)
                if names.isEmpty {
                    Text(emptyText).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    grid(names)
                }
                if let item = chosenItem { ItemDetails(item: item, model: model, scene: scene) }
            }
        }
        .frame(height: Self.height)
        .task(id: [AnyHashable(scene.session.version), AnyHashable(tab)]) {
            // A drag makes a new version for every frame, and cancels this each time.
            if !used.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
            if !Task.isCancelled { used = namesInMap }
        }
        .task(id: panels.wantsSearch) {
            guard panels.wantsSearch else { return }
            isSearching = true
            panels.wantsSearch = false
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Browser")
    }

    /// What is shown.
    private var tab: BrowserTab { panels.browserTab }

    /// The open list of what is shown.
    private var list: BrowserList { panels.browserLists[tab] ?? BrowserList() }

    /// What is looked for.
    private var search: Binding<String> {
        Binding {
            list.search
        } set: {
            panels.browserLists[tab, default: BrowserList()].search = $0
        }
    }

    /// What the search field is for.
    private var searchTitle: LocalizedStringKey {
        switch tab {
        case .textures: "Search textures"
        case .entities: "Search entities"
        case .models: "Search models"
        }
    }

    /// The names that are shown.
    private var names: [String] {
        let recent = tab == .textures ? scene.tools.recentTextures : tab == .entities ? scene.tools.recentEntities : []
        return scene.catalogs[tab]?.names(in: list.section, search: list.search, recent: recent, used: used) ?? []
    }

    /// The names that the map uses.
    private var namesInMap: [String] {
        switch tab {
        case .textures: scene.session.document.textureNames
        case .entities: scene.session.document.classNames
        case .models: []
        }
    }

    /// Why nothing is shown.
    private var emptyText: LocalizedStringKey {
        guard let catalog = scene.catalogs[tab] else { return "Looking through the game’s files" }
        if catalog.names.isEmpty { return "The game’s files have none." }
        if !list.search.isEmpty { return "Nothing has these words in its name." }
        return list.section == .recent ? "What you use appears here." : "The map has none yet."
    }

    /// The lists to choose from: the editor's own, then the groups.
    private var sections: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                if tab != .models {
                    section(.recent, title: "Recent", systemImage: "clock")
                    section(.map, title: "In This Map", systemImage: "map")
                }
                section(.all, title: "All", systemImage: "square.grid.2x2")
                ForEach(scene.catalogs[tab]?.groups ?? [], id: \.self) { group in
                    section(.group(group), title: group, systemImage: "folder")
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .id(tab)
    }

    /// Makes the row of a list.
    ///
    /// - Parameters:
    ///   - section: The list.
    ///   - title: Its name.
    ///   - systemImage: Its symbol.
    /// - Returns: The row.
    private func section(_ section: BrowserCatalog.Section, title: String, systemImage: String) -> some View {
        let isChosen = list.section == section && list.search.isEmpty
        return Button {
            panels.browserLists[tab] = BrowserList(section: section)
        } label: {
            Label(title, systemImage: systemImage)
                .fontWeight(isChosen ? .semibold : .regular)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PanelRowStyle(isChosen: isChosen))
        .help(title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// The pictures.
    ///
    /// - Parameter names: What to show.
    /// - Returns: The pictures in rows.
    private func grid(_ names: [String]) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76, maximum: 92), spacing: 4)], spacing: 4) {
                ForEach(names, id: \.self) { name in
                    switch tab {
                    case .textures:
                        TextureCell(name: name, scene: scene, isChosen: name == currentTexture) { choose(name) }
                    case .entities: itemCell(.entity(name))
                    case .models: itemCell(.model(name))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        // The names are small, and a bright wall right behind the panel shines through its glass.
        .background(.black.opacity(0.35), in: .rect(cornerRadius: GlassMetrics.rowCorner))
        .clipShape(.rect(cornerRadius: GlassMetrics.rowCorner))
        // Another list starts at its top.
        .id([AnyHashable(tab), AnyHashable(list.section), AnyHashable(list.search)])
    }

    /// Makes the cell of an entity or a model, which can be dragged into the map.
    ///
    /// - Parameter item: The entity or the model.
    /// - Returns: The cell.
    private func itemCell(_ item: BrowserItem) -> some View {
        ItemCell(item: item, title: title(of: item), scene: scene, isChosen: panels.chosen[tab] == item.name) {
            choose(item.name)
        }
        // Beside the button's own click, so that a second one adds it.
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.add(item) })
        .onDrag {
            // Choosing it here would open its details, move the grid under the pointer and end the drag.
            panels.dragged = item
            return NSItemProvider(object: item.name as NSString)
        }
    }

    /// Returns the short name of an entity or a model.
    ///
    /// - Parameter item: The entity or the model.
    /// - Returns: An entity's name without the word that the open group shares, or a model's without its folder.
    private func title(of item: BrowserItem) -> String {
        if case .model(let name) = item { return name.split(separator: "/").last.map(String.init) ?? name }
        guard list.search.isEmpty, case .group(let group) = list.section, group != BrowserCatalog.otherGroup,
            item.name.count > group.count + 1
        else { return item.name }
        return String(item.name.dropFirst(group.count + 1))
    }

    /// The texture that new brushes get, as the lists spell it.
    private var currentTexture: String? {
        scene.tools.currentTexture?.lowercased().replacing("\\", with: "/")
    }

    /// The entity or the model that is chosen, whatever list is open.
    private var chosenItem: BrowserItem? {
        guard let name = panels.chosen[tab] else { return nil }
        return tab == .models ? .model(name) : .entity(name)
    }

    /// Chooses an entity or a model, or puts a texture on what is selected and gives the keys back to the map.
    ///
    /// - Parameter name: Its name.
    private func choose(_ name: String) {
        guard tab == .textures else {
            panels.chosen[tab] = name
            return
        }
        Task { await scene.apply(texture: name) }
        model.focusMap()
    }
}

/// A texture in the browser: its picture over its name.
private struct TextureCell: View {
    /// The picture's width and height.
    private static let size: CGFloat = 60

    /// The texture's name.
    let name: String

    /// The map as it is drawn, which has the picture.
    let scene: MapScene

    /// Whether new brushes get this texture.
    let isChosen: Bool

    /// Puts the texture on what is selected.
    let action: () -> Void

    /// The picture or why there is none, once it is known.
    @State private var thumbnail: TextureThumbnail?

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                picture
                    .frame(width: Self.size, height: Self.size)
                    .background(Color.primary.opacity(0.12))
                    .clipShape(.rect(cornerRadius: 6))
                    .overlay {
                        if isChosen {
                            RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 3)
                        }
                    }
                Text(name.split(separator: "/").last.map(String.init) ?? name)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PanelRowStyle(isChosen: isChosen, padding: 4, height: nil))
        .help(help)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .task(id: scene.assets == nil ? "" : name) { thumbnail = await scene.thumbnail(ofTexture: name) }
    }

    /// The picture, or a sign that there is none.
    @ViewBuilder private var picture: some View {
        switch thumbnail {
        case .picture(let image, _, _):
            Image(decorative: image, scale: 1).resizable().interpolation(.medium).scaledToFit()
        case .problem: Image(systemName: "photo.badge.exclamationmark").font(.title2)
        case nil: Color.clear
        }
    }

    /// The whole name with the picture's size, or with the reason why there is none.
    private var help: String {
        switch thumbnail {
        case .picture(_, let width, let height): "\(name)\n\(width) × \(height)"
        case .problem(let reason): "\(name)\n\(reason)"
        case nil: name
        }
    }
}
