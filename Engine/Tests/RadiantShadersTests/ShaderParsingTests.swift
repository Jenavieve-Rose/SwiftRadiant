// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantShaders

/// Tests of the shader parser and of texture resolution on small scripts made in code (chunk 3.3).
///
/// Follows: `ShaderTests.cpp` in the reference.
@Suite("Shader parsing")
struct ShaderParsingTests {
    /// Parses script text.
    ///
    /// - Parameter text: The script.
    /// - Returns: The parsed file.
    /// - Throws: ``MalformedDataError`` for a syntax error.
    private func parse(_ text: String) throws(MalformedDataError) -> ShaderFile {
        try ShaderFile(contents: text.gameBytes, file: "t.shader")
    }

    /// A script that uses each part of the grammar: two shaders, conditions, a clamp and an animation.
    static let grammarScript = """
        // comment
        textures/test/a
        {
          qer_editorimage textures/test/a.tga
          surfaceparm nolightmap
          surfaceparm trans
          cull twosided
          deformVertexes wave 100 sin 0 2 0 1
          if mtex
          {
            map textures/test/a.tga
            nextbundle
            map $lightmap
          }
          endif
          if no_mtex
          {
            clampmap textures/test/b.tga
            blendFunc filter
            rgbGen colorwave 1 0.5 0 sin 0 1 0 1
            tcMod scroll 1 0
          }
          endif
          {
            animMap 10 t/1.tga t/2.tga t/3.tga
            blendFunc GL_ONE GL_ONE
            alphaGen fromentity
          }
        }
        b
        {
        }

        """

    @Test("A script's shaders, stages, conditions and animations are read")
    func grammar() throws {
        let file = try parse(Self.grammarScript)
        #expect(file.unknown.isEmpty)
        #expect(file.shaders.count == 2)
        let first = file.shaders[0]
        #expect(first.editorImage == "textures/test/a.tga")
        #expect(first.surfaceParameters == ["nolightmap", "trans"])
        #expect(first.stages.count == 3)
        #expect(first.stages[0].condition == .multitexture)
        #expect(first.stages[0].textures == ["textures/test/a.tga", "$lightmap"])
        #expect(first.stages[1].condition == .singleTexture)
        #expect(first.stages[1].clamp)
        #expect(first.stages[2].condition == nil)
        #expect(first.stages[2].animationFrequency == 10)
        #expect(first.stages[2].textures.count == 3)
        #expect(first.general.count == 4)
        #expect(first.stages[0].lines.map(\.line) == [11, 12, 13])
        #expect(first.stages[0].lines.first?.condition == .multitexture)
    }

    @Test("Unknown keywords and values are listed with their lines, not refused")
    func unknownWords() throws {
        let file = try parse(
            "a\n{\n  sparkle\n  surfaceparm velvet\n  cull sideways\n  {\n    shimmer\n"
                + "    blendFunc GL_ONE GL_TWO\n    rgbGen wave zigzag 0 1 0 1\n    tcMod wobble\n  }\n}\n")
        #expect(file.unknown.count == 7)
        #expect(
            file.unknown.first
                == ShaderProblem(file: "t.shader", line: 3, message: "a: unknown general keyword 'sparkle'"))
        #expect(file.unknown.map(\.line) == [3, 4, 5, 7, 8, 9, 10])
    }

    @Test(
        "Syntax errors are refused",
        arguments: [
            "a\n{\n  {\n    {\n    }\n  }\n}\n",
            "a\n{\n  {\n    map x\n  }\n",
            "a\n",
            "a\n{\n  endif\n}\n",
            "{\n}\n",
            "a\n{\n  \"unclosed\n}\n",
            "a\n{\n" + String(repeating: "{\n}\n", count: 9) + "}\n",
        ])
    func syntaxErrors(text: String) {
        #expect(throws: MalformedDataError.self) { try parse(text) }
    }

    @Test("Comments, quotes and the DOS end-of-file byte follow the tokenizer's rules")
    func tokens() throws {
        let file = try parse("/* a\ncomment */ \"quoted name\" { map \"two words\" // x\n}\n\u{1A}")
        #expect(file.shaders.map(\.name) == ["quoted name"])
        #expect(file.shaders[0].general.first?.arguments == ["map", "two words"])
        #expect(file.shaders[0].general.first?.line == 2)
        let open = try parse("a { cull none } /* never closed")
        #expect(open.shaders.count == 1)
    }

    @Test(
        "A script's name lookup ignores case and slashes, and the first script wins",
        arguments: ShaderLibrary.Rule.allCases)
    func library(rule: ShaderLibrary.Rule) throws {
        let scripts = ["one.shader": "Textures/A\n{\n}\nb\n{\n}\n", "two.shader": "textures/a\n{\n}\n"]
        let library = try ShaderLibrary(scripts: ["one.shader", "two.shader"], rule: rule) { scripts[$0]?.gameBytes }
        #expect(library.byName.count == 2)
        #expect(library.find("TEXTURES\\a")?.file == "one.shader")
        #expect(
            library.duplicates == [
                ShaderProblem(file: "two.shader", line: 1, message: "textures/a already defined in one.shader")
            ])
        #expect(throws: MalformedDataError.self) {
            try ShaderLibrary(scripts: ["missing.shader"], rule: rule) { _ in nil }
        }
    }

    @Test(
        "Of definitions in one script, the rule says which counts",
        arguments: [(.last, 4), (.first, 1)] as [(rule: ShaderLibrary.Rule, line: Int)])
    func definitionsInOneScript(rule: ShaderLibrary.Rule, line: Int) throws {
        // The second script's definitions count for neither, however many it has.
        let scripts = ["one.shader": "a\n{\n}\nA\n{\n}\n", "two.shader": "\n\na\n{\n}\na\n{\n}\n"]
        let library = try ShaderLibrary(scripts: ["one.shader", "two.shader"], rule: rule) { scripts[$0]?.gameBytes }
        #expect(library.find("a")?.file == "one.shader")
        #expect(library.find("a")?.line == line)
        #expect(library.duplicates.map(\.line) == [4, 3, 6])
    }

    @Test("A texture resolves by its name, then .ftx, then .tga")
    func textureResolution() {
        let present: Set<String> = ["textures/a.ftx", "textures/b.tga", "textures/c.ftx", "textures/c.tga"]
        let exists = { (path: String) in present.contains(path) }
        #expect(TextureReference.resolve("textures/a.tga", exists: exists) == "textures/a.ftx")
        #expect(TextureReference.resolve("textures/b.tga", exists: exists) == "textures/b.tga")
        #expect(TextureReference.resolve("textures/c", exists: exists) == "textures/c.ftx")
        #expect(TextureReference.resolve("textures\\c.tga", exists: exists) == "textures/c.tga")
        #expect(TextureReference.resolve("textures/d.tga", exists: exists) == nil)
        #expect(TextureReference.resolve("$lightmap", exists: exists) == "$lightmap")
        #expect(TextureReference.resolve("", exists: exists) == nil)
    }

    @Test("A shader name resolves through a script or an image")
    func nameResolution() throws {
        let library = try ShaderLibrary(scripts: ["s"], rule: .first) { _ in "defined\n{\n}\n".gameBytes }
        let exists = { (path: String) in path == "textures/x.ftx" }
        #expect(library.resolves("DEFINED", exists: exists))
        #expect(library.resolves("textures/x", exists: exists))
        #expect(!library.resolves("textures/y", exists: exists))
    }
}
