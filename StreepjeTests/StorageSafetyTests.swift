import XCTest
@testable import Streepje

/// Veilig laden en opslaan (#28 en #29).
@MainActor
final class StorageSafetyTests: XCTestCase {

    private var directory: URL!

    private var listURL: URL { directory.appendingPathComponent("lijst.json") }
    private var storeURL: URL { directory.appendingPathComponent("test.store") }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func backups() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.contains("-onleesbaar-") }
    }

    // MARK: - Boodschappenlijst

    func testMissingListFileIsNoError() {
        let list = ShoppingListStore(fileURL: listURL)

        XCTAssertTrue(list.items.isEmpty)
        XCTAssertFalse(list.loadFailed)
        XCTAssertNil(list.errorMessage)
    }

    func testCorruptListFileIsKeptAfterNewChange() throws {
        let corrupt = Data("geen json".utf8)
        try corrupt.write(to: listURL)

        let list = ShoppingListStore(fileURL: listURL)
        list.add(barcode: "", name: "Melk")

        XCTAssertTrue(list.loadFailed)
        XCTAssertNotNil(list.errorMessage)
        let copies = try backups()
        XCTAssertEqual(copies.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(copies.first)), corrupt)
        XCTAssertEqual(ShoppingListStore(fileURL: listURL).items.map(\.name), ["Melk"])
    }

    func testEarlierBackupIsNotOverwritten() throws {
        try Data("eerste".utf8).write(to: listURL)
        _ = ShoppingListStore(fileURL: listURL)
        try Data("tweede".utf8).write(to: listURL)
        _ = ShoppingListStore(fileURL: listURL)

        let contents = try backups().map { String(decoding: try Data(contentsOf: $0), as: UTF8.self) }

        XCTAssertEqual(Set(contents), ["eerste", "tweede"])
    }

    func testListFileIsNotOverwrittenWhenCopyFails() throws {
        let original = Data("niet leesbaar".utf8)
        try original.write(to: listURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: listURL.path)

        let list = ShoppingListStore(fileURL: listURL)
        list.add(barcode: "", name: "Melk")

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: listURL.path)
        XCTAssertTrue(list.loadFailed)
        XCTAssertNotNil(list.errorMessage)
        XCTAssertEqual(try Data(contentsOf: listURL), original)
    }

    func testFailedListSaveIsReported() {
        let list = ShoppingListStore(
            fileURL: directory.appendingPathComponent("bestaat-niet/lijst.json"))

        list.add(barcode: "", name: "Melk")

        XCTAssertNotNil(list.errorMessage)
    }

    // MARK: - Voorraaddatabase

    func testUnreadableDatabaseIsLeftUntouched() throws {
        let corrupt = Data(String(repeating: "geen database ", count: 500).utf8)
        try corrupt.write(to: storeURL)

        XCTAssertThrowsError(try PantryStore(storeURL: storeURL))

        XCTAssertEqual(try Data(contentsOf: storeURL), corrupt)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertFalse(names.contains { $0.contains("backup") })
    }

    func testSuccessfulSaveGivesNoError() throws {
        let store = try PantryStore(storeURL: storeURL)

        store.addProduct(barcode: "111", name: "Melk")

        XCTAssertNil(store.errorMessage)
    }

    // MARK: - Migratie

    func testMigrationIsNotMarkedWhenListCouldNotBeRead() throws {
        let suiteName = "streepje-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = try PantryStore(storeURL: storeURL)

        PantryMigration.runIfNeeded(items: [], into: store, listLoadFailed: true, defaults: defaults)

        XCTAssertFalse(defaults.bool(forKey: PantryMigration.completedKey))
    }
}
