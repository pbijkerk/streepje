import XCTest
@testable import Streepje

/// Handmatige lijstregels (#26) en de eenmalige migratie (#27).
@MainActor
final class ManualItemsAndMigrationTests: XCTestCase {

    private var directory: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!

    private var listURL: URL { directory.appendingPathComponent("lijst.json") }
    private var storeURL: URL { directory.appendingPathComponent("test.store") }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        suiteName = "streepje-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Handmatige regels

    func testDifferentManualNamesStaySeparate() {
        let list = ShoppingListStore(fileURL: listURL)

        list.add(barcode: "", name: "Melk")
        list.add(barcode: "", name: "Brood")

        XCTAssertEqual(list.items.map(\.name), ["Brood", "Melk"])
        XCTAssertEqual(list.items.map(\.quantity), [1, 1])
        XCTAssertEqual(Set(list.items.map(\.barcode)).count, 2)
        XCTAssertTrue(list.items.allSatisfy { $0.barcode.hasPrefix("manual-") })
    }

    func testSameManualNameIncrementsQuantity() {
        let list = ShoppingListStore(fileURL: listURL)

        list.add(barcode: "", name: "Melk")
        list.add(barcode: "", name: "  melk ")

        XCTAssertEqual(list.items.count, 1)
        XCTAssertEqual(list.items.first?.quantity, 2)
    }

    func testManualItemDoesNotMergeWithScannedItem() {
        let list = ShoppingListStore(fileURL: listURL)

        list.add(barcode: "8710398723456", name: "Melk")
        list.add(barcode: "", name: "Melk")

        XCTAssertEqual(list.items.count, 2)
    }

    func testRemovingOneManualItemKeepsTheOther() throws {
        let list = ShoppingListStore(fileURL: listURL)
        list.add(barcode: "", name: "Melk")
        list.add(barcode: "", name: "Brood")
        let melk = try XCTUnwrap(list.items.first { $0.name == "Melk" })

        list.remove(barcode: melk.barcode)

        XCTAssertEqual(list.items.map(\.name), ["Brood"])
    }

    func testOldEmptyCodesAreConvertedAndSaved() throws {
        let old = ShoppingItem(barcode: "", name: "Balsamico")
        try JSONEncoder().encode([old]).write(to: listURL)

        let loaded = ShoppingListStore(fileURL: listURL)

        XCTAssertEqual(loaded.items.first?.barcode, "legacy-\(old.id.uuidString)")
        let saved = try JSONDecoder().decode([ShoppingItem].self, from: Data(contentsOf: listURL))
        XCTAssertEqual(saved.first?.barcode, "legacy-\(old.id.uuidString)")
    }

    // MARK: - Handmatige voorraadproducten

    func testSameManualProductIsAddedUp() throws {
        let store = try PantryStore(inMemory: true)

        store.addManualProduct(name: "Melk", category: .dairy, quantity: 1, threshold: 1)
        store.addManualProduct(name: "  melk ", category: .household, quantity: 2, threshold: 5)

        XCTAssertEqual(store.count, 1)
        let milk = try XCTUnwrap(store.allItems().first)
        XCTAssertEqual(milk.quantity, 3)
        XCTAssertEqual(milk.categoryRaw, CategoryDefinition.dairy.id)
        XCTAssertEqual(milk.threshold, 1)
    }

    func testManualProductDoesNotMergeWithScannedProduct() throws {
        let store = try PantryStore(inMemory: true)
        store.addProduct(barcode: "8710398723456", name: "Melk", category: .dairy)

        store.addManualProduct(name: "Melk")

        XCTAssertEqual(store.count, 2)
    }

    func testRestockingManualLineUsesExistingManualProduct() throws {
        let store = try PantryStore(inMemory: true)
        let list = ShoppingListStore(fileURL: listURL)
        store.removeFromList = { list.remove(barcode: $0) }
        let milk = store.addManualProduct(name: "Melk", quantity: 0)
        list.add(barcode: "", name: "melk")
        let line = try XCTUnwrap(list.items.first)

        let restocked = store.restockPurchased(barcode: line.barcode, name: line.name)

        XCTAssertEqual(store.count, 1)
        XCTAssertEqual(restocked.barcode, milk.barcode)
        XCTAssertEqual(restocked.quantity, 1)
        XCTAssertTrue(list.items.isEmpty)
    }

    // MARK: - Eenmalige migratie

    func testMigrationRunsOnlyOnce() throws {
        let store = try PantryStore(storeURL: storeURL)
        let items = [ShoppingItem(barcode: "111", name: "Melk")]
        PantryMigration.runIfNeeded(items: items, into: store, defaults: defaults)
        let milk = try XCTUnwrap(store.item(withBarcode: "111"))
        store.delete(milk)

        PantryMigration.runIfNeeded(items: items, into: store, defaults: defaults)

        XCTAssertEqual(store.count, 0, "Een verwijderd product komt niet terug")
        XCTAssertTrue(defaults.bool(forKey: PantryMigration.completedKey))
    }

    func testExistingPantryIsOnlyMarked() throws {
        let store = try PantryStore(storeURL: storeURL)
        store.addProduct(barcode: "111", name: "Melk", category: .dairy)

        PantryMigration.runIfNeeded(
            items: [ShoppingItem(barcode: "222", name: "Brood")], into: store, defaults: defaults)

        XCTAssertEqual(store.count, 1)
        XCTAssertTrue(defaults.bool(forKey: PantryMigration.completedKey))
    }

    func testInMemoryStoreDoesNotSetFlag() throws {
        let store = try PantryStore(inMemory: true)

        PantryMigration.runIfNeeded(
            items: [ShoppingItem(barcode: "111", name: "Melk")], into: store, defaults: defaults)

        XCTAssertFalse(defaults.bool(forKey: PantryMigration.completedKey))
    }
}
