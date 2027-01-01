import SwiftUI
import UIKit
import XCTest
@testable import KApp

final class KFontTests: XCTestCase {

    /// A face that is not in the bundle, or under another name, would fall back to Apple's without a word.
    func testEveryFaceIsInTheBundleUnderTheNameAskedFor() {
        KFont.register()
        guard let family = KFont.family else { return }
        for face in KFont.faces {
            XCTAssertNotNil(UIFont(name: "\(family)-\(face)", size: 17), "\(family)-\(face)")
        }
    }

    func testTheLicenceShipsWithTheFont() {
        XCTAssertNotNil(Bundle.main.url(forResource: "Outfit-OFL", withExtension: "txt"))
    }

    func testEachWeightHasItsFace() {
        XCTAssertEqual(KFont.face(.regular), "Regular")
        XCTAssertEqual(KFont.face(.medium), "Medium")
        XCTAssertEqual(KFont.face(.semibold), "SemiBold")
        XCTAssertEqual(KFont.face(.heavy), "Bold")
    }
}
