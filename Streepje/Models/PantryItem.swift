import Foundation
import SwiftData
import SwiftUI

/// Eén voorraadproduct in de voorraadkast.
///
/// Vereenvoudigd model volgens de review op issue #2: hoeveelheden in stuks/verpakkingen
/// (geen percentages), drempel ("ijzeren voorraad") in stuks, en één "aangebroken"-vlag
/// in plaats van een percentuele slider.
///
/// Let op: CloudKit-synchronisatie (fase 5) stelt twee eisen aan het model, die hier
/// beide nageleefd worden:
/// 1. Geen `.unique`-attributen (ongelijkheid wordt in de store afgedwongen via
///    `item(withBarcode:)` vóór insert).
/// 2. Alle eigenschappen optioneel óf met een defaultwaarde.
@Model
final class PantryItem {
    var barcode: String = ""
    var name: String = ""
    var categoryRaw: String = CategoryDefinition.householdID
    /// Aantal verpakkingen op voorraad (0 = op).
    var quantity: Int = 0
    /// Er is één verpakking aangebroken.
    var isOpen: Bool = false
    /// IJzeren voorraad: bij `quantity < threshold` komt het product op de boodschappenlijst.
    /// Drempel 0 schakelt automatische aanvulling uit.
    var threshold: Int = 1
    /// Standaard aanvulhoeveelheid waarnaar "Aanvullen in voorraad" reset.
    var defaultStock: Int = 1
    /// Moment waarop de voorraad onder de drempel zakte (voor "waarom"-labels).
    var lowSince: Date?
    var createdAt: Date = Date()

    init(barcode: String,
         name: String,
         categoryID: String = CategoryDefinition.householdID,
         quantity: Int = 0,
         isOpen: Bool = false,
         threshold: Int = 1,
         defaultStock: Int = 1,
         lowSince: Date? = nil,
         createdAt: Date = Date()) {
        self.barcode = barcode
        self.name = name
        self.categoryRaw = categoryID
        self.quantity = quantity
        self.isOpen = isOpen
        self.threshold = threshold
        self.defaultStock = defaultStock
        self.lowSince = lowSince
        self.createdAt = createdAt
    }

    /// Ruwe categorie-id; de UI-resolutie (naam/icoon/kleur) loopt via de store,
    /// zodat zelfgemaakte categorieën dynamisch ondersteund worden.
    var categoryID: String { categoryRaw }

    /// Staat de voorraad onder de ijzeren voorraad?
    var isLow: Bool { quantity < threshold }
}
