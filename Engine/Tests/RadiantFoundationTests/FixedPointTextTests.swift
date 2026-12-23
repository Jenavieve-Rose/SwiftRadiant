// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@Suite("Fixed-point text")
struct FixedPointTextTests {
    // Expected texts are C's printf, which writes every digit however large the number is.
    @Test("Numbers of 2^64 and more are written in full, as %f does")
    func large() {
        #expect(
            Double(Float.greatestFiniteMagnitude).fixedPointText(fractionDigits: 6)
                == "340282346638528859811704183484516925440.000000")
        #expect(0x1p64.fixedPointText(fractionDigits: 2) == "18446744073709551616.00")
        #expect((-1e23).fixedPointText(fractionDigits: 0) == "-99999999999999991611392")
        #expect((0x1p64 - 2048).fixedPointText(fractionDigits: 6) == "18446744073709549568.000000")
    }
}
