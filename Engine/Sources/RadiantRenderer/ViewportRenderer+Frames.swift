// SPDX-License-Identifier: GPL-2.0-or-later
import Metal
import QuartzCore

extension ViewportRenderer {
    /// Takes the next slot, once the GPU has finished the frame it held, and writes what is waiting for it.
    ///
    /// - Returns: The slot's position.
    /// - Throws: ``RendererError`` when the GPU has stopped or reported an error, or there is no memory.
    func beginFrame() throws(RendererError) -> Int {
        try log.check()
        let index = Int((frame + 1) % UInt64(Self.slotCount))
        if finished.signaledValue < slots[index].frame {
            log.record { $0.waits += 1 }
            guard finished.wait(untilSignaledValue: slots[index].frame, timeoutMS: Self.patience) else {
                throw RendererError("The GPU has stopped")
            }
        }
        try slots[index].write(device: device, residency: residency)
        if hasNewTextures { residency.commit() }
        hasNewTextures = false
        frame += 1
        slots[index].frame = frame
        return index
    }

    /// Commits a frame and shows it.
    ///
    /// - Parameters:
    ///   - commandBuffer: The frame's commands.
    ///   - drawable: What shows it, or `nil` for a surface in memory.
    func commit(_ commandBuffer: any MTL4CommandBuffer, drawable: (any CAMetalDrawable)?) {
        let options = MTL4CommitOptions()
        options.addFeedbackHandler { [log] feedback in
            if let error = feedback.error { log.record(error: error.localizedDescription) }
            let time = feedback.gpuEndTime - feedback.gpuStartTime
            log.record { $0.gpu.append(time) }
        }
        if let drawable {
            queue.waitForDrawable(drawable)
            queue.commit([commandBuffer], options: options)
            queue.signalDrawable(drawable)
            drawable.addPresentedHandler { [log] drawable in
                let time = drawable.presentedTime
                log.record { times in
                    times.shownCount += 1
                    times.shown.append(time)
                }
            }
            drawable.present()
        } else {
            queue.commit([commandBuffer], options: options)
        }
        queue.signalEvent(finished, value: frame)
    }
}
