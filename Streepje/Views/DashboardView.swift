import SwiftUI

/// Voorraadscherm ("Voorraad"-tab): zoeken, filteren en de voorraad met "Bijna op"
/// bovenaan. Een tik op een regel opent het product.
struct DashboardView: View {
    @EnvironmentObject var pantry: PantryStore
    @EnvironmentObject var list: ShoppingListStore
    @EnvironmentObject var appState: AppState

    @State private var query = ""
    @State private var chosenFilter: StockFilter = .all
    @State private var hold = StockHold()
    @State private var detailItem: PantryItem?
    @State private var addRequest: AddRequest?
    @State private var isShowingCategoryManager = false

    /// Opent het scherm voor handmatig toevoegen, eventueel met een naam alvast ingevuld.
    private struct AddRequest: Identifiable {
        let id = UUID()
        var name = ""
    }

    private var filter: StockFilter {
        StockOverview.validated(chosenFilter, definitions: pantry.definitions)
    }

    private var searchTerm: String {
        StockOverview.cleaned(query)
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Voorraad")
                .searchable(
                    text: $query,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Zoek in je voorraad"
                )
                .toolbar {
                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        Button {
                            addRequest = AddRequest()
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Product handmatig toevoegen")
                        Menu {
                            Button {
                                isShowingCategoryManager = true
                            } label: {
                                Label("Categorieën beheren", systemImage: "tag")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("Meer")
                    }
                }
                .sheet(item: $detailItem, onDismiss: { hold.clear() }) { item in
                    ProductDetailSheet(item: item)
                }
                .sheet(item: $addRequest) { request in
                    AddStockSheet(initialName: request.name)
                }
                .sheet(isPresented: $isShowingCategoryManager) {
                    CategoryManagerSheet()
                }
                .onChange(of: appState.selectedTab) { _, _ in
                    hold.clear()
                }
                .onChange(of: query) { _, _ in
                    hold.clear()
                }
        }
    }

    // MARK: - Onderdelen

    @ViewBuilder
    private var content: some View {
        if pantry.items.isEmpty {
            emptyStock
        } else if searchTerm.isEmpty {
            overview
        } else {
            searchResults
        }
    }

    private var overview: some View {
        let sections = StockOverview.sections(items: pantry.items, filter: filter, hold: hold)
        return List {
            Section {
                filterChips
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            if sections.isEmpty {
                Text(filter == .low ? "Niets is bijna op" : "Niets in deze categorie")
                    .foregroundStyle(.secondary)
            }
            if !sections.low.isEmpty {
                Section("Bijna op") {
                    rows(sections.low)
                }
            }
            if !sections.others.isEmpty {
                Section(sections.low.isEmpty ? "Alle producten · A–Z" : "Overige producten · A–Z") {
                    rows(sections.others)
                }
            }
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        let results = StockOverview.search(query, in: pantry.items)
        if results.isEmpty {
            nothingFound
        } else {
            List {
                Section("Gevonden") {
                    rows(results)
                }
            }
        }
    }

    private func rows(_ items: [PantryItem]) -> some View {
        ForEach(items) { item in
            let category = pantry.category(for: item)
            StockRow(
                item: item,
                categoryColor: category.color,
                subtitle: StockOverview.subtitle(
                    for: item,
                    categoryName: category.name,
                    isOnList: list.items.contains { $0.barcode == item.barcode }
                ),
                onOpen: {
                    detailItem = item
                },
                onIncrease: {
                    Haptics.light()
                    hold.hold(item)
                    pantry.increase(item)
                },
                onDecrease: {
                    Haptics.light()
                    hold.hold(item)
                    pantry.consume(item)
                }
            )
        }
    }

    private var filterChips: some View {
        let lowCount = pantry.items.filter(\.isLow).count
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Alles", for: .all)
                if lowCount > 0 || filter == .low {
                    chip("Bijna op · \(lowCount)", for: .low)
                }
                ForEach(StockOverview.filterCategories(pantry.definitions, items: pantry.items, selected: filter)) { category in
                    chip(category.name, for: .category(category.id))
                }
            }
        }
    }

    private func chip(_ title: String, for value: StockFilter) -> some View {
        let isSelected = filter == value
        return Button {
            Haptics.light()
            hold.clear()
            chosenFilter = filter.toggled(value)
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? Color(uiColor: .systemBackground) : Color.primary)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(
                    isSelected ? Color.primary : Color(uiColor: .secondarySystemGroupedBackground),
                    in: Capsule()
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var emptyStock: some View {
        ContentUnavailableView {
            Label("Nog niets in huis", systemImage: "cabinet")
        } description: {
            Text("Scan de streepjescode van een product. Het staat daarna in je voorraad.")
        } actions: {
            Button("Scan je eerste product") {
                appState.isScanning = true
            }
            .buttonStyle(.borderedProminent)
            Button("Voeg handmatig toe") {
                addRequest = AddRequest()
            }
        }
    }

    private var nothingFound: some View {
        ContentUnavailableView {
            Label("Niet gevonden", systemImage: "magnifyingglass")
        } description: {
            Text("“\(searchTerm)” staat niet in je voorraad.")
        } actions: {
            Button("Voeg toe aan voorraad") {
                addRequest = AddRequest(name: searchTerm)
            }
            .buttonStyle(.borderedProminent)
            Button("Zet op de boodschappenlijst") {
                list.add(barcode: "", name: searchTerm)
                appState.selectedTab = .lijst
            }
        }
    }
}

#Preview {
    let store = try! PantryStore(inMemory: true)
    store.addProduct(barcode: "8710398723456", name: "Hagelslag puur", category: .grains, quantity: 2, threshold: 2, defaultStock: 2)
    store.addProduct(barcode: "8712345678901", name: "Melk halfvol", category: .dairy, quantity: 0, threshold: 1, defaultStock: 2)
    return DashboardView()
        .environmentObject(store)
        .environmentObject(ShoppingListStore(seedItems: [
            ShoppingItem(barcode: "8712345678901", name: "Melk halfvol")
        ]))
        .environmentObject(AppState())
}
