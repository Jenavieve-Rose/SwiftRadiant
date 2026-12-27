// SPDX-License-Identifier: GPL-2.0-or-later
import CryptoKit
import Foundation
import Metal
import RadiantGeometry
import RadiantImages
import RadiantMap
import RadiantTestSupport
import Testing
import simd

@testable import RadiantRenderer

@Suite("Drawing", .tags(.gpu))
@MainActor
struct DrawingTests {
    /// A viewer at the origin who looks along x.
    private let camera = PerspectiveCamera()

    /// A wall in front of the viewer, from the left edge of the view to the right.
    private let wall = SceneSamples.box([64, -256, -256], [80, 256, 256], texture: "wall")

    @Test("An empty map shows the background")
    func empty() async throws {
        let scene = try await SampleScene([])
        let pixels = try scene.draw(.solid(camera, .textured))
        let theme = ViewTheme.standard.background * 255
        let color = SIMD3<Float>(scene.color(pixels, 64, 64))
        #expect(abs(color - theme).max() <= 1)
    }

    @Test("A wall shows its texture, in the brightness of its direction")
    func texture() async throws {
        let scene = try await SampleScene([wall], images: ["wall": SceneSamples.plain([200, 100, 50, 255])])
        let pixels = try scene.draw(.solid(camera, .textured))
        #expect(scene.color(pixels, 64, 64) == [160, 80, 40])
        #expect(scene.color(pixels, 2, 120) == [160, 80, 40])
    }

    @Test("A texture lies the right way round")
    func orientation() async throws {
        // On a face that looks along x, the texture's columns run along the map's y axis, so its left half covers y from
        // 0 to 32 and its right half from 32 to 64. The viewer, who looks along x, has larger y to the left.
        let picture = SceneSamples.halves([255, 0, 0, 255], [0, 0, 255, 255])
        let scene = try await SampleScene([wall], images: ["wall": picture])
        let pixels = try scene.draw(.solid(camera, .textured))
        let (near, far) = (scene.color(pixels, 48, 64), scene.color(pixels, 16, 64))
        #expect(near.x > 190 && near.z < 10)
        #expect(far.z > 190 && far.x < 10)
    }

    @Test("What is nearer hides what is behind it")
    func depth() async throws {
        let near = SceneSamples.box([32, -8, -8], [40, 8, 8], texture: "near")
        let scene = try await SampleScene(
            [near, wall],
            images: ["near": SceneSamples.plain([0, 250, 0, 255]), "wall": SceneSamples.plain([250, 0, 0, 255])])
        let pixels = try scene.draw(.solid(camera, .textured))
        #expect(scene.color(pixels, 64, 64) == [0, 200, 0])
        #expect(scene.color(pixels, 4, 64) == [200, 0, 0])
    }

    @Test("Holes and see-through faces show what is behind them, whatever the order")
    func seeThrough() async throws {
        let holes = SceneSamples.box([32, -256, -256], [33, 256, 256], texture: "holes")
        let glass = SceneSamples.box([48, -256, -256], [49, 256, 256], texture: "glass")
        let images = [
            "holes": SceneSamples.plain([0, 0, 255, 0]), "glass": SceneSamples.plain([0, 250, 0, 255]),
            "wall": SceneSamples.plain([250, 0, 0, 255]),
        ]
        let kinds: [String: MaterialKind] = ["holes": .cutOut, "glass": .blended]
        for order in [[holes, glass, wall], [wall, glass, holes], [glass, wall, holes]] {
            let scene = try await SampleScene(order, images: images, kinds: kinds, textureOpacity: 0.5)
            let pixels = try scene.draw(.solid(camera, .textured))
            let color = scene.color(pixels, 64, 64)
            #expect(abs(color.x - 100) <= 2 && abs(color.y - 100) <= 2 && color.z == 0, "\(color)")
        }
    }

    @Test("A view can leave out what only helps to build")
    func helpers() async throws {
        let trigger = SceneSamples.box([32, -256, -256], [33, 256, 256], texture: "trigger")
        let images = [
            "trigger": SceneSamples.plain([0, 250, 0, 255]), "wall": SceneSamples.plain([250, 0, 0, 255]),
        ]
        let scene = try await SampleScene([trigger, wall], images: images, kinds: ["trigger": .helper])
        #expect(scene.color(try scene.draw(.solid(camera, .textured)), 64, 64) == [0, 200, 0])
        var view = ViewDescription(content: .solid(camera, .textured), origin: .zero, size: [128, 128])
        view.showsHelpers = false
        try scene.renderer.draw([view], theme: .standard, pixelsPerPoint: 1)
        try scene.renderer.finish()
        #expect(scene.color(scene.surface.pixels, 64, 64) == [200, 0, 0])
    }

    @Test("A hidden object isn't drawn, and a selected one is tinted")
    func states() async throws {
        let scene = try await SampleScene([wall], images: ["wall": SceneSamples.plain([200, 100, 50, 255])])
        let slot = try #require(scene.update.slots.values.first)
        scene.renderer.states[slot] = ObjectState(flags: .selected)
        let selected = try scene.draw(.solid(camera, .textured))
        #expect(scene.color(selected, 64, 64).x > 170)
        scene.renderer.states[slot] = ObjectState(flags: .hidden)
        let hidden = try scene.draw(.solid(camera, .textured))
        #expect(scene.color(hidden, 64, 64).x < 40)
    }

    @Test("A marked face is tinted where nothing hides it, and outlined in a flat view")
    func markedFaces() async throws {
        let near = SceneSamples.box([32, -8, -8], [40, 8, 8], texture: "near")
        let plain = SceneSamples.plain([200, 100, 50, 255])
        let scene = try await SampleScene([near, wall], images: ["near": plain, "wall": plain])
        let before = try scene.draw(.solid(camera, .textured))
        // The side of the wall that the viewer sees, a part of which is behind the other brush.
        scene.renderer.markedFaces = [[[64, -256, -256], [64, -256, 256], [64, 256, 256], [64, 256, -256]]]
        let after = try scene.draw(.solid(camera, .textured))
        #expect(scene.color(after, 4, 100) != scene.color(before, 4, 100))
        #expect(scene.color(after, 64, 64) == scene.color(before, 64, 64))
        let flat = ViewDescription.Content.flat(FlatCamera(center: .zero, scale: 0.5), .top, gridStep: 16)
        let marked = try scene.draw(flat)
        scene.renderer.markedFaces = []
        #expect(try scene.draw(flat) != marked)
        #expect(try scene.draw(.solid(camera, .textured)) == before)
    }

    @Test("A guide keeps its own colour and strength, behind a wall too, and beside marks and links")
    func guides() async throws {
        let scene = try await SampleScene([wall], images: ["wall": SceneSamples.plain([0, 0, 0, 255])])
        scene.renderer.links = [.init(from: [200, 40, 40], to: [200, 60, 40])]
        let content = ViewDescription.Content.solid(camera, .textured)
        /// The reddest place near the middle, with a line from left to right.
        func red(_ strength: Float, x: Double) throws -> Int {
            scene.renderer.guides = [
                SceneGuide(paths: [[[x, -90, 30], [x, 90, 30]]], color: [0, 1, 0]),
                SceneGuide(paths: [[[x, -20, 0], [x, 20, 0]]], color: [1, 0, 0], strength: strength),
            ]
            let pixels = try scene.draw(content)
            let colors = (60..<68).map { scene.color(pixels, 64, $0) }
            #expect(colors.allSatisfy { $0.y < 30 && $0.z < 30 }, "Only red is there")
            return colors.map(\.x).max() ?? 0
        }
        let (strong, faint, behind) = (try red(1, x: 40), try red(0.4, x: 40), try red(1, x: 200))
        #expect(strong > 240)
        #expect(faint > 60 && faint < strong - 60)
        #expect(behind > 40 && behind < strong - 60)
    }

    @Test("A guide stays as it is while links and the number of objects change")
    func keptGuides() async throws {
        let scene = try await SampleScene([wall], images: ["wall": SceneSamples.plain([0, 0, 0, 255])])
        let content = ViewDescription.Content.solid(camera, .textured)
        let empty = try scene.draw(content)
        scene.renderer.guides = [SceneGuide(paths: [[[40, -20, 0], [40, 20, 0]]], color: [1, 0, 0])]
        let drawn = try scene.draw(content)
        #expect(drawn != empty)
        scene.renderer.links = [.init(from: [200, 40, 40], to: [200, 60, 40])]
        scene.renderer.links = []
        #expect(try scene.draw(content) == drawn)
        scene.renderer.states.append(ObjectState())
        #expect(try scene.draw(content) == drawn)
    }

    @Test("A closed guide goes back to its first point")
    func closedGuide() {
        let triangle: [SIMD3<Double>] = [[0, 0, 0], [8, 0, 0], [0, 8, 0]]
        #expect(SceneGuide(paths: [triangle], isClosed: true, color: .one).lines(object: 3).count == 3)
        #expect(SceneGuide(paths: [triangle], color: .one).lines(object: 3).count == 2)
        #expect(SceneGuide(paths: [[], [.zero]], isClosed: true, color: .one).lines(object: 3).isEmpty)
    }

    @Test("A link is a line with an arrow, over what is in front of it too")
    func links() async throws {
        let scene = try await SampleScene([wall], images: ["wall": SceneSamples.plain([200, 100, 50, 255])])
        let flat = ViewDescription.Content.flat(FlatCamera(), .top, gridStep: 8)
        let views = [flat, .solid(camera, .textured)]
        let before = try views.map { try scene.draw($0) }
        // Behind the wall that the viewer sees.
        scene.renderer.links = [.init(from: [200, -40, 0], to: [200, 40, 0])]
        #expect(try scene.draw(views[1]) != before[1])
        scene.renderer.links = [.init(from: [-40, 0, 0], to: [40, 0, 0])]
        let line = try scene.draw(flat)
        #expect(line != before[0])
        scene.renderer.links = [.init(from: [40, 0, 0], to: [-40, 0, 0])]
        #expect(try scene.draw(flat) != line, "The arrow shows the direction")
        scene.renderer.links = []
        #expect(try zip(views, before).allSatisfy { try scene.draw($0) == $1 })
    }

    @Test("A flat view shows a brush's outline in its place, with the right axes")
    func flat() async throws {
        let box = SceneSamples.box([-32, -16, 0], [32, 16, 8], texture: "box")
        let scene = try await SampleScene([box])
        let theme = ViewTheme(
            background: .zero, grid: .zero, gridStrength: 0, line: .one, accent: SIMD3(1, 0, 0))
        let top = try scene.draw(.flat(FlatCamera(), .top, gridStep: 8), theme: theme)
        // At one pixel for each unit the outline runs from 32 to 96 across and from 48 to 80 down.
        #expect(scene.color(top, 32, 64).x > 60 || scene.color(top, 31, 64).x > 60)
        #expect(scene.color(top, 64, 48).x > 60 || scene.color(top, 64, 47).x > 60)
        #expect(scene.color(top, 64, 64) == .zero)
        #expect(scene.color(top, 20, 64) == .zero)
        let front = try scene.draw(.flat(FlatCamera(), .front, gridStep: 8), theme: theme)
        #expect(scene.color(front, 64, 56).x > 60 || scene.color(front, 64, 55).x > 60)
        #expect(scene.color(front, 64, 48) == .zero)
    }

    @Test("Views side by side keep to their places")
    func views() async throws {
        let scene = try await SampleScene([wall], images: ["wall": SceneSamples.plain([250, 0, 0, 255])])
        let half = SIMD2<Double>(64, 128)
        let away = PerspectiveCamera(yaw: 180)
        try scene.renderer.draw(
            [
                ViewDescription(content: .solid(camera, .textured), origin: [0, 0], size: half),
                ViewDescription(content: .solid(away, .textured), origin: [64, 0], size: half),
            ], theme: .standard, pixelsPerPoint: 1)
        try scene.renderer.finish()
        let pixels = scene.surface.pixels
        #expect(scene.color(pixels, 60, 64).x == 200)
        #expect(scene.color(pixels, 68, 64).x < 40)
    }

    @Test("A small map draws to the same picture every time", arguments: FaceStyle.allCases)
    func hashes(style: FaceStyle) async throws {
        let near = SceneSamples.box([32, -20, -8], [40, 4, 8], texture: "near")
        let glass = SceneSamples.box([24, 0, -16], [26, 24, 16], texture: "glass")
        let images = [
            "wall": SceneSamples.halves([200, 100, 50, 255], [20, 40, 220, 255]),
            "near": SceneSamples.plain([0, 250, 0, 255]), "glass": SceneSamples.plain([255, 255, 255, 128]),
        ]
        var hashes: Set<String> = []
        for _ in 0..<4 {
            let scene = try await SampleScene([wall, near, glass], images: images, kinds: ["glass": .blended])
            for _ in 0..<4 {
                let pixels = try scene.draw(.solid(camera, style))
                hashes.insert(SHA256.hash(data: Data(pixels)).description)
            }
        }
        #expect(hashes.count == 1)
        // Another GPU or version of macOS may draw an edge a shade lighter. After an update of either, look at the pictures
        // before the new hashes are kept.
        let system = ProcessInfo.processInfo.operatingSystemVersion
        guard try ViewportRenderer.makeDevice().name == "Apple M4 Pro", system.majorVersion == 27,
            system.minorVersion == 3
        else { return }
        let known: [FaceStyle: String] = [
            .textured: "1e03ae7022128f59154fccc1e22846c6b6c438c7ea0281131c216986d4fe8d74",
            .flat: "32749171b5a579c5ab73a598745c179e01fe2c3cf06ebeb4bb3921ab4390a5fa",
            .wireframe: "abdfea01e0dc50f6966dfc5b27369996c52fddc068feb8d5a064d660af723b49",
        ]
        #expect(hashes.first == known[style].map { "SHA256 digest: \($0)" })
    }

    @Test("After edits, a frame equals that of a renderer that starts anew")
    func edits() async throws {
        let images = ["wall": SceneSamples.plain([200, 100, 50, 255]), "near": SceneSamples.plain([0, 250, 0, 255])]
        let scene = try await SampleScene([wall], images: images)
        for index in 0..<12 {
            let offset = Double(index) * 4
            let box = SceneSamples.box([32, offset - 24, -8], [40, offset - 21, 8], texture: "wall")
            try scene.add(box)
            try await scene.follow()
            // Six walls of four corners: nothing but the new box goes to the GPU.
            #expect(scene.update.vertices.patches.reduce(0) { $0 + $1.elements.count } == 24)
            _ = try scene.draw(.solid(camera, .textured))
        }
        let brushes = scene.primitives.map(\.id)
        try scene.document.remove(Set(brushes[2..<6]))
        try await scene.follow()
        let edited = try scene.draw(.solid(camera, .textured))
        let fresh = try await SampleScene(scene.primitives, images: images)
        #expect(try edited == fresh.draw(.solid(camera, .textured)))
    }

    @Test("An entity's box is faint inside and solid along its edges, and its lines have its colour in a flat view")
    func entities() async throws {
        let scene = try await SampleScene([])
        scene.looks = { entity in
            entity.className == "node"
                ? EntityLook(box: MapBox(minimum: [32, -16, -16], maximum: [64, 16, 16])) : EntityLook(box: .empty)
        }
        let id = try scene.document.addEntity(MapDocument.Entity(pairs: [.init(key: "classname", value: "node")]))
        try await scene.follow()
        let slot = try #require(scene.update.slots[id])
        scene.renderer.states[slot] = ObjectState(color: SIMD3(0, 1, 0))
        let pixels = try scene.draw(.solid(camera, .textured))
        // The near side reaches from 32 to 96 across and from 21 to 107 down.
        let row = (0..<128).map { scene.color(pixels, $0, 60) }
        let background = SIMD3<Float>(ViewTheme.standard.background * 255)
        #expect(abs(SIMD3<Float>(row[8]) - background).max() <= 1)
        let edge = row.map(\.y).max() ?? 0
        #expect(edge > 150)
        #expect(row[64].y > Int(background.y) + 5 && row[64].y < edge / 2, "\(row[64]) and \(edge)")
        let flat = try scene.draw(.flat(FlatCamera(center: [48, 0]), .top, gridStep: 8))
        #expect((46...50).contains { scene.color(flat, $0, 64).y > scene.color(flat, $0, 64).x + 40 })
    }

    @Test("The grid can be left out")
    func grid() async throws {
        let scene = try await SampleScene([])
        var view = ViewDescription(content: .flat(FlatCamera(), .top, gridStep: 16), origin: .zero, size: [128, 128])
        func shades() throws -> Int {
            try scene.renderer.draw([view], theme: .standard, pixelsPerPoint: 1)
            try scene.renderer.finish()
            let pixels = scene.surface.pixels
            return Set((0..<128).map { scene.color(pixels, $0, 30) }).count
        }
        #expect(try shades() > 1)
        view.showsGrid = false
        #expect(try shades() == 1)
    }

    @Test("The floor of a 3D view can have a grid, which ends at the horizon and is hidden by what is in front of it")
    func floorGrid() async throws {
        let scene = try await SampleScene([SceneSamples.box([64, -16, -8], [80, 16, 64], texture: "wall")])
        let content = ViewDescription.Content.solid(PerspectiveCamera(position: [0, 0, 32]), .textured)
        var view = ViewDescription(content: content, origin: .zero, size: [128, 128])
        func pixels() throws -> [UInt8] {
            try scene.renderer.draw([view], theme: .standard, pixelsPerPoint: 1)
            try scene.renderer.finish()
            return scene.surface.pixels
        }
        let plain = try pixels()
        view.floorGridStep = 16
        let floor = try pixels()
        func differs(_ rows: Range<Int>, _ columns: Range<Int>) -> Bool {
            rows.contains { y in columns.contains { scene.color(plain, $0, y) != scene.color(floor, $0, y) } }
        }
        #expect(differs(90..<128, 0..<128))
        #expect(!differs(0..<63, 0..<128), "Nothing is above the horizon")
        #expect(!differs(50..<80, 58..<70), "The box hides what is behind it")
    }

    @Test("A picture shows the same as the window, whose next frame is as it was")
    func picture() async throws {
        let scene = try await SampleScene([wall], images: ["wall": SceneSamples.plain([200, 100, 50, 255])])
        let before = try scene.draw(.solid(camera, .textured))
        let picture = try scene.renderer.picture(of: .solid(camera, .textured), size: [64, 48], theme: .standard)
        #expect(picture.width == 64 && picture.height == 48)
        #expect(Array(picture.pixels[0..<4]) == [160, 80, 40, 255])
        #expect(try scene.draw(.solid(camera, .textured)) == before)
    }

    @Test("A point's place in the 3D view is on the line that a click there follows")
    func place() throws {
        let camera = PerspectiveCamera(position: [10, 20, 30], yaw: 30, pitch: -20)
        let point = MapPoint(200, 90, -10)
        let place = try #require(camera.place(of: point, aspect: 1.5))
        let ray = try #require(camera.ray(through: place, aspect: 1.5))
        let distance = simd_length(simd_cross(simd_normalize(ray.direction), point - ray.origin))
        #expect(distance < 1e-9)
        #expect(camera.place(of: [-200, 20, 30], aspect: 1.5) == nil)
    }
}
