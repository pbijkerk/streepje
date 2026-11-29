import XCTest
@testable import Streepje

/// Zoeken, filteren en indelen van het voorraadscherm (#44, #20).
@MainActor
final class StockOverviewTests: XCTestCase {

    private func makeItem(_ name: String,
                          category: String = "dairy",
                          quantity: Int = 2,
                          threshold: Int = 1,
                          isOpen: Bool = false) -> PantryItem {
        PantryItem(barcode: name, name: name, categoryID: category,
                   quantity: quantity, isOpen: isOpen, threshold: threshold)
    }

    func testLowItemsFirstAndEveryItemOnceInAlphabeticalOrder() {
        let items = [makeItem("yoghurt"), makeItem("Brood", quantity: 0),
                     makeItem("Appels"), makeItem("kaas", quantity: 0)]

        let sections = StockOverview.sections(items: items, filter: .all)

        XCTAssertEqual(sections.low.map(\.name), ["Brood", "kaas"])
        XCTAssertEqual(sections.others.map(\.name), ["Appels", "yoghurt"])
    }

    func testLowFilterShowsOnlyLowItems() {
        let items = [makeItem("Melk"), makeItem("Brood", quantity: 0)]

        let sections = StockOverview.sections(items: items, filter: .low)

        XCTAssertEqual(sections.low.map(\.name), ["Brood"])
        XCTAssertTrue(sections.others.isEmpty)
    }

    func testCategoryFilterAppliesToBothGroups() {
        let items = [makeItem("Melk"), makeItem("Kaas", quantity: 0),
                     makeItem("Pasta", category: "grains"),
                     makeItem("Rijst", category: "grains", quantity: 0)]

        let sections = StockOverview.sections(items: items, filter: .category("grains"))

        XCTAssertEqual(sections.low.map(\.name), ["Rijst"])
        XCTAssertEqual(sections.others.map(\.name), ["Pasta"])
    }

    func testHeldItemStaysInItsGroupUntilCleared() {
        let item = makeItem("Melk", quantity: 1)
        var hold = StockHold()

        hold.hold(item)
        item.quantity = 0
        XCTAssertEqual(StockOverview.sections(items: [item], filter: .all, hold: hold).others.count, 1)

        // Een tweede wijziging verandert de vastgehouden plaats niet.
        hold.hold(item)
        XCTAssertFalse(hold.isInLowGroup(item))

        hold.clear()
        XCTAssertEqual(StockOverview.sections(items: [item], filter: .all, hold: hold).low.count, 1)
    }

    func testHeldItemStaysVisibleInLowFilterAfterRefill() {
        let item = makeItem("Brood", quantity: 0)
        var hold = StockHold()

        hold.hold(item)
        item.quantity = 1

        XCTAssertEqual(StockOverview.sections(items: [item], filter: .low, hold: hold).low.map(\.name), ["Brood"])
    }

    func testSearchIgnoresCaseAccentsAndSpaces() {
        let items = [makeItem("Crème fraîche"), makeItem("Ijs"), makeItem("Slagroom creme")]

        XCTAssertEqual(StockOverview.search("  CREME ", in: items).map(\.name),
                       ["Crème fraîche", "Slagroom creme"])
        XCTAssertTrue(StockOverview.search("pindakaas", in: items).isEmpty)
        XCTAssertTrue(StockOverview.search("   ", in: items).isEmpty)
    }

    func testFilterTappedAgainShowsAll() {
        XCTAssertEqual(StockFilter.all.toggled(.low), .low)
        XCTAssertEqual(StockFilter.low.toggled(.low), .all)
        XCTAssertEqual(StockFilter.low.toggled(.category("dairy")), .category("dairy"))
        XCTAssertEqual(StockFilter.category("dairy").toggled(.category("dairy")), .all)
    }

    func testOnlyUsedAndSelectedCategoriesAreOffered() {
        let items = [makeItem("Melk")]

        let offered = StockOverview.filterCategories(
            CategoryDefinition.builtIns, items: items, selected: .category("snacks"))

        XCTAssertEqual(offered.map(\.id), ["dairy", "snacks"])
    }

    func testRemovedCategoryFallsBackToAll() {
        let definitions = CategoryDefinition.builtIns

        XCTAssertEqual(StockOverview.validated(.category("verwijderd"), definitions: definitions), .all)
        XCTAssertEqual(StockOverview.validated(.category("dairy"), definitions: definitions), .category("dairy"))
        XCTAssertEqual(StockOverview.validated(.low, definitions: definitions), .low)
    }

    func testSubtitleShowsStatusOrCategory() {
        func subtitle(_ item: PantryItem, onList: Bool = false) -> String {
            StockOverview.subtitle(for: item, categoryName: "Zuivel", isOnList: onList)
        }

        XCTAssertEqual(subtitle(makeItem("a")), "Zuivel")
        XCTAssertEqual(subtitle(makeItem("a"), onList: true), "Zuivel")
        XCTAssertEqual(subtitle(makeItem("a", quantity: 0)), "Op")
        XCTAssertEqual(subtitle(makeItem("a", quantity: 1, threshold: 2)), "Bijna op")
        XCTAssertEqual(subtitle(makeItem("a", quantity: 0), onList: true), "Staat op de lijst")
        XCTAssertEqual(subtitle(makeItem("a", quantity: 0, threshold: 0)), "Op")
        XCTAssertEqual(subtitle(makeItem("a", isOpen: true)), "Zuivel · Aangebroken")
    }
}
