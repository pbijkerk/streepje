import XCTest
@testable import Streepje

/// Controleert dat wijzigingen echt op schijf staan: elke test opent de database
/// opnieuw via een nieuwe store op een tijdelijke locatie (issues #25 en #36).
@MainActor
final class PersistenceTests: XCTestCase {

    private var directory: URL!

    private var storeURL: URL { directory.appendingPathComponent("test.store") }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testNewProductSurvivesReopen() throws {
        do {
            let store = try PantryStore(storeURL: storeURL)
            store.addProduct(barcode: "111", name: "Melk", category: .dairy)
        }

        let reopened = try PantryStore(storeURL: storeURL)

        XCTAssertEqual(reopened.item(withBarcode: "111")?.name, "Melk")
    }

    func testScannedProductSurvivesReopen() throws {
        do {
            let store = try PantryStore(storeURL: storeURL)
            store.bookIn(barcode: "8710398723456", name: "Hagelslag puur")
        }

        let reopened = try PantryStore(storeURL: storeURL)

        XCTAssertEqual(reopened.item(withBarcode: "8710398723456")?.quantity, 1)
    }

    func testUpdatedProductSurvivesReopen() throws {
        do {
            let store = try PantryStore(storeURL: storeURL)
            store.addProduct(barcode: "111", name: "Melk", category: .dairy)
            store.addProduct(barcode: "111", name: "Halfvolle melk", category: .produce)
        }

        let reopened = try PantryStore(storeURL: storeURL)

        XCTAssertEqual(reopened.count, 1)
        XCTAssertEqual(reopened.item(withBarcode: "111")?.name, "Halfvolle melk")
        XCTAssertEqual(reopened.item(withBarcode: "111")?.categoryRaw, "produce")
    }

    func testShoppingListSurvivesReloadFromOwnFile() {
        let fileURL = directory.appendingPathComponent("lijst.json")
        ShoppingListStore(fileURL: fileURL).add(barcode: "111", name: "Melk")

        let reloaded = ShoppingListStore(fileURL: fileURL)

        XCTAssertEqual(reloaded.items.map(\.name), ["Melk"])
    }
}
