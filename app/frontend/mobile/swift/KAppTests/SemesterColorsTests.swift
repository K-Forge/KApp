import XCTest
@testable import KApp

/// The cases of the Kotlin client's `SemesterColorsTest`.
final class SemesterColorsTests: XCTestCase {
    func testTheTextOnEverySemesterColourHas45To1OrMoreInLightAndInDark() {
        for dark in [false, true] {
            for pair in SemesterColors.all(dark: dark) {
                let ratio = contrastRatio(pair.fill, pair.onFill)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "dark=\(dark) \(String(pair.fill, radix: 16)) is \(ratio)")
            }
        }
    }

    func testAnUnknownSemesterIsTheNeutralColourAndTheEleventhRepeatsTheFirst() {
        XCTAssertEqual(SemesterColors.of(nil, dark: false), SemesterColors.neutralLight)
        XCTAssertEqual(SemesterColors.of(0, dark: true), SemesterColors.neutralDark)
        XCTAssertEqual(SemesterColors.of(1, dark: false), SemesterColors.of(SemesterColors.size + 1, dark: false))
    }

    func testNoTwoNeighbouringSemestersShareAColour() {
        for dark in [false, true] {
            for n in 1...SemesterColors.size {
                XCTAssertNotEqual(SemesterColors.of(n, dark: dark), SemesterColors.of(n + 1, dark: dark))
            }
        }
    }

    func testSemestersReadAsRomanNumerals() {
        XCTAssertEqual([1, 4, 6, 9, 10, 14, 20, 21].map(romanSemester), ["I", "IV", "VI", "IX", "X", "XIV", "XX", "21"])
    }

    func testTheSemesterColoursNeverUseTheActionPink() {
        // Pink means "you can touch this", so no semester may look like it.
        for dark in [false, true] {
            for pair in SemesterColors.all(dark: dark) {
                let r = Int((pair.fill >> 16) & 0xFF), g = Int((pair.fill >> 8) & 0xFF), b = Int(pair.fill & 0xFF)
                XCTAssertFalse(r > 200 && g < 110 && b > 120, "\(String(pair.fill, radix: 16)) reads as pink")
            }
        }
    }
}
