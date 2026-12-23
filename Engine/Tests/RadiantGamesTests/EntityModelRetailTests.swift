// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantEntities
import RadiantFileSystem
import RadiantTestSupport
import Testing

@testable import RadiantGames

/// Every model that a game's definitions name is in that game's files (T1.3).
extension RetailGameTests {
    /// The paths that are missing from an installation, and why.
    static let missingModels: [String: String] = [:]

    @Test("Every model the definitions name is there", arguments: installations)
    func models(_ installation: Installation) throws {
        var files = try installation.files()
        // Quake III's one file of definitions has Team Arena's classes too.
        if installation.profile.id == .quake3, installation.addOn == nil,
            let pack = Self.installations.first(where: { $0.game == installation.game && $0.addOn != nil })
        {
            files = try pack.files()
        }
        let catalog = try EntityCatalog(profile: installation.profile, addOn: installation.addOn, files: files)
        let missing = catalog.classes.flatMap { entity in
            entity.models.filter { !files.fileExists(at: $0.path) && Self.missingModels[$0.path] == nil }
                .map { "\(entity.name): \($0.path)" }
        }
        #expect(missing == [], "\(installation.testDescription)")
    }
}
