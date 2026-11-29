import Foundation

/// Filter op het voorraadscherm.
enum StockFilter: Equatable {
    case all
    case low
    case category(String)

    /// Nogmaals tikken op het actieve filter toont weer alles.
    func toggled(_ tapped: StockFilter) -> StockFilter {
        self == tapped ? .all : tapped
    }
}

/// Houdt regels op hun plaats die met − of + zijn gewijzigd. Zo verspringt een regel niet
/// onder je vinger als een product "bijna op" raakt of weer voldoende is.
struct StockHold {
    private var lowByBarcode: [String: Bool] = [:]

    /// Aanroepen vóór de wijziging. De eerste stand blijft gelden tot `clear()`.
    mutating func hold(_ item: PantryItem) {
        if lowByBarcode[item.barcode] == nil {
            lowByBarcode[item.barcode] = item.isLow
        }
    }

    mutating func clear() {
        lowByBarcode = [:]
    }

    /// Hoort dit product (nu) in de groep "Bijna op"?
    func isInLowGroup(_ item: PantryItem) -> Bool {
        lowByBarcode[item.barcode] ?? item.isLow
    }
}

/// De indeling van het voorraadscherm: elk product staat in hoogstens één groep.
struct StockSections {
    var low: [PantryItem] = []
    var others: [PantryItem] = []

    var isEmpty: Bool { low.isEmpty && others.isEmpty }
}

/// Zoeken, filteren en indelen van de voorraad; vrij van UI, dus testbaar.
enum StockOverview {

    static func sections(items: [PantryItem],
                         filter: StockFilter,
                         hold: StockHold = StockHold()) -> StockSections {
        var result = StockSections()
        for item in sorted(items) {
            if case .category(let id) = filter, item.categoryRaw != id { continue }
            if hold.isInLowGroup(item) {
                result.low.append(item)
            } else if filter != .low {
                result.others.append(item)
            }
        }
        return result
    }

    /// Zoekt op naam in de hele voorraad, ongeacht hoofdletters en accenten.
    static func search(_ query: String, in items: [PantryItem]) -> [PantryItem] {
        let term = cleaned(query)
        guard !term.isEmpty else { return [] }
        return sorted(items.filter { $0.name.localizedStandardContains(term) })
    }

    static func cleaned(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// De categorieën waarin producten staan, plus de gekozen categorie, zodat een
    /// actief filter altijd zichtbaar blijft.
    static func filterCategories(_ definitions: [CategoryDefinition],
                                 items: [PantryItem],
                                 selected: StockFilter) -> [CategoryDefinition] {
        let used = Set(items.map(\.categoryRaw))
        return definitions.filter { used.contains($0.id) || selected == .category($0.id) }
    }

    /// Een filter op een categorie die niet meer bestaat, geldt als "Alles".
    static func validated(_ filter: StockFilter, definitions: [CategoryDefinition]) -> StockFilter {
        if case .category(let id) = filter, !definitions.contains(where: { $0.id == id }) {
            return .all
        }
        return filter
    }

    /// Tekst onder de productnaam: de status als er iets aan de hand is, anders de categorie.
    static func subtitle(for item: PantryItem, categoryName: String, isOnList: Bool) -> String {
        var text: String
        if item.isLow && isOnList {
            text = "Staat op de lijst"
        } else if item.quantity == 0 {
            text = "Op"
        } else if item.isLow {
            text = "Bijna op"
        } else {
            text = categoryName
        }
        if item.isOpen {
            text += " · Aangebroken"
        }
        return text
    }

    private static func sorted(_ items: [PantryItem]) -> [PantryItem] {
        items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
