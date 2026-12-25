import XCTest
@testable import KApp

/// The app's copy of the shared map style: it reads, it matches the original and it falls back.
/// The same cases as Kotlin's `MapStyleTest` and `FloorIconsTest`.
final class MapStyleTests: XCTestCase {

    private let style = MapStyle.bundled
    private let categories = ["TEACHING", "PUBLIC_SERVICE", "OFFICE", "SOCIAL", "FACILITIES", "CIRCULATION", "OTHER"]

    func testTheCopyIsTheSharedStyleByteForByte() throws {
        let shared = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/design/map-style.json")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: shared.path), "docs/design/map-style.json is not here")
        XCTAssertEqual(try Data(contentsOf: shared), try Data(contentsOf: MapStyle.bundledURL))
    }

    func testTheLayersGoFromTheFloorUpToTheSelection() {
        XCTAssertEqual(style.layers, ["floor", "spaces", "corridors", "doors", "outline", "icons", "labels", "selection"])
    }

    func testEveryCategoryAndEveryColourInTheStyleIsAColour() {
        XCTAssertEqual(Set(style.categories.keys), Set(categories))
        for dark in [false, true] {
            var colours = categories.map { style.categoryColor($0, dark: dark) }
            colours += [
                style.floor.pick(dark: dark).fill, style.floor.pick(dark: dark).background, style.outline.color(dark: dark),
                style.spaces.stroke(dark: dark), style.doors.color(dark: dark), style.corridors.color(dark: dark),
                style.labels.colors(dark: dark).color, style.labels.colors(dark: dark).halo,
                style.icons.colors(dark: dark).fill, style.icons.colors(dark: dark).glyph,
                style.selection.colors(dark: dark).stroke,
            ]
            colours.forEach { XCTAssertNotNil(rgb(of: $0), $0) }
        }
    }

    func testACategoryTheClientDoesNotKnowOrNoneIsDrawnAsOther() {
        let other = style.categoryColor("OTHER", dark: false)
        XCTAssertEqual(style.categoryColor("ROOFTOP_GARDEN", dark: false), other)
        XCTAssertEqual(style.categoryColor(nil, dark: false), other)
        XCTAssertEqual(style.categoryColor(nil, dark: true), style.categoryColor("OTHER", dark: true))
    }

    func testLightAndDarkAreDifferentColours() {
        XCTAssertNotEqual(style.categoryColor("TEACHING", dark: false), style.categoryColor("TEACHING", dark: true))
    }

    func testLabelsRankTypesWithAnIconFirstThenByCategoryUnknownOnesAsOther() {
        func space(_ type: String, _ category: String?) -> FloorSpace { FloorSpace(code: "x", name: "x", typeCode: type, category: category) }
        let ranks = [space("ELEVATOR", "CIRCULATION"), space("CLASSROOM", "TEACHING"), space("OFFICE", "OFFICE"), space("ROOFTOP", "ROOFTOP_GARDEN")]
            .map(style.labelRank)
        XCTAssertEqual(ranks, ranks.sorted())
        XCTAssertEqual(style.labelRank(space("X", "OTHER")), style.labelRank(space("ROOFTOP", "ROOFTOP_GARDEN")))
    }

    func testRgbReadsHashRRGGBBAndRefusesAnythingElse() {
        XCTAssertEqual(rgb(of: "#D51A65"), 0xD51A65)
        XCTAssertNil(rgb(of: "#FFF"))
        XCTAssertNil(rgb(of: "pink"))
    }

    // MARK: Icons

    func testEveryIconInTypeIconsIsASymbolThisIOSHas() {
        for (type, icon) in style.typeIcons {
            XCTAssertNotNil(FloorIcons.symbol(for: type, in: style), "\(type) \(icon.sfSymbol)")
        }
        XCTAssertEqual(Set(FloorIcons.forTypes(style).keys), Set(style.typeIcons.keys))
    }

    func testATypeWithNoIconOrASymbolThisIOSDoesNotHaveDrawsNothing() throws {
        XCTAssertNil(FloorIcons.symbol(for: "LAUNCH_PAD", in: style))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: MapStyle.bundledURL)) as? [String: Any])
        json["typeIcons"] = ["LAUNCH_PAD": ["material": "rocket_launch", "sfSymbol": "no.such.symbol.here"]]
        let odd = try MapStyle.decode(JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(FloorIcons.symbol(for: "LAUNCH_PAD", in: odd))
        XCTAssertTrue(FloorIcons.forTypes(odd)["LAUNCH_PAD"] == nil)
    }
}
