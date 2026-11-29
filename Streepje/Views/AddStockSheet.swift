import SwiftUI

/// Handmatig een voorraadproduct toevoegen.
///
/// Producten die niet via een streepjescode binnenkomen krijgen een synthetische
/// barcode (`manual-<UUID>`), zodat duplicaat-barcode niet in de knel komt.
struct AddStockSheet: View {
    @EnvironmentObject var pantry: PantryStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var categoryID: String = CategoryDefinition.householdID
    @State private var quantity = 1
    @State private var threshold = 1

    /// - Parameter initialName: naam die alvast is ingevuld, bijvoorbeeld de zoekterm.
    init(initialName: String = "") {
        _name = State(initialValue: initialName)
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Product") {
                    TextField("Naam", text: $name)
                    Picker("Categorie", selection: $categoryID) {
                        ForEach(pantry.definitions) { category in
                            Label(category.name, systemImage: category.icon)
                                .tag(category.id)
                        }
                    }
                }
                Section("Voorraad") {
                    Stepper("Aantal: \(quantity)", value: $quantity, in: 0...99)
                    Stepper("Drempel: \(threshold)", value: $threshold, in: 0...99)
                    if threshold == 0 {
                        Text("Drempel 0 schakelt automatische aanvulling uit.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Nieuw product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleren") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Voeg toe") {
                        save()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    private func save() {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        pantry.addManualProduct(
            name: cleanedName,
            category: pantry.definition(for: categoryID),
            quantity: quantity,
            threshold: threshold
        )
        dismiss()
    }
}

#Preview {
    AddStockSheet()
        .environmentObject(try! PantryStore(inMemory: true))
}
