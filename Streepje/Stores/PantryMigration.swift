import Foundation

/// Migreert de bestaande boodschappenlijst (streepje.json) naar voorraad-items.
///
/// Regels uit de review op issue #2: niets gaat verloren. Elk bestaand lijstitem krijgt
/// een pantry-item met neutrale defaults (voorraad 1, drempel 1, standaard aanvulling 1).
/// De app voert de migratie via `runIfNeeded` hoogstens één keer geslaagd uit.
@MainActor
enum PantryMigration {

    static let completedKey = "streepje.pantryMigrationDone"

    /// Slaat de migratie over als die al is afgerond. Een installatie die al voorraad
    /// heeft, is eerder gemigreerd en krijgt alleen de markering. De markering wordt
    /// alleen gezet bij een database op schijf en na geslaagd opslaan. Kon de lijst niet
    /// worden gelezen, dan wordt er niets gemigreerd en blijft de markering uit.
    static func runIfNeeded(items: [ShoppingItem], into store: PantryStore,
                            listLoadFailed: Bool = false, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: completedKey) else { return }
        let succeeded = store.count > 0 || (!listLoadFailed && run(items: items, into: store))
        if succeeded && store.isPersistent {
            defaults.set(true, forKey: completedKey)
        }
    }

    /// - Returns: `true` als het opslaan is gelukt.
    @discardableResult
    static func run(items: [ShoppingItem], into store: PantryStore) -> Bool {
        for item in items {
            // Handmatig toegevoegde producten hebben een lege barcode; die botst met
            // @Attribute(.unique). Geef ze een synthetische, stabiele barcode.
            let barcode = item.barcode.isEmpty ? "legacy-\(item.id.uuidString)" : item.barcode
            guard store.item(withBarcode: barcode) == nil else { continue }
            store.addProduct(
                barcode: barcode,
                name: item.name,
                category: .household,
                quantity: 1,
                threshold: 1,
                defaultStock: 1
            )
        }
        return store.save()
    }
}
