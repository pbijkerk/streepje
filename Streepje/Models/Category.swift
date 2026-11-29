import Foundation
import SwiftData
import SwiftUI

/// Waardetype voor het tonen van een categorie in de UI.
///
/// De bron van waarheid is de gesynchroniseerde `Category`-tabel in de store;
/// de vaste zeven staan hier als constanten zodat bestaande data (de `categoryRaw`-
/// waarden uit de tijd van het enum) ongewijzigd blijft werken.
struct CategoryDefinition: Identifiable, Hashable {
    let id: String
    var name: String
    var icon: String
    var colorName: String

    var color: Color {
        CategoryPalette.color(named: colorName)
    }
}

/// Keuzelogica van het categoriefilter op het dashboard. Het filter onthoudt alleen
/// het categorie-id, zodat het blijft werken na hernoemen of wijzigen.
enum CategoryFilter {
    /// Nogmaals tikken op de actieve categorie wist het filter.
    static func toggled(current: String?, tapped: String) -> String? {
        current == tapped ? nil : tapped
    }

    /// De gekozen categorie, of `nil` zonder keuze of als de categorie niet meer bestaat.
    static func active(id: String?, in definitions: [CategoryDefinition]) -> CategoryDefinition? {
        definitions.first { $0.id == id }
    }

    static func apply(_ category: CategoryDefinition?, to items: [PantryItem]) -> [PantryItem] {
        guard let category else { return items }
        return items.filter { $0.categoryRaw == category.id }
    }
}

/// Serialiseerbaar kleurenpalet voor categorieën (kleurnaam → Color).
enum CategoryPalette {
    static let all: [(name: String, color: Color)] = [
        ("amber", Color(red: 0.98, green: 0.80, blue: 0.28)),
        ("sky", Color(red: 0.55, green: 0.75, blue: 0.98)),
        ("green", Color(red: 0.42, green: 0.80, blue: 0.45)),
        ("orange", Color(red: 0.98, green: 0.60, blue: 0.28)),
        ("purple", Color(red: 0.70, green: 0.55, blue: 0.92)),
        ("pink", Color(red: 0.96, green: 0.52, blue: 0.70)),
        ("teal", Color(red: 0.28, green: 0.72, blue: 0.72)),
        ("red", Color(red: 0.92, green: 0.42, blue: 0.42)),
        ("indigo", Color(red: 0.55, green: 0.55, blue: 0.92)),
        ("lime", Color(red: 0.70, green: 0.85, blue: 0.35)),
        ("mint", Color(red: 0.40, green: 0.85, blue: 0.72)),
        ("brown", Color(red: 0.72, green: 0.55, blue: 0.40)),
    ]

    static func color(named name: String) -> Color {
        all.first { $0.name == name }?.color ?? Self.all.first { $0.name == "teal" }!.color
    }
}

/// Curated SF-symbolen voor de icoonkiezer in het categoriebeheer.
enum CategoryIcons {
    static let all: [String] = [
        "carrot", "drop", "takeoutbag.and.cup.and.straw", "cylinder.split.1x2",
        "birthday.cake", "birthday.cake.fill", "sparkles", "cart",
        "fork.knife", "wineglass", "leaf", "fish",
        "bread", "pawprint", "pills", "shippingbox",
        "paintbrush", "books.vertical", "cabinet", "tag",
    ]
}

/// Gesynchroniseerde categorie (CloudKit).
///
/// CloudKit-eisen (zelfde regels als PantryItem):
/// 1. Geen `.unique`-attributen — duplicaat-ids worden in de store afgevangen bij het laden.
/// 2. Alle eigenschappen optioneel óf met een defaultwaarde.
@Model
final class Category {
    /// Stabiele identifier; voor de vaste zeven gelijk aan de oude enum-rawValue.
    var id: String = ""
    var name: String = ""
    var icon: String = "tag"
    var colorName: String = "teal"
    var order: Int = 0

    init(id: String, name: String, icon: String, colorName: String, order: Int) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorName = colorName
        self.order = order
    }

    var definition: CategoryDefinition {
        CategoryDefinition(id: id, name: name, icon: icon, colorName: colorName)
    }
}

extension CategoryDefinition {
    static let householdID = "household"

    static let grains = CategoryDefinition(id: "grains", name: "Granen & Pasta", icon: "takeoutbag.and.cup.and.straw", colorName: "amber")
    static let dairy = CategoryDefinition(id: "dairy", name: "Zuivel & Eieren", icon: "drop", colorName: "sky")
    static let produce = CategoryDefinition(id: "produce", name: "Groente & Fruit", icon: "carrot", colorName: "green")
    static let canned = CategoryDefinition(id: "canned", name: "Conserven & Sauzen", icon: "cylinder.split.1x2", colorName: "orange")
    static let baking = CategoryDefinition(id: "baking", name: "Kruiden & Bakken", icon: "birthday.cake", colorName: "purple")
    static let snacks = CategoryDefinition(id: "snacks", name: "Snacks & Snoep", icon: "birthday.cake.fill", colorName: "pink")
    static let household = CategoryDefinition(id: "household", name: "Huishoudelijk & Verzorging", icon: "sparkles", colorName: "teal")

    static let builtIns: [CategoryDefinition] = [.grains, .dairy, .produce, .canned, .baking, .snacks, .household]
}
