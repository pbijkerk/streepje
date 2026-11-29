import SwiftUI

/// Dashboard ("Voorraad"-tab): begroeting, status-chips, categoriegrid, voorraadlijst
/// met drempel-logica en een preview van de boodschappenlijst.
struct DashboardView: View {
    @EnvironmentObject var pantry: PantryStore
    @EnvironmentObject var list: ShoppingListStore
    @EnvironmentObject var appState: AppState

    @State private var isShowingAddSheet = false
    @State private var isScanning = false

    /// Actieve categoriefilter: tik op een tegel filtert de voorraadlijst (issue #17-volgop).
    @State private var selectedCategoryID: String?
    @State private var isShowingCategoryManager = false

    private var selectedCategory: CategoryDefinition? {
        CategoryFilter.active(id: selectedCategoryID, in: pantry.definitions)
    }

    private var filteredItems: [PantryItem] {
        CategoryFilter.apply(selectedCategory, to: pantry.items)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(begroeting)
                            .font(.title2.weight(.bold))
                        chips
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    categorieGrid
                } header: {
                    HStack {
                        Text("Categorieën")
                        Spacer()
                        Button {
                            isShowingCategoryManager = true
                        } label: {
                            Label("Beheer categorieën", systemImage: "slider.horizontal.3")
                                .labelStyle(.titleAndIcon)
                                .font(.footnote.weight(.medium))
                        }
                    }
                }

                if !pantry.items.isEmpty {
                    Section {
                        if filteredItems.isEmpty {
                            Text("Niets in deze categorie")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(filteredItems) { item in
                            StockRow(item: item, categoryColor: pantry.category(for: item).color) {
                                Haptics.light()
                                pantry.increase(item)
                            } onDecrease: {
                                Haptics.light()
                                pantry.consume(item)
                            }
                        }
                    } header: {
                        HStack {
                            Text(selectedCategory.map { "Voorraad — \($0.name)" } ?? "Voorraad")
                            Spacer()
                            if selectedCategory != nil {
                                Button {
                                    withAnimation { selectedCategoryID = nil }
                                } label: {
                                    Label("Filter wissen", systemImage: "xmark.circle.fill")
                                        .labelStyle(.iconOnly)
                                        .foregroundStyle(.secondary)
                                }
                                .accessibilityLabel("Categoriefilter wissen")
                            }
                        }
                    }
                }

                if !list.items.isEmpty {
                    Section("Boodschappenlijst") {
                        ForEach(list.items.prefix(5)) { item in
                            listPreviewRow(item)
                        }
                        Button {
                            appState.selectedTab = .lijst
                        } label: {
                            Label("Bekijk volledige lijst", systemImage: "chevron.right")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                }
            }
            .navigationTitle("Voorraad")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    NavigationLink {
                        InventoryView(category: nil)
                    } label: {
                        Image(systemName: "square.grid.2x2")
                    }
                    .accessibilityLabel("Inventaris")
                    Button {
                        isScanning = true
                    } label: {
                        Image(systemName: "barcode.viewfinder")
                    }
                    .accessibilityLabel("Scannen en inboeken in voorraad")
                    Button {
                        isShowingAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            // Scannen = inboeken in de voorraad (issue #8).
            .scanToBookIn(isScanning: $isScanning)
            .sheet(isPresented: $isShowingAddSheet) {
                AddStockSheet()
            }
            .sheet(isPresented: $isShowingCategoryManager) {
                CategoryManagerSheet()
            }
            .overlay {
                if pantry.items.isEmpty {
                    ContentUnavailableView {
                        Label("Nog leeg", systemImage: "cabinet")
                    } description: {
                        Text("Scan een streepjescode of voeg handmatig een product toe met de + knop.")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(uiColor: .systemBackground))
                }
            }
        }
    }

    // MARK: - Onderdelen

    private var begroeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Goedemorgen"
        case 12..<18: return "Goedemiddag"
        default: return "Goedenavond"
        }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            let lowCount = pantry.items.filter(\.isLow).count
            let listCount = list.items.count
            if lowCount > 0 {
                ChipView(text: "\(lowCount) bijna op", color: .orange)
            }
            if listCount > 0 {
                ChipView(text: "\(listCount) op de lijst", color: .accentColor)
            }
            if lowCount == 0, !pantry.items.isEmpty {
                ChipView(text: "Alles ruim op voorraad", color: .green)
            }
        }
    }

    private var categorieGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
            ForEach(pantry.definitions) { category in
                Button {
                    Haptics.light()
                    withAnimation {
                        selectedCategoryID = CategoryFilter.toggled(
                            current: selectedCategoryID, tapped: category.id)
                    }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: category.icon)
                            .font(.title2)
                        Text(category.name)
                            .font(.caption2)
                            .lineLimit(1)
                        Text("\(count(in: category))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(tileBackground(category), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(isSelected(category) ? category.color : .clear, lineWidth: 2)
                    )
                    .foregroundStyle(.primary)
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                // Zonder eigen knopstijl activeert één tik in een `List`-rij meerdere knoppen.
                .buttonStyle(.plain)
                .accessibilityLabel("Categorie \(category.name), \(count(in: category)) producten")
                .accessibilityAddTraits(isSelected(category) ? .isSelected : [])
            }
        }
    }

    private func isSelected(_ category: CategoryDefinition) -> Bool {
        selectedCategoryID == category.id
    }

    private func tileBackground(_ category: CategoryDefinition) -> Color {
        isSelected(category) ? category.color.opacity(0.3) : category.color.opacity(0.15)
    }

    private func count(in category: CategoryDefinition) -> Int {
        pantry.items.filter { $0.categoryRaw == category.id }.count
    }

    private func listPreviewRow(_ item: ShoppingItem) -> some View {
        HStack {
            Text(item.name)
                .font(.subheadline)
            Spacer()
            if let pantryItem = pantry.item(withBarcode: item.barcode), pantryItem.isLow {
                Text(pantryItem.quantity == 0 ? "OP" : "KRITIEK")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(pantryItem.quantity == 0 ? Color.red : Color.orange, in: Capsule())
            }
        }
    }
}

/// Chip met korte statusinformatie ("3 bijna op", "5 op de lijst").
struct ChipView: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.15), in: Capsule())
    }
}

#Preview {
    let store = try! PantryStore(inMemory: true)
    store.addProduct(barcode: "8710398723456", name: "Hagelslag puur", category: .grains, quantity: 2, threshold: 2, defaultStock: 2)
    store.addProduct(barcode: "8712345678901", name: "Melk halfvol", category: .dairy, quantity: 1, threshold: 1, defaultStock: 2)
    return DashboardView()
        .environmentObject(store)
        .environmentObject(ShoppingListStore(seedItems: [
            ShoppingItem(barcode: "8710398723456", name: "Hagelslag puur")
        ]))
        .environmentObject(AppState())
}
