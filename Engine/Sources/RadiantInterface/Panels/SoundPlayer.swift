// SPDX-License-Identifier: GPL-2.0-or-later
import AVFAudio
import Foundation
import Observation
import RadiantFileSystem

/// Plays the browser's sounds, one at a time.
///
/// ```swift
/// await player.toggle("world/wind.wav", in: files)
/// if player.playing == "world/wind.wav" { showStop() }
/// ```
@MainActor
@Observable
final class SoundPlayer {
    /// The name of the sound that plays, or `nil`.
    private(set) var playing: String?

    /// The names of the sounds that turned out not to be playable.
    private(set) var broken: Set<String> = []

    /// How loud sounds are, from 0 to 1.
    @ObservationIgnored private let volume: Float

    /// The sound that plays.
    @ObservationIgnored private var player: AVAudioPlayer?

    /// The number of times that something was played or stopped, by which a file that was read too late is known.
    @ObservationIgnored private var turn = 0

    /// Waits for the end of the sound.
    @ObservationIgnored private var ending: Task<Void, Never>?

    /// Creates a player.
    ///
    /// - Parameter volume: How loud sounds are, from 0 to 1.
    init(volume: Float = 1) { self.volume = volume }

    isolated deinit { stop() }

    /// Plays a sound in place of the one that plays, or stops it when it is the same.
    ///
    /// - Parameters:
    ///   - name: The sound's name, without the folder of all sounds.
    ///   - files: The game's files.
    func toggle(_ name: String, in files: GameFiles) async {
        let wasPlaying = playing == name
        stop()
        guard !wasPlaying else { return }
        playing = name
        let started = turn
        let file = await Self.read(name, in: files)
        guard turn == started else { return }
        guard let player = try? file?.player() else {
            broken.insert(name)
            playing = nil
            return
        }
        player.volume = volume
        player.play()
        self.player = player
        ending = Task { [weak self, length = player.duration] in
            try? await Task.sleep(for: .seconds(length))
            if !Task.isCancelled { self?.stop() }
        }
    }

    /// Stops the sound that plays.
    func stop() {
        turn += 1
        ending?.cancel()
        player?.stop()
        (ending, player, playing) = (nil, nil, nil)
    }

    /// Reads a sound's file, away from the main actor.
    ///
    /// - Parameters:
    ///   - name: The sound's name.
    ///   - files: The game's files.
    /// - Returns: The sound, or `nil` when there is no such file or it can't be read.
    @concurrent
    nonisolated private static func read(_ name: String, in files: GameFiles) async -> SoundFile? {
        try? SoundFile(named: name, in: files)
    }
}
