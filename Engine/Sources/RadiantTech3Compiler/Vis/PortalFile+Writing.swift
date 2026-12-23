// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: WriteFloat, WritePortalFile, WritePortalFile_r and WriteFaceFile_r, id's q3map/prtfile.c

extension PortalFile {
    /// The file as the BSP stage writes it (`WritePortalFile`): the header, a line for each portal, then a line
    /// for each face, every number followed by a space.
    public var text: String {
        var text = "\(Self.magic)\n\(clusterCount)\n\(portals.count)\n\(faces.count)\n"
        for portal in portals {
            text += "\(portal.points.count) \(portal.frontCluster) \(portal.backCluster) \(portal.isHint ? 1 : 0) "
            text += Self.text(of: portal.points) + "\n"
        }
        for face in faces {
            text += "\(face.points.count) \(face.cluster) " + Self.text(of: face.points) + "\n"
        }
        return text
    }

    /// Returns points as `(x y z ) ` groups.
    ///
    /// - Parameter points: The points.
    /// - Returns: The text.
    private static func text(of points: [SIMD3<Float>]) -> String {
        points.map { "(\(number($0.x))\(number($0.y))\(number($0.z))) " }.joined()
    }

    /// Returns a coordinate as `WriteFloat` prints it: a whole number when within 0.001 of one, else `%f`, then
    /// a space.
    ///
    /// - Parameter value: The coordinate.
    /// - Returns: The text.
    static func number(_ value: Float) -> String {
        let rounded = (Double(value) + 0.5).rounded(.down)  // Q_rint
        if abs(Double(value) - rounded) < 0.001 { return "\(Int(rounded)) " }
        return fixed(value) + " "
    }

    /// Returns a coordinate as `%f` prints it: six decimals, rounded half to even.
    ///
    /// A float's 24-bit significand times 10⁶ (2⁶ × 15,625) fits a double exactly, so the rounding is of the
    /// exact value, as `printf`'s is.
    ///
    /// - Parameter value: The coordinate.
    /// - Returns: The text, without a trailing space.
    static func fixed(_ value: Float) -> String {
        let scaled = (Double(value.magnitude) * 1_000_000).rounded(.toNearestOrEven)
        let whole = Int64(scaled) / 1_000_000
        let fraction = String(Int64(scaled) % 1_000_000)
        let sign = value.sign == .minus ? "-" : ""
        return "\(sign)\(whole)." + String(repeating: "0", count: 6 - fraction.count) + fraction
    }
}
