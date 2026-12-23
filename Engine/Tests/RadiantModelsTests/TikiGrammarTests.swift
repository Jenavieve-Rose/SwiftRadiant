// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `TikiTests.cpp` `testGrammar`, `testUnknownKeywordsAreReportedAndErrorsFail`,
// `testSurfaceWildcards`
import RadiantFoundation
import RadiantModels
import Testing

/// The grammar of `.tik` files, on small files made for the purpose.
@Suite("TIKI grammar")
struct TikiGrammarTests {
    /// Parses a model out of in-memory files.
    ///
    /// - Parameters:
    ///   - name: The model's file.
    ///   - files: The files by path.
    /// - Returns: The definition.
    /// - Throws: ``MalformedDataError`` when the parser refuses the files.
    private func parse(_ name: String, _ files: [String: String]) throws(MalformedDataError) -> TikiModelDefinition {
        try TikiScript.parse(Array((files[name] ?? "").utf8), file: name) { path in files[path].map { Array($0.utf8) } }
    }

    private static let base = """
        TIKI
        $define dir sound/test
        setup
        {
          scale 0.5
          path models/test
          skelmodel base.skb
          surface body shader body.tga
          surface body shader body2.tga
          surface all flags nomipmaps
          surface cape +nodraw damage 0.5
          origin 1 2 3
          lod_scale 2
        }

        """

    private static let model = """
        TIKI
        $include models/base.tik
        init
        {
          server
          {
            classname Test
          }
          client
          {
            cache $dir$/a.wav
          }
        }
        animations
        {
          idle idle.ska default_angles crossblend 200
          run "run fast.ska" weight 2 notimecheck
          {
            server
            {
              first anim idle
              5 sound $dir$/step.wav
              exit stop
            }
            client
            {
              every tagspawn tag_a
              (
              count 1
              life 0.5
              )
              last emitteroff
            }
          }
        }

        """

    @Test("A model with an include, a define, surfaces, init commands and animations parses as the reference's does")
    func grammar() throws {
        let definition = try parse("models/test.tik", ["models/base.tik": Self.base, "models/test.tik": Self.model])
        #expect(definition.unknown.isEmpty)
        #expect(definition.warnings.isEmpty)
        #expect(definition.scale == 0.5)
        #expect(definition.lodScale == 2)
        #expect(definition.hasLodScale)
        #expect(definition.origin.z == 3)
        #expect(definition.skeletonModel == "models/test/base.skb")
        #expect(definition.includes == ["models/base.tik"])
        #expect(definition.surfaces.count == 3)
        #expect(definition.surfaces[0].shaders == ["models/test/body.tga", "models/test/body2.tga"])
        #expect(definition.surfaces[1].name == "all")
        #expect(definition.surfaces[1].setFlags == .noMipmaps)
        #expect(definition.surfaces[2].setFlags == .noDraw)
        #expect(definition.surfaces[2].damage == 0.5)
        #expect(definition.initServer.count == 1)
        #expect(definition.initClient[0].arguments == ["cache", "sound/test/a.wav"])
        try checkAnimations(of: definition)
    }

    /// Checks the animations of the model of ``grammar()``.
    private func checkAnimations(of definition: TikiModelDefinition) throws {
        #expect(definition.animations.count == 2)
        #expect(definition.animations[0].file == "models/test/idle.ska")
        #expect(definition.animations[0].flags == .defaultAngles)
        #expect(definition.animations[0].crossBlend == 200)
        #expect(definition.animations[1].file == "models/test/run fast.ska")
        #expect(definition.animations[1].weight == 2)
        let server = definition.animations[1].server
        #expect(server.count == 3)
        #expect(server[0].frame == TikiFrame.first)
        #expect(server[1].frame == 5)
        #expect(server[1].arguments == ["sound", "sound/test/step.wav"])
        #expect(server[2].frame == TikiFrame.exit)
        let client = definition.animations[1].client
        #expect(client.count == 6)  // every, (, count, life, ), last
        #expect(client[1].arguments[0] == "(")
        #expect(client[2].frame == TikiFrame.every)  // a group line takes the frame before it
        #expect(client[2].arguments == ["count", "1"])
        #expect(client[5].frame == TikiFrame.last)
    }

    @Test("Unknown keywords are collected, and bad values and structure fail")
    func unknownKeywordsAndErrors() throws {
        var files = [
            "a.tik": "setup\n{\n  scale 1\n  sparkle 3\n  surface s glitter\n}\nanimations\n{\n  idle i.ska shiny\n}\n"
        ]
        #expect(try parse("a.tik", files).unknown.count == 3)

        let bad = [
            "setup\n{\n  scale big\n}\n",  // not a number
            "$include a.tik\n",  // includes itself
            "$include missing.tik\n",  // unreadable include
            "animations\n{\n  idle\n}\n",  // no file
            "setup\n{\n  origin 1 2\n}\n",  // too few values
            "anim \"unterminated\n",  // quote
        ]
        for text in bad {
            files["a.tik"] = text
            #expect(throws: MalformedDataError.self, "accepted: \(text)") { try parse("a.tik", files) }
        }

        // The end of the file closes open blocks, with a warning.
        files["a.tik"] = "animations\n{\n  idle i.ska\n  {\n    server\n    {\n      first anim idle\n"
        let closed = try parse("a.tik", files)
        #expect(closed.animations.count == 1)
        #expect(closed.warnings.count == 3)

        // Limits: too many arguments on one command.
        files["a.tik"] = "init\n{\n  server\n  {\n    cmd" + String(repeating: " x", count: 40) + "\n  }\n}\n"
        #expect(throws: MalformedDataError.self) { try parse("a.tik", files) }
    }

    @Test("A line with no frame number runs at frame 0 and says so")
    func unframedCommand() throws {
        let text =
            "animations\n{\n  idle i.ska\n  {\n    client\n    {\n      cache a.wav\n      3 stop\n    }\n  }\n}\n"
        let files = ["a.tik": text]
        let definition = try parse("a.tik", files)
        let client = definition.animations[0].client
        #expect(client[0] == TikiCommand(frame: 0, arguments: ["cache", "a.wav"], line: 7, isUnframed: true))
        #expect(client[1].frame == 3)
        #expect(definition.warnings.map(\.message) == ["command 'cache' has no frame number; it runs at frame 0"])
    }

    @Test("A path is one value across the include chain, and a shader named before it keeps no directory")
    func pathAcrossIncludes() throws {
        let files = [
            "models/a.tik":
                "setup\n{\n  surface s shader early.tga\n  path models/x\n}\n$include models/b.tik\n"
                + "setup\n{\n  skelmodel c.skb\n}\n",
            "models/b.tik": "setup\n{\n  path models/y\n}\n",
        ]
        let definition = try parse("models/a.tik", files)
        #expect(definition.path == "models/y")
        #expect(definition.skeletonModel == "models/y/c.skb")
        #expect(definition.surfaces[0].shaders == ["early.tga"])
        #expect(definition.surfaces[0].shaderDirectories == [""])
    }

    @Test("Defines are applied in the order of their names")
    func defineOrder() throws {
        let files = ["a.tik": "$define a x\n$define b y$a$\ninit\n{\n  server\n  {\n    say $b$ $a$\n  }\n}\n"]
        let definition = try parse("a.tik", files)
        #expect(definition.initServer[0].arguments == ["say", "yx", "x"])
    }

    @Test("Surface names match as the retail loader read them")
    func surfaceWildcards() {
        func matches(_ pattern: String, _ surface: String) -> Bool {
            TikiSurfaceDefinition.matches(pattern: pattern, surface: surface)
        }
        #expect(matches("all", "leg1"))
        #expect(matches("ALL", "body"))
        #expect(matches("material1", "Material1"))
        #expect(!matches("material1", "material10"))
        #expect(matches("leg*", "leg"))
        #expect(matches("leg*", "LEG_left2"))
        #expect(!matches("leg*", "cap_legs"))
        #expect(!matches("leg*", "le"))
        #expect(!matches("*", "anything"))  // a leading '*' is a plain name, as retail
    }
}
