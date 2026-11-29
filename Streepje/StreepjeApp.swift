import SwiftUI
import OSLog

@main
@MainActor
struct StreepjeApp: App {

    /// `nil` als de voorraaddatabase niet kon worden geopend.
    private let stores: (pantry: PantryStore, list: ShoppingListStore)?
    private let openErrorCode: String
    @StateObject private var appState = AppState()

    /// CloudKit-container voor privé-database-sync (fase 5).
    private static let cloudKitContainerID = "iCloud.nl.pbijkerk.streepje"

    private static let log = Logger(subsystem: "nl.pbijkerk.streepje", category: "database")

    init() {
        let isTesting = NSClassFromString("XCTestCase") != nil
        let pantry: PantryStore
        do {
            // Onder XCTest (hosted unit tests) geen on-disk database en geen CloudKit:
            // de test-sandbox staat geen writes buiten de test toe. De store valt zelf
            // terug op lokale opslag als CloudKit niet beschikbaar is.
            pantry = try PantryStore(
                inMemory: isTesting,
                cloudKitContainerID: isTesting ? nil : Self.cloudKitContainerID
            )
        } catch {
            // Niets wijzigen: ook de boodschappenlijst wordt niet geladen.
            let details = error as NSError
            let code = "\(details.domain) \(details.code)"
            Self.log.error("Voorraaddatabase niet beschikbaar: \(code, privacy: .public)")
            stores = nil
            openErrorCode = code
            return
        }
        let list = ShoppingListStore()

        // Koppel de voorraad-motor aan de boodschappenlijst (via lokale constanten,
        // zodat de escaping closures niet naar self verwijzen).
        pantry.listContains = { barcode in
            list.items.contains { $0.barcode == barcode }
        }
        pantry.addToList = { barcode, name, _ in
            list.add(barcode: barcode, name: name)
        }
        pantry.removeFromList = { barcode in
            list.remove(barcode: barcode)
        }

        // Eenmalige migratie: bestaande boodschappenlijst → voorraad-items.
        if !isTesting {
            PantryMigration.runIfNeeded(items: list.items, into: pantry, listLoadFailed: list.loadFailed)
        }

        stores = (pantry, list)
        openErrorCode = ""
    }

    var body: some Scene {
        WindowGroup {
            if let stores {
                RootTabView()
                    .environmentObject(stores.pantry)
                    .environmentObject(stores.list)
                    .environmentObject(appState)
                    .modelContainer(stores.pantry.container)
            } else {
                DatabaseErrorView(errorCode: openErrorCode)
            }
        }
    }
}
