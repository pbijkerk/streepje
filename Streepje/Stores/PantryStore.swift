import Foundation
import OSLog
import SwiftData

/// Beheert de voorraadkast (SwiftData) en koppelt de drempel-motor aan de boodschappenlijst.
///
/// De koppeling verloopt via closures (`listContains`, `addToList`, `removeFromList`),
/// zodat de store testbaar is zonder de boodschappenlijst-store te hoeven instantiëren.
@MainActor
final class PantryStore: ObservableObject {

    let container: ModelContainer
    private let context: ModelContext

    /// Geeft terug of de boodschappenlijst al een item met deze barcode bevat.
    var listContains: ((String) -> Bool)?
    /// Voegt toe aan de boodschappenlijst (barcode, naam, reden).
    var addToList: ((String, String, String) -> Void)?
    /// Verwijdert het item met deze barcode van de boodschappenlijst.
    var removeFromList: ((String) -> Void)?

    /// Spiegel van de database voor de UI (SwiftData-updates triggeren vanzelf publicatie).
    @Published private(set) var items: [PantryItem] = []

    private static let log = Logger(subsystem: "nl.pbijkerk.streepje", category: "opslag")

    /// Melding voor de gebruiker over een opslagprobleem.
    @Published var errorMessage: String?

    /// Gesynchroniseerde categorieën (inclusief zelfgemaakte), gesorteerd op volgorde.
    @Published private(set) var categories: [Category] = []

    /// Waardetypes voor de UI, in dezelfde volgorde als `categories`.
    var definitions: [CategoryDefinition] {
        categories.map(\.definition)
    }

    /// - Parameters:
    ///   - inMemory: alleen in geheugen (tests).
    ///   - storeURL: eigen bestandslocatie voor lokale opslag (tests). `nil` = standaardlocatie.
    ///   - cloudKitContainerID: CloudKit-container voor privé-database-sync. Wordt de
    ///     container niet beschikbaar (geen entitlement, geen iCloud-account), dan valt
    ///     de store terug op lokale opslag — de app blijft gewoon werken.
    init(inMemory: Bool = false, cloudKitContainerID: String? = nil, storeURL: URL? = nil) throws {
        func makeLocalConfiguration() -> ModelConfiguration {
            if let storeURL, !inMemory {
                return ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
            }
            if !inMemory {
                // Zorg dat Application Support bestaat voordat SwiftData er default.store aanmaakt.
                let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
            }
            // Expliciet zonder CloudKit; de standaard (`.automatic`) kan iCloud toch inschakelen.
            return ModelConfiguration(isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }

        if let cloudKitContainerID, !inMemory {
            let cloudConfiguration = ModelConfiguration(cloudKitDatabase: .private(cloudKitContainerID))
            do {
                container = try Self.makeContainer(cloudConfiguration)
            } catch {
                // CloudKit niet beschikbaar → lokale opslag; de app werkt gewoon door.
                Self.logFailure("Database met CloudKit openen mislukt", error)
                container = try Self.makeContainer(makeLocalConfiguration())
            }
        } else {
            container = try Self.makeContainer(makeLocalConfiguration())
        }

        context = ModelContext(container)
        context.autosaveEnabled = false
        reload()
    }

    /// Maakt de container. Lukt openen niet, dan blijft het databestand staan: het wordt
    /// nooit automatisch verplaatst, gewist of door een lege database vervangen.
    private static func makeContainer(_ configuration: ModelConfiguration) throws -> ModelContainer {
        let schema = Schema([PantryItem.self, Category.self])
        return try ModelContainer(for: schema, configurations: configuration)
    }

    /// Logt alleen foutdomein en -code: de volledige fout kan productgegevens bevatten.
    private static func logFailure(_ message: String, _ error: Error) {
        let details = error as NSError
        log.error("\(message, privacy: .public): \(details.domain, privacy: .public) \(details.code)")
    }

    private func reload() {
        items = allItems(sortedByName: true)
        seedCategoriesIfNeeded()
        categories = allCategories()
    }

    /// Maakt de vaste zeven aan bij een lege categorie-tabel (eerste start).
    /// CloudKit kan later duplicaten aanleveren; die worden bij het laden ont-dubbeld.
    private func seedCategoriesIfNeeded() {
        let existing = (try? context.fetch(FetchDescriptor<Category>())) ?? []
        guard existing.isEmpty else { return }
        for (index, definition) in CategoryDefinition.builtIns.enumerated() {
            context.insert(Category(
                id: definition.id,
                name: definition.name,
                icon: definition.icon,
                colorName: definition.colorName,
                order: index
            ))
        }
        do {
            try context.save()
        } catch {
            reportSaveFailure(error)
        }
    }

    private func reportSaveFailure(_ error: Error) {
        Self.logFailure("Voorraad opslaan mislukt", error)
        errorMessage = "Je voorraad kon niet worden opgeslagen. Deze wijziging kan verloren gaan als je de app sluit."
    }

    private func allCategories() -> [Category] {
        let fetched = (try? context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.order)]))) ?? []
        // Ont-dubbelen op id (CloudKit kan bij sync tijdelijk duplicaten geven).
        var seen = Set<String>()
        var unique: [Category] = []
        for category in fetched where !seen.contains(category.id) {
            seen.insert(category.id)
            unique.append(category)
        }
        // Vaste categorieën altijd beschikbaar houden, ook als ze lokaal verwijderd zijn
        // maar op een ander apparaat nog bestaan: ze worden dan opnieuw gesynct.
        return unique
    }

    /// Resolutie van een ruwe categorie-id naar een UI-definitie;
    /// onbekende id's (bijv. verwijderde categorie) vallen terug op Huishoudelijk.
    func definition(for id: String) -> CategoryDefinition {
        categories.first { $0.id == id }?.definition
            ?? CategoryDefinition.builtIns.first { $0.id == id }
            ?? .household
    }

    func category(for item: PantryItem) -> CategoryDefinition {
        definition(for: item.categoryRaw)
    }

    // MARK: - Categoriebeheer

    @discardableResult
    func addCategory(name: String, icon: String, colorName: String) -> Category {
        let nextOrder = (categories.map(\.order).max() ?? -1) + 1
        let category = Category(
            id: "custom-\(UUID().uuidString)",
            name: name,
            icon: icon,
            colorName: colorName,
            order: nextOrder
        )
        context.insert(category)
        save()
        return category
    }

    func updateCategory(_ category: Category, name: String, icon: String, colorName: String) {
        category.name = name
        category.icon = icon
        category.colorName = colorName
        save()
    }

    /// Verwijdert een categorie; producten die erin zaten gaan naar Huishoudelijk.
    func deleteCategory(_ category: Category) {
        let household = definition(for: CategoryDefinition.householdID)
        for item in allItems(sortedByName: false) where item.categoryRaw == category.id {
            item.categoryRaw = household.id
        }
        context.delete(category)
        save()
    }

    // MARK: - Ophalen

    func allItems(sortedByName: Bool = true) -> [PantryItem] {
        let descriptor = FetchDescriptor<PantryItem>(
            sortBy: sortedByName ? [SortDescriptor(\.name)] : [SortDescriptor(\.createdAt, order: .reverse)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    func item(withBarcode barcode: String) -> PantryItem? {
        var descriptor = FetchDescriptor<PantryItem>(predicate: #Predicate { $0.barcode == barcode })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    var count: Int { allItems(sortedByName: false).count }

    // MARK: - Toevoegen

    @discardableResult
    func addProduct(barcode: String,
                    name: String,
                    category: CategoryDefinition = .household,
                    quantity: Int? = nil,
                    threshold: Int = 1,
                    defaultStock: Int = 1) -> PantryItem {
        if let existing = item(withBarcode: barcode) {
            existing.name = name
            existing.categoryRaw = category.id
            save()
            return existing
        }
        let item = PantryItem(
            barcode: barcode,
            name: name,
            categoryID: category.id,
            quantity: quantity ?? defaultStock,
            threshold: threshold,
            defaultStock: defaultStock
        )
        context.insert(item)
        save()
        return item
    }

    /// Handmatige invoer: bestaat er al een handmatig product met deze naam, dan komt
    /// het aantal daarbij. Categorie en drempel van dat product blijven staan.
    @discardableResult
    func addManualProduct(name: String,
                          category: CategoryDefinition = .household,
                          quantity: Int = 1,
                          threshold: Int = 1) -> PantryItem {
        if let existing = manualItem(named: name) {
            applyMutation(existing, newQuantity: existing.quantity + quantity)
            return existing
        }
        return addProduct(
            barcode: "manual-\(UUID().uuidString)",
            name: name,
            category: category,
            quantity: quantity,
            threshold: threshold,
            defaultStock: max(quantity, 1)
        )
    }

    private func manualItem(named name: String) -> PantryItem? {
        allItems().first {
            ShoppingListStore.isManual($0.barcode) && ShoppingListStore.isSameName($0.name, name)
        }
    }

    // MARK: - Mutaties (via de drempel-motor)

    /// Eén verbruikte verpakking: voorraad daalt, eventueel automatisch naar de boodschappenlijst.
    func consume(_ item: PantryItem) {
        applyMutation(item, newQuantity: max(0, item.quantity - 1))
    }

    /// Extra verpakkingen in de kast (bijv. via de + knop): voorraad stijgt.
    func increase(_ item: PantryItem) {
        applyMutation(item, newQuantity: item.quantity + 1)
    }

    /// Zet de aangebroken-verpakking-vlag.
    func setOpen(_ item: PantryItem, isOpen: Bool) {
        item.isOpen = isOpen
        save()
    }

    /// Verwijdert een voorraadproduct definitief.
    func delete(_ item: PantryItem) {
        context.delete(item)
        save()
    }

    /// Hercategoriseren (picker in de detail-sheet, long-press in de inventaris).
    func setCategory(_ item: PantryItem, to category: CategoryDefinition) {
        item.categoryRaw = category.id
        save()
    }

    /// Expliciet aanvullen ("Aanvullen in voorraad"): reset naar de standaard hoeveelheid
    /// en verwijdert de boodschappenlijstregel.
    func restock(_ item: PantryItem) {
        let result = PantryEngine.restock(
            barcode: item.barcode,
            currentQuantity: item.quantity,
            defaultStock: item.defaultStock,
            wasLowSince: item.lowSince
        )
        item.quantity = result.newQuantity
        item.lowSince = result.newLowSince
        if case .removedFromShoppingList(let barcode)? = result.action {
            removeFromList?(barcode)
        }
        save()
    }

    /// Terugboek-flow vanuit de boodschappenlijst ("Aanvullen in voorraad"): gekochte
    /// artikelen worden in één tik teruggeboekt naar de voorraadkast en gereset naar de
    /// standaard aanvulhoeveelheid.
    ///
    /// Een handmatige lijstregel hoort ook bij een handmatig voorraadproduct met dezelfde
    /// naam. Bestaat het product nog niet in de voorraad, dan wordt het alsnog aangemaakt.
    @discardableResult
    func restockPurchased(barcode: String, name: String) -> PantryItem {
        let isManualLine = barcode.isEmpty || ShoppingListStore.isManual(barcode)
        let match = item(withBarcode: barcode) ?? (isManualLine ? manualItem(named: name) : nil)
        let item = match ?? addProduct(
            barcode: barcode.isEmpty ? "manual-\(UUID().uuidString)" : barcode,
            name: name,
            quantity: 0,
            threshold: 1,
            defaultStock: 1
        )
        restock(item)
        // De boodschappenlijstregel moet sowieso weg, ook als het pantry-item niet
        // de laag-status had (dan verwijdert restock zelf niets).
        removeFromList?(barcode)
        return item
    }

    /// Scan-flow (issue #8): een gescand product wordt in de **voorraad** ingeboekt,
    /// niet op de boodschappenlijst.
    ///
    /// - Nieuw product → voorraaditem met voorraad 1, drempel 1, standaard aanvulling 1.
    /// - Bestaand product op de boodschappenlijst (uitpakken van iets gekochts) →
    ///   aanvullen naar de standaardhoeveelheid en van de lijst halen.
    /// - Bestaand product dat niet op de lijst staat → voorraad +1.
    @discardableResult
    func bookIn(barcode: String, name: String, category: CategoryDefinition = .household) -> PantryItem {
        let code = barcode.isEmpty ? "manual-\(UUID().uuidString)" : barcode
        guard let item = item(withBarcode: code) else {
            return addProduct(
                barcode: code,
                name: name,
                category: category,
                quantity: 1,
                threshold: 1,
                defaultStock: 1
            )
        }
        if listContains?(code) == true {
            restockPurchased(barcode: code, name: name)
        } else {
            increase(item)
        }
        return item
    }

    private func applyMutation(_ item: PantryItem, newQuantity: Int) {
        let mutation = StockMutation(
            barcode: item.barcode,
            name: item.name,
            oldQuantity: item.quantity,
            newQuantity: newQuantity,
            threshold: item.threshold,
            wasLowSince: item.lowSince,
            listContainsItem: listContains?(item.barcode) ?? false
        )
        let result = PantryEngine.apply(mutation)
        item.quantity = newQuantity
        item.lowSince = result.newLowSince

        if case .addedToShoppingList(let barcode, let name, let reason)? = result.action {
            addToList?(barcode, name, reason)
        }
        save()
        reload()
    }

    /// - Returns: `true` als het opslaan is gelukt.
    @discardableResult
    func save() -> Bool {
        let didSave: Bool
        do {
            try context.save()
            didSave = true
        } catch {
            reportSaveFailure(error)
            didSave = false
        }
        reload()
        return didSave
    }

    /// `false` als de database alleen in het geheugen staat.
    var isPersistent: Bool {
        container.configurations.allSatisfy { !$0.isStoredInMemoryOnly }
    }
}
