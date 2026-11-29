import XCTest
@testable import Streepje

/// Categoriefilter op het dashboard (#38).
@MainActor
final class CategoryFilterTests: XCTestCase {

    func testTappingSelectsSwitchesAndClears() {
        XCTAssertEqual(CategoryFilter.toggled(current: nil, tapped: "dairy"), "dairy")
        XCTAssertEqual(CategoryFilter.toggled(current: "dairy", tapped: "grains"), "grains")
        XCTAssertNil(CategoryFilter.toggled(current: "dairy", tapped: "dairy"))
    }

    func testFilterShowsOnlyChosenCategory() throws {
        let store = try PantryStore(inMemory: true)
        store.addProduct(barcode: "111", name: "Melk", category: .dairy)
        store.addProduct(barcode: "222", name: "Hagelslag", category: .grains)

        XCTAssertEqual(CategoryFilter.apply(.dairy, to: store.allItems()).map(\.name), ["Melk"])
        XCTAssertEqual(CategoryFilter.apply(nil, to: store.allItems()).count, 2)
        XCTAssertTrue(CategoryFilter.apply(.canned, to: store.allItems()).isEmpty)
    }

    func testFilterSurvivesRename() {
        var renamed = CategoryDefinition.dairy
        renamed.name = "Koelkast"

        let active = CategoryFilter.active(id: "dairy", in: [renamed, .grains])

        XCTAssertEqual(active?.name, "Koelkast")
    }

    func testRemovedCategoryClearsFilter() {
        XCTAssertNil(CategoryFilter.active(id: "verwijderd", in: CategoryDefinition.builtIns))
    }
}
