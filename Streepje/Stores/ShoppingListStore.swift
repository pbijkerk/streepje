import Foundation
import OSLog

@MainActor
final class ShoppingListStore: ObservableObject {
    @Published private(set) var items: [ShoppingItem] = []

    private static var defaultFileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("streepje.json")
    }

    private let fileURL: URL

    private static let log = Logger(subsystem: "nl.pbijkerk.streepje", category: "opslag")

    /// Melding voor de gebruiker over een opslagprobleem.
    @Published var errorMessage: String?
    /// `true` als er een lijstbestand is dat niet kon worden gelezen.
    private(set) var loadFailed = false
    /// Voorkomt dat een onleesbaar bestand zonder kopie wordt overschreven.
    private var isSaveBlocked = false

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
    static func isManual(_ barcode: String) -> Bool {
        barcode.hasPrefix("manual-") || barcode.hasPrefix("legacy-")
    }

    static func isSameName(_ lhs: String, _ rhs: String) -> Bool {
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
        do {
            let data = try Data(contentsOf: fileURL)
            items = try JSONDecoder().decode([ShoppingItem].self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return
        } catch {
            handleUnreadableFile(error)
            return
        }
        assignMissingCodes()
    }

    private func handleUnreadableFile(_ error: Error) {
        loadFailed = true
        Self.logFailure("Boodschappenlijst lezen mislukt", error)
        do {
            try FileManager.default.copyItem(at: fileURL, to: unusedBackupURL())
            errorMessage = "Je boodschappenlijst kon niet worden gelezen. Er is een kopie van het bestand bewaard. Je begint met een lege lijst."
        } catch {
            Self.logFailure("Kopie van de boodschappenlijst maken mislukt", error)
            isSaveBlocked = true
            errorMessage = "Je boodschappenlijst kon niet worden gelezen of gekopieerd. Het bestand blijft ongewijzigd. Wijzigingen aan de lijst worden nu niet bewaard."
        }
    }

    /// Een nog niet bestaande naam met datum en tijd, zodat een eerdere kopie blijft staan.
    private func unusedBackupURL() -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let base = fileURL.deletingPathExtension().lastPathComponent
            + "-onleesbaar-" + formatter.string(from: Date())
        let directory = fileURL.deletingLastPathComponent()
        var url = directory.appendingPathComponent(base + ".json")
        var number = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(base)-\(number).json")
            number += 1
        }
        return url
    }

    /// Logt alleen foutdomein en -code: de volledige fout kan productgegevens bevatten.
    private static func logFailure(_ message: String, _ error: Error) {
        let details = error as NSError
        log.error("\(message, privacy: .public): \(details.domain, privacy: .public) \(details.code)")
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
        guard !isSaveBlocked else { return }
        do {
            let data = try JSONEncoder().encode(items)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Self.logFailure("Boodschappenlijst opslaan mislukt", error)
            errorMessage = "Je boodschappenlijst kon niet worden opgeslagen."
        }
    }
}
