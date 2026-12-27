// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import SwiftUI

/// The panel with the game's textures, entities, models and sounds.
///
/// A click puts a texture on what is selected, or plays a sound. Entities, models and sounds are dragged into the map,
/// or added with a button.
struct BrowserPanel: View {
    /// The panel's height.
    nonisolated static let height: CGFloat = 236

    /// The panel's width, which leaves room for the Map panel in the smallest window.
    nonisolated static let width: CGFloat = 660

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

    /// Plays the sounds.
    @State private var player = SoundPlayer()

    /// Whether the search field has the keys.
    @FocusState private var isSearching: Bool

    var body: some View {
        let names = names
        GlassPanel(kind: .browser) {
            panels.showsBrowser = false
        } accessory: {
            Picker("Show", selection: $panels.browserTab) {
                Text("Textures").tag(BrowserTab.textures)
                Text("Entities").tag(BrowserTab.entities)
                if scene.catalogs[.models] != nil { Text("Models").tag(BrowserTab.models) }
                Text("Sounds").tag(BrowserTab.sounds)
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
                if let item = chosenItem { ItemDetails(item: item, model: model, scene: scene, player: player) }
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
        .onChange(of: tab) { player.stop() }
        .onDisappear { player.stop() }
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
        case .sounds: "Search sounds"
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
        case .models, .sounds: []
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
                if tab == .textures || tab == .entities {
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
                    case .sounds: itemCell(.sound(name))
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

    /// Makes the cell of an entity, a model or a sound, which can be dragged into the map.
    ///
    /// - Parameter item: The entity, the model or the sound.
    /// - Returns: The cell.
    private func itemCell(_ item: BrowserItem) -> some View {
        ItemCell(
            item: item, title: title(of: item), scene: scene, isChosen: panels.chosen[tab] == item.name, player: player
        ) {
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

    /// Returns the short name of an entity, a model or a sound.
    ///
    /// - Parameter item: The entity, the model or the sound.
    /// - Returns: An entity's name without the word that the open group shares, or a file's without its folder and a sound's ending.
    private func title(of item: BrowserItem) -> String {
        guard case .entity = item else {
            let file = item.name.split(separator: "/").last ?? ""
            // Every sound ends alike, and there is little room.
            guard case .sound = item, let dot = file.lastIndex(of: ".") else { return String(file) }
            return String(file[..<dot])
        }
        guard list.search.isEmpty, case .group(let group) = list.section, group != BrowserCatalog.otherGroup,
            item.name.count > group.count + 1
        else { return item.name }
        return String(item.name.dropFirst(group.count + 1))
    }

    /// The texture that new brushes get, as the lists spell it.
    private var currentTexture: String? {
        scene.tools.currentTexture?.lowercased().replacing("\\", with: "/")
    }

    /// The entity, the model or the sound that is chosen, whatever list is open.
    private var chosenItem: BrowserItem? {
        guard let name = panels.chosen[tab] else { return nil }
        switch tab {
        case .textures: return nil
        case .entities: return .entity(name)
        case .models: return .model(name)
        case .sounds: return .sound(name)
        }
    }

    /// Chooses an entity or a model, plays a sound, or puts a texture on what is selected.
    ///
    /// After a texture the map has the keys again.
    ///
    /// - Parameter name: Its name.
    private func choose(_ name: String) {
        guard tab == .textures else {
            panels.chosen[tab] = name
            if tab == .sounds, let files = model.map?.files { Task { await player.toggle(name, in: files) } }
            return
        }
        Task { await scene.apply(texture: name) }
        model.focusMap()
    }
}
