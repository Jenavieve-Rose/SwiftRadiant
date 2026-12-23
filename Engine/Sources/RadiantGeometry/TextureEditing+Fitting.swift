// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Face_FitTexture, id's q3radiant/Brush.cpp; Select_ShiftTexture, Select_ScaleTexture and
// Select_RotateTexture, id's q3radiant/SELECT.CPP; TexMatToFakeTexCoords, id's q3radiant/brush_primit.cpp;
// Patch_FitTexturing, id's q3radiant/PMESH.CPP
public import RadiantMap

extension MapFaceProjection {
    /// Returns the placement that shows the picture a number of times on a wall, at the angle it has.
    ///
    /// id's editor takes two fixed corners of the wall for the outermost, which is wrong once a picture is turned by more
    /// than a right angle. This looks at every corner.
    ///
    /// - Parameters:
    ///   - face: The wall.
    ///   - times: How many times the picture shows across and down.
    ///   - size: The picture's width and height in pixels.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The new placement.
    public func fitted(
        to face: BrushShape.Face, times: SIMD2<Double>, pictureSize size: SIMD2<Double>, dialect: MapDialect
    ) -> MapFaceProjection {
        var new = self
        let range = range(on: face, pictureSize: size, dialect: dialect)
        for (part, number) in [TextureNumber.scaleX, .scaleY].enumerated() {
            let length = range.high[part] - range.low[part]
            guard length > 1e-9 else { continue }
            let scale = new.value(of: number, pictureSize: size) * length / (times[part] * size[part])
            new = new.setting(number, to: scale.tidied, pictureSize: size, dialect: dialect) ?? new
        }
        return new.aligned(.left, on: face, pictureSize: size, dialect: dialect)
            .aligned(.top, on: face, pictureSize: size, dialect: dialect)
    }

    /// Returns the placement that puts a side of the picture at the wall's, with the scale and the angle it has.
    ///
    /// - Parameters:
    ///   - edge: The side.
    ///   - face: The wall.
    ///   - size: The picture's width and height in pixels.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The new placement.
    public func aligned(
        _ edge: TextureEdge, on face: BrushShape.Face, pictureSize size: SIMD2<Double>, dialect: MapDialect
    ) -> MapFaceProjection {
        let (low, high) = range(on: face, pictureSize: size, dialect: dialect)
        let middle = (low + high) / 2 - size / 2
        let moves: [(TextureNumber, Double)] =
            switch edge {
            case .left: [(.shiftX, low.x)]
            case .right: [(.shiftX, high.x)]
            case .top: [(.shiftY, low.y)]
            case .bottom: [(.shiftY, high.y)]
            case .center: [(.shiftX, middle.x), (.shiftY, middle.y)]
            }
        return moves.reduce(self) { placement, move in
            let (number, place) = move
            let side = size[number.part]
            // A whole picture more or less looks the same, so the number can stay small.
            let shift = (placement.value(of: number, pictureSize: size) - place).truncatingRemainder(dividingBy: side)
            return placement.setting(
                number, to: (shift < 0 ? shift + side : shift).tidied, pictureSize: size, dialect: dialect)
                ?? placement
        }
    }

    /// Returns the placement for a picture of another size, whose pixels are as large on the wall.
    ///
    /// Only a brush primitive says something about the picture's size.
    ///
    /// - Parameters:
    ///   - old: The width and height of the picture before.
    ///   - new: Those of the new one.
    /// - Returns: The placement.
    public func changingPicture(from old: SIMD2<Double>, to new: SIMD2<Double>) -> MapFaceProjection {
        guard case .primitive(let matrix) = self else { return self }
        return .primitive(MapTextureMatrix(s: matrix.s * (old.x / new.x), t: matrix.t * (old.y / new.y)))
    }

    /// Returns the placement for another wall that has the same numbers.
    ///
    /// - Parameters:
    ///   - plane: The other wall's plane.
    ///   - size: The picture's width and height in pixels.
    /// - Returns: The placement.
    public func copied(to plane: FacePlane, pictureSize size: SIMD2<Double>) -> MapFaceProjection {
        guard case .valve(let old) = self else { return self }
        guard abs(old.vertical.cross(old.horizontal).unit?.dot(plane.normal) ?? 0) < 0.9999 else { return self }
        // Valve's axes lie in the old wall.
        let plain = Self.unturned(in: .valve, facing: plane, scale: old.scale, pictureSize: size)
        let turned = plain.setting(.angle, to: old.rotation, pictureSize: size, dialect: .everything) ?? plain
        guard case .valve(var new) = turned else { return self }
        new.shift = old.shift
        return .valve(new)
    }

    /// Returns the part of the picture that shows on a wall, in pixels.
    ///
    /// - Parameters:
    ///   - face: The wall.
    ///   - size: The picture's width and height in pixels.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The smallest and the largest place, across and down.
    private func range(
        on face: BrushShape.Face, pictureSize size: SIMD2<Double>, dialect: MapDialect
    ) -> (low: SIMD2<Double>, high: SIMD2<Double>) {
        let placement = TexturePlacement(self, on: face.plane, dialect: dialect)
        var (low, high) = (SIMD2(repeating: Double.infinity), SIMD2(repeating: -Double.infinity))
        for corner in face.corners {
            let place = placement.coordinate(at: corner, pictureSize: size) * size
            low = pointwiseMin(low, place)
            high = pointwiseMax(high, place)
        }
        return face.corners.isEmpty ? (.zero, .zero) : (low, high)
    }
}

extension MapPatch {
    /// Returns the patch with its texture a number of times across it (`Patch_FitTexturing`, `q3radiant/PMESH.CPP`).
    ///
    /// - Parameter times: How many times the picture shows along the columns and the rows.
    /// - Returns: The new patch.
    public func fitted(times: SIMD2<Double>) -> MapPatch {
        var new = self
        let last = SIMD2(Double(max(1, width - 1)), Double(max(1, height - 1)))
        for (column, points) in columns.enumerated() {
            for row in points.indices {
                new.columns[column][row].textureCoordinate = SIMD2(Double(column), Double(row)) / last * times
            }
        }
        return new
    }
}
