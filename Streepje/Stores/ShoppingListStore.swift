import Foundation

@MainActor
final class ShoppingListStore: ObservableObject {
    @Published private(set) var items: [ShoppingItem] = []

    private static var defaultFileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("streepje.json")
    }

    private let fileURL: URL

    /// - Parameter fileURL: eigen bestandslocatie (tests). `nil` = standaardlocatie.
    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL
        load()
    }

    init(seedItems: [ShoppingItem], fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL
        items = seedItems
    }

    /// Voegt een product toe. Een lege barcode betekent handmatige invoer: die regel
    /// krijgt een eigen code, en alleen een handmatige regel met dezelfde naam
    /// (ongeacht hoofdletters en spaties eromheen) wordt opgehoogd.
    func add(barcode: String, name: String) {
        let existingIndex = barcode.isEmpty
            ? items.firstIndex { Self.isManual($0.barcode) && Self.isSameName($0.name, name) }
            : items.firstIndex { $0.barcode == barcode }

        if let index = existingIndex {
            items[index].quantity += 1
            items[index].isChecked = false
        } else {
            let code = barcode.isEmpty ? "manual-\(UUID().uuidString)" : barcode
            items.insert(ShoppingItem(barcode: code, name: name), at: 0)
        }
        save()
    }

    /// Synthetische codes van handmatige producten (`legacy-` komt van oudere regels).
    private static func isManual(_ barcode: String) -> Bool {
        barcode.hasPrefix("manual-") || barcode.hasPrefix("legacy-")
    }

    private static func isSameName(_ lhs: String, _ rhs: String) -> Bool {
        lhs.trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(rhs.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }

    func toggle(_ item: ShoppingItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isChecked.toggle()
        save()
    }

    func changeQuantity(of item: ShoppingItem, delta: Int) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].quantity = max(1, items[index].quantity + delta)
        save()
    }

    func delete(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        save()
    }

    /// Verwijdert alle regels met deze barcode (gebruikt door "Aanvullen in voorraad").
    func remove(barcode: String) {
        items.removeAll { $0.barcode == barcode }
        save()
    }

    func clearChecked() {
        items.removeAll { $0.isChecked }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        items = (try? JSONDecoder().decode([ShoppingItem].self, from: data)) ?? []
        assignMissingCodes()
    }

    /// Oudere handmatige regels hebben een lege barcode. Ze krijgen dezelfde code die
    /// `PantryMigration` gebruikte, zodat een al gemigreerd product gekoppeld blijft.
    private func assignMissingCodes() {
        guard items.contains(where: { $0.barcode.isEmpty }) else { return }
        for index in items.indices where items[index].barcode.isEmpty {
            items[index].barcode = "legacy-\(items[index].id.uuidString)"
        }
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
