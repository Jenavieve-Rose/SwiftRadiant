// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGames
import RadiantMap
import Testing

@testable import RadiantEditor

/// The lists of the browser.
@Suite("The browser's lists")
struct BrowserCatalogTests {
    /// The textures of a small game, in the library's order.
    private let catalog = BrowserCatalog(textures: [
        "+0button", "common/caulk", "liquids/lava", "temple/deep/moss", "temple/trim_jade", "temple/wall_moss",
    ])

    @Test("A folder is the first part of a name, and names without one are listed under All")
    func folders() {
        #expect(catalog.groups == ["common", "liquids", "temple"])
        #expect(catalog.names(in: .group("temple")) == ["temple/deep/moss", "temple/trim_jade", "temple/wall_moss"])
        #expect(catalog.names(in: .all).count == 6)
        #expect(catalog.names(in: .group("none")).isEmpty)
    }

    @Test("A search finds every word anywhere in a name, in any case, in the whole game")
    func search() {
        #expect(catalog.names(in: .group("liquids"), search: "MOSS") == ["temple/deep/moss", "temple/wall_moss"])
        #expect(catalog.names(in: .all, search: " wall  temple ") == ["temple/wall_moss"])
        #expect(catalog.names(in: .all, search: "no such").isEmpty)
        #expect(catalog.names(in: .group("liquids"), search: "  ") == ["liquids/lava"])
    }

    @Test("Recent keeps its order, and the map's textures are listed once, also those that the game lacks")
    func ownLists() {
        #expect(catalog.names(in: .recent, recent: ["temple/trim_jade", "common/caulk"]).first == "temple/trim_jade")
        #expect(catalog.names(in: .map, used: ["gone/lost"]) == ["gone/lost"])
    }

    @Test("The map's textures are listed once, however they are spelt")
    func used() throws {
        let faces = ["Temple\\Trim_Jade", "temple/trim_jade", "gone/lost"].map {
            "( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) \($0) 0 0 0 1 1"
        }
        let text = "{\n\"classname\" \"worldspawn\"\n{\n\(faces.joined(separator: "\n"))\n}\n}\n"
        let document = try MapDocument(
            bytes: text.gameBytes, file: "a.map", dialect: GameProfile.profile(for: .quake3).map)
        #expect(document.textureNames == ["gone/lost", "temple/trim_jade"])
        #expect(document.classNames.isEmpty)
    }

    @Test("Entities are grouped by their first word, small groups together, and a search reads their descriptions")
    func entities() {
        let names = ["func_door", "func_plat", "func_wall", "light", "Plant_Fern", "plant_moss", "plant_reed"]
        let catalog = BrowserCatalog(entities: names, help: ["func_plat": "A lift that waits"])
        #expect(catalog.groups == ["func", "plant", BrowserCatalog.otherGroup])
        #expect(catalog.names(in: .group("plant")) == ["Plant_Fern", "plant_moss", "plant_reed"])
        #expect(catalog.names(in: .group(BrowserCatalog.otherGroup)) == ["light"])
        #expect(catalog.names(in: .all, search: "LIFT") == ["func_plat"])
        let models = ["obj/bed.tik", "obj/cup.tik", "obj/jar.tik", "plant_fern.tik"]
        #expect(BrowserCatalog(entities: models).groups == ["obj", BrowserCatalog.otherGroup])
    }
}
