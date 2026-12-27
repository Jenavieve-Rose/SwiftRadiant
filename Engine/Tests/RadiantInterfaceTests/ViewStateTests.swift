// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import RadiantGeometry
import RadiantRenderer
import Testing
import simd

@testable import RadiantInterface

@Suite("Views of a window")
@MainActor
struct ViewStateTests {
    @Test(
        "Four views fill the window with a line between them",
        arguments: [CGSize(width: 1280, height: 720), CGSize(width: 1441, height: 903)])
    func arrangement(size: CGSize) {
        let frames = ViewArrangement.four.frames(in: size)
        #expect(frames.count == 4)
        #expect(frames[0].origin == .zero)
        #expect(frames[1].minX == frames[0].maxX + ViewArrangement.gap)
        #expect(frames[2].minY == frames[0].maxY + ViewArrangement.gap)
        #expect(frames[3].maxX == size.width && frames[3].maxY == size.height)
        #expect(frames[0].size.width.rounded() == frames[0].size.width)
        #expect(ViewArrangement.one.frames(in: size) == [CGRect(origin: .zero, size: size)])
    }

    @Test("A place belongs to the view under it, and one view shows the one used last")
    func places() {
        let (state, size) = (ViewState(), CGSize(width: 1000, height: 600))
        state.arrangement = .four
        #expect(state.view(at: CGPoint(x: 10, y: 10), in: size)?.index == 0)
        #expect(state.view(at: CGPoint(x: 900, y: 500), in: size)?.index == 3)
        #expect(state.view(at: CGPoint(x: 500, y: 100), in: size) == nil)
        state.active = 2
        state.arrangement = .one
        #expect(state.frames(in: size).map(\.index) == [2])
        #expect(state.descriptions(in: size).count == 1)
    }

    @Test("Looking at a box puts it in the middle of every view")
    func looking() {
        let (state, size) = (ViewState(), CGSize(width: 1000, height: 600))
        state.arrangement = .four
        let box = MapBox(minimum: [100, 200, 300], maximum: [164, 264, 364])
        state.look(at: box, in: size)
        #expect(state[.top].center == [132, 232])
        #expect(state[.front].center == [132, 332])
        #expect(state[.side].center == [232, 332])
        let way = box.center - state.camera.position
        #expect(simd_length(simd_cross(simd_normalize(way), state.camera.forward)) < 1e-9)
    }

    @Test("The grid's step stays within its limits")
    func grid() {
        let state = ViewState()
        state.changeGrid(by: 1)
        #expect(state.gridStep == 32 && state.hasSmallerGrid && state.hasLargerGrid)
        state.changeGrid(by: 100)
        #expect(state.gridStep == 256 && !state.hasLargerGrid)
        state.changeGrid(by: -100)
        #expect(state.gridStep == 1 && !state.hasSmallerGrid)
    }

    @Test("Flying covers the same way at 60 and at 120 frames a second")
    func flying() {
        func fly(rate: Int) -> SIMD3<Double> {
            var (motion, camera) = (FlyMotion(), PerspectiveCamera(yaw: 30, pitch: 10))
            motion.directions = [.forward, .right]
            for _ in 0..<rate { motion.move(&camera, seconds: 1 / Double(rate)) }
            motion.directions = []
            for _ in 0..<rate { motion.move(&camera, seconds: 1 / Double(rate)) }
            #expect(!motion.isMoving)
            return camera.position
        }
        let (slow, fast) = (fly(rate: 60), fly(rate: 120))
        #expect(simd_distance(slow, fast) < 0.1)
        #expect(abs(simd_length(fast) - FlyMotion.speed) < 1)
    }

    @Test("Opposite keys cancel out")
    func opposites() {
        var (motion, camera) = (FlyMotion(), PerspectiveCamera())
        motion.directions = [.left, .right]
        motion.move(&camera, seconds: 0.1)
        #expect(camera.position == .zero)
    }

    @Test("Standing at a place turns the viewer along a direction, straight up too")
    func standing() {
        let state = ViewState()
        state.stand(at: [8, 16, 24], facing: [0, 5, 5])
        #expect(state.camera.position == [8, 16, 24])
        #expect(abs(state.camera.yaw - 90) < 0.001 && abs(state.camera.pitch - 45) < 0.001)
        #expect(state[.top].center == [8, 16])
        state.stand(at: .zero, facing: [0, 0, 3])
        #expect(abs(state.camera.yaw - 90) < 0.001 && state.camera.pitch == 90)
        state.stand(at: .zero, facing: .zero)
        #expect(state.camera.pitch == 90, "Without a direction nothing turns")
    }
}
