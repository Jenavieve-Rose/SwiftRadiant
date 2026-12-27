// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantCompile
import RadiantEditor
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import SwiftUI

/// Compiling the map in the window.
extension MapWindowModel {
    /// Opens the Compile panel and compiles the map as it is now, while it can be edited further.
    ///
    /// - Returns: Whether the game has the new map.
    @discardableResult
    func compile() async -> Bool {
        guard let map else { return false }
        panels.showsCompile = true
        guard map.compile.isAvailable, !map.compile.isRunning else { return false }
        panels.finishEditing()
        if map.session.fileURL == nil { guard await saveAs() else { return false } }
        guard map.compile.begin() else { return false }
        let version = map.session.settledVersion
        let outcome = await compile(map, map.session.settledDocument, version: version)
        let playsWhenDone = map.compile.playsWhenDone
        map.compile.finish(outcome, version: version)
        map.compile.playsWhenDone = false
        announce(outcome)
        if playsWhenDone, outcome == .finished { await play() }
        return outcome == .finished
    }

    /// Compiles a copy of the map and puts the result into the game's folder.
    ///
    /// - Parameters:
    ///   - map: The open map.
    ///   - document: The copy.
    ///   - version: The copy's version.
    /// - Returns: How it ended, or `nil` when the mapper decided against it.
    private func compile(
        _ map: OpenMap, _ document: MapDocument, version: Int
    ) async -> CompileModel.Outcome? {
        let compile = map.compile
        guard let file = map.session.fileURL, let installation = library[map.session.profile.id].installation else {
            compile.add("The game isn’t set up. Choose its folder in the Games window.")
            return .failed
        }
        let name = file.deletingPathExtension().lastPathComponent
        let output = MapOutput(map: name, in: installation, addOn: map.addOn)
        guard await canWrite(output, map) else { return nil }
        let replaced = output.current
        library.compiles[settingsOf: file] = compile.settings
        let request = CompileRequest(
            game: map.session.profile.id, map: await Self.bytes(of: document), name: file.lastPathComponent,
            files: map.files, settings: compile.usedSettings)
        switch await compile.compile(request) {
        case .success(let result):
            for message in result.messages { compile.add(message.text, about: document.object(of: message)) }
            guard await canStillWrite(output, over: replaced, map) else { return nil }
            map.scene.show(portals: result.portals)
            compile.add("No leaks", isGood: true)
            let outcome = await write(result.bytes, to: output, map)
            if outcome == .finished {
                compile.live = map.session.profile.launch.live.map {
                    LiveEntities(document: document, compiled: result, rules: $0)
                }
            }
            return outcome
        case .failure(.stopped): return .stopped
        case .failure(.leak(let leak)):
            map.scene.show(leak, in: document, version: version)
            compile.add("The map leaks: follow the red line to the hole", about: .leak)
            return .leaked
        case .failure(.broken(let error, let entity)):
            compile.add(
                error.reason.prefix(1).uppercased() + error.reason.dropFirst(),
                about: document.object(of: CompileMessage("", entity: entity)))
            return .failed
        }
    }

    /// Asks before a file goes where another was, or in front of one of the game's maps.
    ///
    /// - Parameters:
    ///   - output: The place.
    ///   - map: The open map.
    /// - Returns: Whether the file may be written.
    private func canWrite(_ output: MapOutput, _ map: OpenMap) async -> Bool {
        switch output.owner(in: library.compiles.written) {
        case .app: return true
        case .someoneElse: return await map.compile.ask(.replaces(output.file.lastPathComponent))
        case nil: return output.hidesMap(of: map.files) ? await map.compile.ask(.hides(output.map)) : true
        }
    }

    /// Asks again when someone else has put a file in the place while the map was compiled.
    ///
    /// - Parameters:
    ///   - output: The place.
    ///   - replaced: The file that was there when the compile began, or `nil`.
    ///   - map: The open map.
    /// - Returns: Whether the file may be written.
    private func canStillWrite(
        _ output: MapOutput, over replaced: WrittenMaps.File?, _ map: OpenMap
    ) async -> Bool {
        guard output.owner(in: library.compiles.written) == .someoneElse, output.current != replaced else {
            return true
        }
        return await map.compile.ask(.replaces(output.file.lastPathComponent))
    }

    /// Writes the compiled map.
    ///
    /// - Parameters:
    ///   - bytes: The map.
    ///   - output: The place.
    ///   - map: The open map.
    /// - Returns: How it ended.
    private func write(_ bytes: [UInt8], to output: MapOutput, _ map: OpenMap) async -> CompileModel.Outcome {
        do throws(MapOutputError) {
            let file = try await Self.write(bytes, to: output)
            library.compiles.written.add(file)
            map.compile.compiledFile = file
            return .finished
        } catch {
            map.compile.add(error.description)
            return .failed
        }
    }

    /// Writes a file away from the main actor.
    ///
    /// - Parameters:
    ///   - bytes: The contents.
    ///   - output: The place.
    /// - Returns: The file, for the record.
    /// - Throws: ``MapOutputError`` when it can't be written.
    @concurrent
    nonisolated static func write(
        _ bytes: [UInt8], to output: MapOutput
    ) async throws(MapOutputError) -> WrittenMaps.File {
        try output.write(bytes)
    }

    /// Makes a map's text away from the main actor.
    ///
    /// - Parameter document: The map.
    /// - Returns: The text.
    @concurrent
    private nonisolated static func bytes(of document: MapDocument) async -> [UInt8] { document.bytes }

    /// Tells VoiceOver how a compile ended.
    ///
    /// - Parameter outcome: How.
    private func announce(_ outcome: CompileModel.Outcome?) {
        guard let outcome else { return }
        AccessibilityNotification.Announcement(String(localized: outcome.title)).post()
    }

    /// Selects what a message is about, and brings it into every view.
    ///
    /// - Parameter message: The message.
    func show(_ message: CompileModel.Message) {
        switch message.subject {
        case .leak: goToLeak()
        case .object(let object): show([object])
        case nil: break
        }
    }

    /// Selects objects and brings them into every view.
    ///
    /// - Parameter objects: The objects. Those that are gone are left out.
    private func show(_ objects: Set<MapDocument.ObjectID>) {
        guard let map else { return }
        panels.finishEditing()
        map.scene.tools.show(objects)
        let box = map.scene.box(of: objects)
        guard !box.isEmpty, let viewport else { return }
        state.look(at: box, in: viewport.bounds.size)
        viewport.wake()
    }
}

extension CompileModel.Outcome {
    /// What to call it.
    var title: LocalizedStringResource {
        switch self {
        case .finished: "The map is compiled"
        case .leaked: "The map leaks"
        case .failed: "The map can’t be compiled"
        case .stopped: "The compile was stopped"
        }
    }
}

extension MapDocument {
    /// Returns the object that a message of the compiler is about.
    ///
    /// - Parameter message: The message, which gives places in this map's text.
    /// - Returns: The object, or `nil` when it is about none.
    func object(of message: CompileMessage) -> CompileModel.Message.Subject? {
        guard let entity = message.entity, entities.indices.contains(entity) else { return nil }
        let primitives = entities[entity].primitives
        if let primitive = message.primitive, primitives.indices.contains(primitive) {
            return .object(primitives[primitive].id)
        }
        return entity == 0 ? nil : .object(entities[entity].id)
    }
}
