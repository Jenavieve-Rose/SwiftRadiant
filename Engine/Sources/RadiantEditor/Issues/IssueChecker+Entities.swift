// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEntities
import RadiantMap

/// What is wrong with entities and groups.
extension IssueChecker {
    /// Returns the issues of a map's entities.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - facts: What the game has.
    /// - Returns: The issues.
    static func entityIssues(of document: MapDocument, facts: IssueFacts) -> [MapIssue] {
        var issues = leakIssues(of: document, leak: facts.leak) + groupIssues(of: document)
        issues += targetIssues(of: document, catalog: facts.catalog)
        guard let catalog = facts.catalog else { return issues }
        var unknown = SharedIssues(.unknownClass)
        var models = SharedIssues(.missingModel)
        var hasStart = false
        for entity in document.entities.dropFirst() where !entity.isContainer {
            let name = entity.className
            hasStart = hasStart || isStart(name)
            if let model = facts.missingModel(entity) { models.add(model, entity.id) }
            // Compilers put what is in a plain group into the world.
            guard name.lowercased() != "func_group" else { continue }
            guard let kind = catalog[name] else {
                unknown.add(name.isEmpty ? "No class" : name, entity.id)
                continue
            }
            if let part = missingPart(of: entity, kind: kind, catalog: catalog) {
                issues.append(MapIssue(.missingPart, of: entity.id, part: part, text: "\(name) has no \(part)"))
            }
        }
        let isEmpty = document.entities.count == 1 && document.world?.primitives.isEmpty != false
        if !hasStart, !isEmpty { issues.append(MapIssue(.noStart, of: nil, text: "The map has no player start")) }
        return issues + unknown.issues + models.issues
    }

    /// Returns the issue of the leak that the last compile found.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - leak: The leak, or `nil`.
    /// - Returns: The issue, or none.
    private static func leakIssues(of document: MapDocument, leak: IssueFacts.Leak?) -> [MapIssue] {
        guard let leak else { return [] }
        let entity = document.entities.first { $0.id == leak.entity }
        let name = entity.map(\.className) ?? ""
        let place = "From \(name.isEmpty ? "an entity" : name)"
        return [
            MapIssue(.leak, of: entity?.id, text: leak.isOutdated ? "\(place), before the last change" : place)
        ]
    }

    /// Returns whether a player can start at an entity.
    ///
    /// - Parameter name: The entity's class.
    /// - Returns: `true` for each kind of start. From `info_player_intermission` the map is only seen between rounds.
    private static func isStart(_ name: String) -> Bool {
        let name = name.lowercased()
        return name.hasPrefix("info_player") && name != "info_player_intermission"
    }

    /// Returns what an entity can't do without and doesn't have.
    ///
    /// - Parameters:
    ///   - entity: The entity.
    ///   - kind: Its class.
    ///   - catalog: The game's classes.
    /// - Returns: The key, or “brushes”, or `nil` when nothing is missing.
    private static func missingPart(
        of entity: MapDocument.Entity, kind: EntityClass, catalog: EntityCatalog
    ) -> String? {
        let name = kind.name.lowercased()
        let lacks = { (key: String) in entity.spelling(of: key).flatMap(entity.value(forKey:))?.isEmpty != false }
        // These only count or pass on, and work without a place in the map.
        let needsBrushes = kind.shape == .brush && !["trigger_counter", "trigger_relay"].contains(name)
        if needsBrushes, entity.primitives.isEmpty, lacks("model") { return "brushes" }
        if kind.ownModel != nil || kind.name == catalog.modelClass?.name, lacks("model") { return "model" }
        if name == "trigger_teleport", lacks("target") { return "target" }
        return name.hasSuffix("_changelevel") && lacks("map") ? "map" : nil
    }

    /// Returns the keys that name an entity that isn't there.
    ///
    /// Some entities name a class there, whose entities they make while the game runs.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - catalog: The game's classes, or `nil` before they are read.
    /// - Returns: The issues.
    private static func targetIssues(of document: MapDocument, catalog: EntityCatalog?) -> [MapIssue] {
        let names = Set(document.targetNames.map { $0.lowercased() })
        return document.entities.flatMap { entity in
            var known: Set<String> = []
            return entity.pairs.compactMap { pair -> MapIssue? in
                guard MapDocument.namesTarget(pair.key), !pair.value.isEmpty, !names.contains(pair.value.lowercased()),
                    catalog?[pair.value] == nil, known.insert(pair.key).inserted
                else { return nil }
                // Without the key a teleporter would only have another issue. Of a key that is there twice, a fix would
                // take the good one too.
                let needsKey =
                    pair.key.lowercased() == "target" && entity.className.lowercased() == "trigger_teleport"
                    || entity.pairs.count { $0.key == pair.key } > 1
                return MapIssue(
                    .missingTarget, of: entity.id, part: pair.key, needsMapper: needsKey,
                    text: "\(entity.className): \(pair.key) “\(pair.value)”")
            }
        }
    }

    /// Returns the groups with nothing in them.
    ///
    /// - Parameter document: The map.
    /// - Returns: The issues.
    private static func groupIssues(of document: MapDocument) -> [MapIssue] {
        let plain = document.entities.filter { entity in
            entity.className.lowercased() == "func_group" && !entity.isContainer && entity.primitives.isEmpty
        }
        return document.groups.filter { document.members(of: $0.id).isEmpty }.map { group in
            MapIssue(.emptyGroup, of: group.id, text: group.name)
        } + plain.map { MapIssue(.emptyGroup, of: $0.id, text: "A group without a name") }
    }
}
