// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: AddTriangleModels and InsertMD3Model, id's q3map/misc_model.c, as Ritual's compiler bakes TIKI models

import RadiantModels
import Testing

@testable import RadiantMap
@testable import RadiantTech3Compiler

@Suite("Static models baked as Ritual's compiler bakes them")
struct StaticModelTests {
    /// The x87 unit's π is a little less than the `double` nearest π, so its sine of that `double` is the
    /// difference, 1.2246063538223773e-16, where a correctly rounded sine gives 1.2246467991473532e-16.
    @Test("Sine and cosine reduce by the x87 unit's 66-bit π")
    func x87Reduction() {
        #expect(X87Trig.sin(Double.pi) == 1.2246063538223773e-16)
        #expect(X87Trig.cos(Double.pi / 2) == 6.1230317691118863e-17)
        #expect(X87Trig.cos(0) == 1)
        #expect(X87Trig.cos(Double.pi) == -1)
    }

    @Test("A misc_model bakes in any case, and any entity with a make_static key atoi reads as not 0")
    func whichEntitiesBake() {
        func entity(_ pairs: [(String, String)]) -> GeometryEntity {
            GeometryEntity(pairs: pairs.map { MapKeyValue(key: $0.0, value: $0.1) })
        }
        #expect(GeometryCompile.bakes(entity([("classname", "MISC_MODEL")])))
        #expect(GeometryCompile.bakes(entity([("classname", "func_static"), ("make_static", " 3x")])))
        #expect(!GeometryCompile.bakes(entity([("classname", "script_model"), ("make_static", "yes")])))
        #expect(!GeometryCompile.bakes(entity([("classname", "script_model"), ("make_static", "0")])))
        #expect(!GeometryCompile.bakes(entity([("classname", "script_model")])))
    }

    @Test("A surface bakes with the first shader of the first line that names it and has shaders")
    func shaderLine() {
        var definition = TikiModelDefinition(name: "models/test.tik")
        var hidden = TikiSurfaceDefinition(name: "all")
        hidden.setFlags = .noDraw
        var trunk = TikiSurfaceDefinition(name: "trunk*")
        trunk.shaders = ["bark.tga", "bark2.tga"]
        var all = TikiSurfaceDefinition(name: "all")
        all.shaders = ["leaf.tga"]
        definition.surfaces = [hidden, trunk, all]
        #expect(GeometryCompile.shaderName(of: "trunk1", in: definition) == "bark.tga")
        #expect(GeometryCompile.shaderName(of: "branch", in: definition) == "leaf.tga")
        definition.surfaces = [hidden]
        #expect(GeometryCompile.shaderName(of: "branch", in: definition).isEmpty)
    }

    @Test("No angles leave a model's axes as they are; a yaw of 90 turns x to y")
    func axes() {
        #expect(StaticModelPlacement.axes(.zero) == [Vec3(1, 0, 0), Vec3(0, 1, 0), Vec3(0, 0, 1)])
        let turned = StaticModelPlacement(origin: Vec3(8, 0, 0), angles: Vec3(0, 90, 0), scale: 1)
        let point = turned.origin + turned.turned(Vec3(16, 0, 0))
        #expect(abs(point.x - 8) < 1e-5 && abs(point.y - 16) < 1e-5 && point.z == 0)
    }

    /// The compiler decodes a packed normal by steps of π/128; latitude 0 and longitude 64 is straight along x,
    /// with the x87 unit's leftovers where a correctly rounded cosine would give others.
    @Test("A packed normal decodes by steps of π/128")
    func packedNormal() {
        let normal = StaticModelPlacement.normal(packed: 64)
        #expect(normal.x == 1 && normal.y == 0 && abs(normal.z) < 1e-7)
        let up = StaticModelPlacement.normal(packed: 0)
        #expect(up == Vec3(0, 0, 1))
    }
}
