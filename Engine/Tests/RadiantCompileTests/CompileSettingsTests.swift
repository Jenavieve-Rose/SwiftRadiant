// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantGames
import RadiantTech3Compiler
import Testing

@testable import RadiantCompile

@Suite("What a mapper chooses for a compile")
struct CompileSettingsTests {
    /// The one game with a compiler so far.
    private let profile = GameProfile.profile(for: .fakk2)

    @Test("Final gives no words, Quick the profile's quick ones, and one's own only what was chosen")
    func words() {
        var settings = CompileSettings()
        #expect(settings.choice == .final)
        #expect(settings.words(for: profile).isEmpty)
        settings.choice = .quick
        #expect(settings.words(for: profile) == ["-fastvis", "-noextra"])
        settings.choice = .custom
        #expect(settings.words(for: profile).isEmpty)
    }

    @Test("Changing an option of Quick starts from Quick's options")
    func change() throws {
        var settings = CompileSettings()
        settings.choice = .quick
        settings.set(.on, for: "-nowater", of: .geometry, in: profile)
        #expect(settings.choice == .custom)
        #expect(settings.words(for: profile) == ["-nowater", "-fastvis", "-noextra"])
        settings.set(nil, for: "-fastvis", of: .visibility, in: profile)
        #expect(settings.words(for: profile) == ["-nowater", "-noextra"])
        #expect(settings.value(for: "-nowater", of: .geometry, in: profile) == .on)
    }

    @Test("Settings are the same after they are saved and read")
    func saving() throws {
        var settings = CompileSettings()
        settings.set(.number(8), for: "-window", of: .visibility, in: profile)
        settings.set(.on, for: "-nolight", of: .light, in: profile)
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(CompileSettings.self, from: data) == settings)
    }

    @Test("Every option of every stage reaches the compiler", arguments: GameProfile.profile(for: .fakk2).stages)
    func options(_ stage: CompileStage) throws {
        for option in stage.options {
            var settings = CompileSettings()
            let value: StageSettings.Value =
                if case .number(let number) = option.kind { .number(number.range.lowerBound) } else { .on }
            settings.set(value, for: option.flag, of: stage.kind, in: profile)
            var options = MapCompileOptions()
            try options.apply(settings.words(for: profile))
            #expect(options != MapCompileOptions(), "\(option.flag)")
        }
    }

    @Test("Skipping visibility wins over a quick estimate, in any order")
    func skipWins() throws {
        for words in [["-novis", "-fastvis"], ["-fastvis", "-novis"]] {
            var options = MapCompileOptions()
            try options.apply(words)
            #expect(options.vis == .none)
        }
    }

    @Test("A word the compiler doesn't know, or a missing number, is refused")
    func unknownWords() {
        var options = MapCompileOptions()
        #expect(throws: SwitchError.self) { try options.apply(["-bounce"]) }
        #expect(throws: SwitchError.self) { try options.apply(["-window"]) }
        #expect(throws: SwitchError.self) { try options.apply(["-window", "0"]) }
        #expect(options == MapCompileOptions())
    }
}
