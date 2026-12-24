// SPDX-License-Identifier: GPL-2.0-or-later
import AVFAudio
import Foundation
import RadiantFileSystem
import RadiantFoundation
import RadiantGames
import UniformTypeIdentifiers

/// The bytes of a game's sound, as the system can play them.
///
/// Most of Ritual's `.mp3` files are WAV files with MP3 data in them. The system can't open the short ones, but plays
/// the data alone.
///
/// ```swift
/// let player = try SoundFile(named: "world/wind.wav", in: files).player()
/// ```
struct SoundFile: Sendable {
    /// Why there is no sound.
    enum Problem: Error {
        /// The game has no such file.
        case missing
    }

    /// The number by which a WAV file says that its data is MP3.
    private static let mp3Format: UInt16 = 0x55

    /// The WAV file, or the MP3 data.
    private let bytes: [UInt8]

    /// Whether ``bytes`` is MP3 data.
    private let isMP3: Bool

    /// Reads a sound.
    ///
    /// - Parameters:
    ///   - name: The sound's name, without the folder of all sounds.
    ///   - files: The game's files.
    /// - Throws: ``Problem/missing``, or a `MalformedDataError` for a file that can't be read.
    init(named name: String, in files: GameFiles) throws {
        guard let whole = try files.contents(of: SoundSource.folder + name) else { throw Problem.missing }
        guard whole.starts(with: "RIFF".utf8) else {
            (bytes, isMP3) = (whole, name.hasSuffix(".mp3"))
            return
        }
        let inner = try Self.mp3(inWAV: whole, file: name)
        (bytes, isMP3) = (inner ?? whole, inner != nil)
    }

    /// Returns the sound, ready to play.
    ///
    /// Only the main actor does this: the system's list of file types isn't safe to use from several threads at once.
    ///
    /// - Returns: The player.
    /// - Throws: The system's error for a file that it can't play.
    @MainActor
    func player() throws -> AVAudioPlayer {
        try AVAudioPlayer(data: Data(bytes), fileTypeHint: isMP3 ? UTType.mp3.identifier : nil)
    }

    /// Returns the MP3 data in a WAV file.
    ///
    /// - Parameters:
    ///   - bytes: The WAV file.
    ///   - file: Its name, for errors.
    /// - Returns: The data, or `nil` when it is of another kind.
    /// - Throws: `MalformedDataError` when the file ends too early.
    private static func mp3(inWAV bytes: [UInt8], file: String) throws(MalformedDataError) -> [UInt8]? {
        var reader = BinaryReader(bytes, file: file)
        try reader.skip(12)
        var isMP3 = false
        while true {
            let name = try reader.read(UInt32.self)
            let size = Int(try reader.read(UInt32.self))
            switch name {
            case 0x2074_6D66:  // "fmt "
                isMP3 = try reader.read(UInt16.self) == mp3Format
                guard isMP3, size >= 2 else { return nil }
                try reader.skip(size - 2 + size & 1)
            case 0x6174_6164:  // "data"
                return isMP3 ? try reader.readBytes(size) : nil
            default: try reader.skip(size + size & 1)
            }
        }
    }
}
