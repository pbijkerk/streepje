import SwiftUI

/// Gedeelde scanner-sheet (uit de oude ShoppingListView, nu ook op het dashboard).
struct ScannerSheet: View {
    var onScan: (String) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            BarcodeScannerView { code in
                onScan(code)
            }
            .ignoresSafeArea()

            VStack(spacing: 8) {
                Text("Richt de camera op een streepjescode")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.6), in: Capsule())
            }
            .padding(.top, 8)
        }
    }
}

/// Scan-flow (fix voor issue #8): een scan boekt het product in de **voorraad** in,
/// niet op de boodschappenlijst. De modifier zit op het hoofdniveau (`RootTabView`),
/// zodat de scanknop op beide tabs hetzelfde werkt.
///
/// Flow: scan → naam via cache/Open Food Facts → `PantryStore.bookIn`.
/// Onbekende code → naam vragen → `bookIn` met handmatige naam.
struct ScanToBookInModifier: ViewModifier {
    @EnvironmentObject var pantry: PantryStore
    @Binding var isScanning: Bool

    @State private var isNamingProduct = false
    @State private var pendingBarcode: String?
    @State private var productNameInput = ""
    @State private var pendingCategory: CategoryDefinition = .household

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isScanning) {
                ScannerSheet { code in
                    isScanning = false
                    handleScan(code)
                }
                .presentationDetents([.large])
            }
            .sheet(isPresented: $isNamingProduct) {
                UnknownProductSheet(
                    definitions: pantry.definitions,
                    name: $productNameInput,
                    category: $pendingCategory,
                    onBookIn: { commitBookIn() },
                    onCancel: { resetPending() }
                )
                .presentationDetents([.medium])
            }
    }

    /// Boekt het onbekende product in met de gekozen naam én categorie.
    private func commitBookIn() {
        let name = productNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if let barcode = pendingBarcode, !name.isEmpty {
            pantry.bookIn(barcode: barcode, name: name, category: pendingCategory)
        }
        resetPending()
    }

    private func resetPending() {
        pendingBarcode = nil
        productNameInput = ""
        pendingCategory = .household
        isNamingProduct = false
    }

    private func handleScan(_ code: String) {
        if let cached = ProductLookup.cachedName(for: code) {
            pantry.bookIn(barcode: code, name: cached)
            return
        }

        Task {
            if let name = await ProductLookup.name(for: code) {
                pantry.bookIn(barcode: code, name: name)
            } else {
                pendingBarcode = code
                productNameInput = ""
                isNamingProduct = true
            }
        }
    }
}

/// Inboek-sheet voor een gescande code die niet in de productdatabase staat:
/// naam én categorie (issue #17) in één keer goed invullen.
struct UnknownProductSheet: View {
    let definitions: [CategoryDefinition]
    @Binding var name: String
    @Binding var category: CategoryDefinition
    var onBookIn: () -> Void
    var onCancel: () -> Void

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Productnaam", text: $name)
                    Picker("Categorie", selection: $category) {
                        ForEach(definitions) { category in
                            Label(category.name, systemImage: category.icon)
                                .tag(category)
                        }
                    }
                } header: {
                    Text("Nieuw product")
                } footer: {
                    Text("Deze code staat niet in de productdatabase. Vul zelf een naam in; het product wordt in de voorraad ingeboekt.")
                }
            }
            .navigationTitle("Code niet gevonden")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleren", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Inboeken", action: onBookIn)
                        .disabled(!isValid)
                }
            }
        }
    }
}

extension View {
    /// Koppelt de scanner aan de view: de knop zet `isScanning = true`.
    func scanToBookIn(isScanning: Binding<Bool>) -> some View {
        modifier(ScanToBookInModifier(isScanning: isScanning))
    }
}
