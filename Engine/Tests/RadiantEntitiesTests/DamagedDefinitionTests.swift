// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantEntities

/// Definition files that are cut short or damaged are read as far as they go, and never crash (T1.5).
@Suite("Damaged entity definitions")
struct DamagedDefinitionTests {
    /// A comment with every form of line in it.
    private let quaked = """
        /*QUAKED func_door (0 .5 .8) ? START_OPEN x CRUSHER
        START_OPEN - begins open
        "speed" movement speed (100 default)
        "sounds"
        1) stone
        */
        /*QUAKED light (0 1 0) (-8 -8 -8) (8 8 8)
        */
        """

    /// A file with every kind of statement in it.
    private let fgd = """
        @baseclass base(B) size(-16 -16 0, 16 16 56) color(0 200 0) = A [ a(string) : "A" : "x" + "y" ]
        @PointClass base(A) model({ "path": ":progs/ogre.mdl" }) = b : "Text" // comment
        [ spawnflags(flags) = [ 1 : "Ambush" : 0 : "Waits" ] c(choices) : "C" : 2 = [ 0 : "No" 2 : "Yes" ] ]
        """

    @Test("Every shorter version of a file reads, and names the file in each problem")
    func cutShort() {
        for (text, read) in [(quaked, QuakedReader.read), (fgd, FGDReader.read)] {
            let bytes = text.gameBytes
            let whole = read(bytes, "a").classes.count
            for length in bytes.indices {
                let file = read(Array(bytes[..<length]), "a")
                #expect(file.classes.count <= whole)
                #expect(file.problems.allSatisfy { $0.file == "a" && $0.line >= 1 && $0.line <= 9 })
            }
        }
    }

    @Test("A file with any one byte changed reads without a crash")
    func changed() {
        for (text, read) in [(quaked, QuakedReader.read), (fgd, FGDReader.read)] {
            for index in text.gameBytes.indices {
                for byte in "\"@[]()\n:0\u{FF}".gameBytes {
                    var bytes = text.gameBytes
                    bytes[index] = byte
                    let file = read(bytes, "a")
                    #expect(file.classes.count <= 3)
                }
            }
        }
    }
}
