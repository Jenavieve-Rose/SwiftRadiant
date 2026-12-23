// SPDX-License-Identifier: GPL-2.0-or-later

extension MapDocument {
    /// Something an entity owns that has a shape.
    ///
    /// The cases are kept indirectly, so that a list of them is small and cheap to copy.
    public indirect enum Primitive: Identifiable, Sendable {
        /// A convex solid.
        case brush(Brush)

        /// A curved surface.
        case patch(Patch)

        /// A block that SwiftRadiant can't edit, such as terrain. It is saved as it was.
        case unknown(UnknownBlock)

        /// The primitive's name while the map is open.
        public internal(set) var id: ObjectID {
            get {
                switch self {
                case .brush(let brush): brush.id
                case .patch(let patch): patch.id
                case .unknown(let block): block.id
                }
            }
            set {
                switch self {
                case .brush(var brush):
                    brush.id = newValue
                    self = .brush(brush)
                case .patch(var patch):
                    patch.id = newValue
                    self = .patch(patch)
                case .unknown(var block):
                    block.id = newValue
                    self = .unknown(block)
                }
            }
        }
    }

    /// A convex solid, given by the planes of its faces.
    public struct Brush: Identifiable, Sendable {
        /// The brush's name while the map is open.
        public internal(set) var id = ObjectID.none

        /// The faces in file order.
        public var faces: [Face]

        /// The opening brace's text, with `brushDef` and its brace in that format, or `nil` for a new brush.
        var opening: MapText?

        /// The closing brace's text, or `nil` for a new brush.
        var closing: MapText?

        /// Creates a brush that isn't in a map yet.
        ///
        /// - Parameter faces: The faces.
        public init(faces: [Face]) {
            self.faces = faces
        }
    }

    /// One face of a brush.
    ///
    /// A change to any property makes the face's line in the file be written again. The words that didn't change
    /// keep their spelling.
    public struct Face: Equatable, Sendable {
        /// Three points on the face's plane.
        public var points: MapPlanePoints { didSet { if points != oldValue { state.invalidate() } } }

        /// The texture's name, as the editor wrote it.
        public var texture: String { didSet { if texture != oldValue { state.invalidate() } } }

        /// How the texture lies on the face.
        public var projection: MapFaceProjection {
            didSet {
                guard projection != oldValue else { return }
                state.invalidate()
                hasNewProjection = true
                // QuArK's comment says that the points place the texture, which the new numbers now do.
                state.replaceText { text in
                    text.isQuArKPlaced ? MapText(text, keepsLead: true, keepsTrail: false) : text
                }
            }
        }

        /// The contents, the surface flags and the value, or `nil` when the line has none.
        public var flags: MapSurfaceFlags? { didSet { if flags != oldValue { state.invalidate() } } }

        /// Ritual's settings for the face, in the order written.
        public var settings: [MapSurfaceSetting] { didSet { if settings != oldValue { state.invalidate() } } }

        /// The words at the end of the line that SwiftRadiant doesn't know, which are kept.
        public internal(set) var unknownWords: [String] = []

        /// The line's text.
        var state = MapTextState.new

        /// A Boolean value that indicates whether ``projection`` isn't the file's.
        var hasNewProjection = false

        /// Creates a face that isn't in a map yet.
        ///
        /// - Parameters:
        ///   - points: Three points on the face's plane.
        ///   - texture: The texture's name.
        ///   - projection: How the texture lies.
        ///   - flags: The contents, surface flags and value, if the line has them.
        ///   - settings: Ritual's settings.
        public init(
            points: MapPlanePoints, texture: String, projection: MapFaceProjection, flags: MapSurfaceFlags? = nil,
            settings: [MapSurfaceSetting] = []
        ) {
            self.points = points
            self.texture = texture
            self.projection = projection
            self.flags = flags
            self.settings = settings
        }

        /// Returns `true` if two faces mean the same, however they are written; otherwise, `false`.
        ///
        /// - Parameters:
        ///   - first: A face.
        ///   - second: Another face.
        /// - Returns: `true` if they are equal.
        public static func == (first: Face, second: Face) -> Bool {
            first.points == second.points && first.texture == second.texture && first.projection == second.projection
                && first.flags == second.flags && first.settings == second.settings
                && first.unknownWords == second.unknownWords
        }
    }

    /// A curved surface.
    public struct Patch: Identifiable, Sendable {
        /// The patch's name while the map is open.
        public internal(set) var id = ObjectID.none

        /// The texture, the grid of control points and the flags.
        public var shape: MapPatch { didSet { if shape != oldValue { state.invalidate() } } }

        /// The words in the header that SwiftRadiant doesn't know, which are kept.
        public internal(set) var unknownWords: [String] = []

        /// The patch's text.
        var state = MapTextState.new

        /// Creates a patch that isn't in a map yet.
        ///
        /// - Parameter shape: The texture, the grid and the flags.
        public init(shape: MapPatch) {
            self.shape = shape
        }
    }

    /// A block that SwiftRadiant can't edit and saves as it was.
    public struct UnknownBlock: Identifiable, Sendable {
        /// The block's name while the map is open.
        public internal(set) var id: ObjectID

        /// The word that says what the block is, such as `terrainDef`.
        public let keyword: String

        /// The block's text.
        var text: MapText
    }
}
