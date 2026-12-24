// SPDX-License-Identifier: GPL-2.0-or-later
import AVFAudio
import Foundation
import RadiantFileSystem
import RadiantFoundation
import RadiantGames
import RadiantTestSupport
import Testing

@testable import RadiantInterface

/// The browser's sounds, which play in the editor (5.8).
@MainActor
@Suite("Sounds")
struct SoundPlayerTests {
    /// Makes the bytes of a silent sound.
    ///
    /// - Parameter samples: Its length, of which 11,025 last a second.
    /// - Returns: A WAV file.
    private static func silence(_ samples: Int) -> Data {
        func bytes(_ value: Int, _ count: Int) -> [UInt8] { (0..<count).map { UInt8(value >> ($0 * 8) & 255) } }
        let format = bytes(1, 2) + bytes(1, 2) + bytes(11025, 4) + bytes(11025, 4) + bytes(1, 2) + bytes(8, 2)
        let chunks =
            Array("WAVEfmt ".utf8) + bytes(16, 4) + format + Array("data".utf8) + bytes(samples, 4)
            + [UInt8](repeating: 128, count: samples)
        return Data(Array("RIFF".utf8) + bytes(chunks.count, 4) + chunks)
    }

    @Test("A sound plays until its end or a second click, one at a time, and a broken file says so")
    func playing() async throws {
        let workspace = try TemporaryWorkspace()
        try workspace.write(Self.silence(110_250), to: "base/sound/world/Wind.wav")
        try workspace.write(Self.silence(1102), to: "base/sound/click.wav")
        try workspace.write(Data("nothing".utf8), to: "base/sound/broken.wav")
        try workspace.write(Data(), to: "base/sound/words.mp3")
        let files = try GameFiles(folders: GameFolders(roots: [workspace.root], games: ["base"], archives: .tenPacks))
        let sounds = GameProfile.profile(for: .quake3).sounds
        #expect(sounds.names(in: files) == ["broken.wav", "click.wav", "world/wind.wav"])

        let player = SoundPlayer(volume: 0)
        await player.toggle("world/wind.wav", in: files)
        #expect(player.playing == "world/wind.wav")
        await player.toggle("click.wav", in: files)
        #expect(player.playing == "click.wav")
        for _ in 0..<500 where player.playing != nil { try await Task.sleep(for: .milliseconds(5)) }
        #expect(player.playing == nil, "A tenth of a second is over")
        await player.toggle("world/wind.wav", in: files)
        await player.toggle("world/wind.wav", in: files)
        #expect(player.playing == nil && player.broken.isEmpty)
        await player.toggle("broken.wav", in: files)
        await player.toggle("gone.wav", in: files)
        #expect(player.playing == nil && player.broken == ["broken.wav", "gone.wav"])
        await player.toggle("world/wind.wav", in: files)
        player.stop()
        #expect(player.playing == nil)
    }

    @Test("Every sound of a game can be played", .tags(.retailData), arguments: InstalledGame.installed)
    func retail(game: InstalledGame) async throws {
        let profile = GameProfile.profile(for: GameID(rawValue: game.rawValue) ?? .quake)
        let root = try #require(game.directory)
        let files = try GameFiles(
            folders: GameFolders(roots: [root], games: [profile.files.baseFolder], archives: profile.files.archives))
        let names = profile.sounds.names(in: files)
        #expect(names.count > 200)
        let sounds = ParallelStage.mapNow(names, isParallel: true) { try? SoundFile(named: $0, in: files) }
        let broken = zip(names, sounds).filter { name, sound in
            // The game's own silence has no length.
            let length = (try? sound?.player())?.duration ?? -1
            return length < 0 || length == 0 && name != "misc/null.wav"
        }
        #expect(broken.map(\.0) == [])
    }
}
