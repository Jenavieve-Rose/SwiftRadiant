// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Observation
import RadiantEditor
import RadiantMap

/// What the Map panel can list.
enum MapSubject: CaseIterable {
    /// The layers, groups, entities and brushes.
    case objects

    /// What is wrong in the map.
    case issues
}

/// What the browser can show.
enum BrowserTab: CaseIterable {
    /// The game's textures.
    case textures

    /// The game's kinds of entities.
    case entities

    /// The models that a map can place.
    case models

    /// The game's sounds.
    case sounds
}

/// Something in the browser that can be put into the map.
enum BrowserItem: Equatable {
    /// A kind of entity.
    case entity(String)

    /// A model.
    case model(String)

    /// A sound, without the folder of all sounds.
    case sound(String)

    /// Its name.
    var name: String {
        switch self {
        case .entity(let name), .model(let name), .sound(let name): name
        }
    }
}

/// The open list of one of the browser's tabs.
struct BrowserList {
    /// The list.
    var section = BrowserCatalog.Section.all

    /// What is looked for.
    var search = ""
}

/// Which panels are open, where they are, and what the Map panel shows.
@MainActor
@Observable
final class PanelState {
    /// What the rows were made from.
    private struct Source: Equatable {
        /// The map's version.
        let version: Int

        /// The open rows.
        let open: Set<MapTree.RowID>

        /// The filter.
        let filter: String
    }

    /// Whether the Map panel is open.
    var showsMap = false

    /// Whether the Inspector is open.
    var showsInspector = false

    /// Whether the browser is open.
    var showsBrowser = false

    /// Whether the UV editor is open.
    var showsUV = false

    /// Whether the Compile panel is open.
    var showsCompile = false

    /// The places of the panels that were moved.
    let places: PanelPlaces

    /// The panel that is being dragged, or `nil`.
    private(set) var drag: PanelDrag?

    /// The panels in the order they lie over each other, the one in front last.
    private(set) var order = PanelKind.allCases

    /// The room for panels in the window.
    @ObservationIgnored var area = CGSize.zero

    /// What the browser shows.
    var browserTab = BrowserTab.textures

    /// The open list and the search of each tab.
    var browserLists: [BrowserTab: BrowserList] = [:]

    /// Whether the browser's search field is to get the keys, which it clears once it has them.
    var wantsSearch = false

    /// The entity, the model and the sound that are chosen in the browser.
    var chosen: [BrowserTab: String] = [:]

    /// What is dragged out of the browser.
    @ObservationIgnored var dragged: BrowserItem?

    /// Takes over what is typed in a field and not confirmed yet, or `nil`.
    @ObservationIgnored var unfinishedEdit: (() -> Void)?

    /// Whether the sheet that replaces a texture is open.
    var isReplacingTexture = false

    /// Whether the sheet that asks how thick a hollow brush's walls are is open.
    var isHollowing = false

    /// Whether the sheet that asks how thick a patch becomes is open.
    var isThickening = false

    /// Whether the sheet that asks how many points a flat patch gets is open.
    var isMakingSheet = false

    /// The rows of the Map panel whose contents are shown.
    var openRows: Set<MapTree.RowID> = []

    /// What the Map panel looks for.
    var filter = ""

    /// What the Map panel lists.
    var mapSubject = MapSubject.objects

    /// The current row of the list of issues.
    var currentIssue: IssueList.Row.ID?

    /// Whether the list of issues is to get the keys, which it clears once it has them.
    var wantsIssues = false

    /// The row of the Map panel that the arrow keys start from: the one chosen last.
    var currentRow: MapTree.RowID?

    /// The layer or the group whose name is being typed in its row, or `nil`.
    var renaming: MapDocument.ObjectID?

    /// Whether the filter field is to get the keys, which it clears once it has them.
    var wantsFilter = false

    /// The panels that were open when they were all hidden.
    @ObservationIgnored private var hidden = (map: true, inspector: true, browser: true, uv: false, compile: false)

    /// The rows that were made last, as a new selection asks for the same again.
    @ObservationIgnored private var made: (source: Source, rows: [MapTree.Row])?

    /// Creates the state of a window's panels, which are all closed.
    ///
    /// - Parameter places: Where the panels are, which a window shares with the others.
    init(places: PanelPlaces = PanelPlaces()) { self.places = places }

    /// Whether any panel is open.
    var hasPanels: Bool { showsMap || showsInspector || showsBrowser || showsUV || showsCompile }

    /// Takes over what is typed in a field.
    ///
    /// Call this before anything else is selected, as the field would then belong to other objects.
    func finishEditing() {
        let edit = unfinishedEdit
        unfinishedEdit = nil
        edit?()
    }

    /// Moves a panel with the pointer.
    ///
    /// - Parameters:
    ///   - kind: The panel.
    ///   - start: Its frame when the drag began.
    ///   - distance: How far the pointer has moved since.
    func drag(_ kind: PanelKind, from start: CGRect, by distance: CGSize) {
        let point = CGPoint(x: start.minX + distance.width, y: start.minY + distance.height)
        drag = PanelDrag(
            kind: kind, frame: CGRect(origin: PanelPlace.inside(point, size: start.size, area: area), size: start.size))
        raise(kind)
    }

    /// Brings a panel in front of the others.
    ///
    /// - Parameter kind: The panel.
    func raise(_ kind: PanelKind) {
        guard order.last != kind else { return }
        order.removeAll { $0 == kind }
        order.append(kind)
    }

    /// Leaves a panel where it was dragged to, and remembers that.
    ///
    /// - Parameter kind: The panel. Nothing happens when it isn't the one that is dragged.
    func drop(_ kind: PanelKind) {
        guard let drag, drag.kind == kind else { return }
        places.all[drag.kind] = PanelPlace(of: drag.frame, in: area)
        self.drag = nil
    }

    /// Hides every panel, or brings back those that were open.
    func toggleAll() {
        if hasPanels {
            hidden = (showsMap, showsInspector, showsBrowser, showsUV, showsCompile)
            (showsMap, showsInspector, showsBrowser, showsUV, showsCompile) = (false, false, false, false, false)
        } else {
            (showsMap, showsInspector, showsBrowser, showsUV, showsCompile) = hidden
        }
    }

    /// Returns the Map panel's rows.
    ///
    /// - Parameter session: The map.
    /// - Returns: The rows from top to bottom.
    func rows(of session: EditorSession) -> [MapTree.Row] {
        let source = Source(version: session.version, open: openRows, filter: filter)
        if let made, made.source == source { return made.rows }
        let rows = MapTree.rows(of: session.document, open: openRows, filter: filter)
        made = (source, rows)
        return rows
    }

    /// Opens the Map panel and puts the keys in its filter field.
    func findObjects() {
        showsMap = true
        mapSubject = .objects
        wantsFilter = true
    }

    /// Opens the browser and puts the keys in its search field.
    ///
    /// - Parameter tab: What it shows.
    func browse(_ tab: BrowserTab) {
        browserTab = tab
        showsBrowser = true
        wantsSearch = true
    }

    /// Chooses an entity, a model or a sound in its tab of the browser.
    ///
    /// - Parameter item: The entity, the model or the sound.
    func choose(_ item: BrowserItem) {
        switch item {
        case .entity(let name): chosen[.entities] = name
        case .model(let name): chosen[.models] = name
        case .sound(let name): chosen[.sounds] = name
        }
    }
}
