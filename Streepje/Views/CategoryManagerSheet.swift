import SwiftUI

/// Beheer van categorieën: toevoegen, hernoemen (naam/icoon/kleur) en verwijderen.
///
/// De vaste zeven zijn hier ook aanpasbaar; producten uit een verwijderde
/// categorie gaan automatisch naar Huishoudelijk & Verzorging.
/// Wijzigingen synchroniseren via CloudKit (privé-database).
struct CategoryManagerSheet: View {
    @EnvironmentObject var pantry: PantryStore
    @Environment(\.dismiss) private var dismiss

    @State private var editingCategory: Category?
    @State private var isAddingCategory = false
    @State private var isConfirmingDelete = false
    @State private var categoryPendingDelete: Category?

    var body: some View {
        NavigationStack {
            List {
                ForEach(pantry.categories, id: \.persistentModelID) { category in
                    Button {
                        editingCategory = category
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: category.icon)
                                .foregroundStyle(CategoryPalette.color(named: category.colorName))
                                .frame(width: 32, height: 32)
                                .background(CategoryPalette.color(named: category.colorName).opacity(0.15), in: Circle())
                            Text(category.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .navigationTitle("Categorieën")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Gereed") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        isAddingCategory = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Categorie toevoegen")
                }
            }
            .sheet(item: $editingCategory) { category in
                CategoryEditSheet(category: category)
            }
            .sheet(isPresented: $isAddingCategory) {
                CategoryEditSheet(category: nil)
            }
            .confirmationDialog(
                "\"\(categoryPendingDelete?.name ?? "")\" verwijderen?",
                isPresented: $isConfirmingDelete,
                titleVisibility: .visible
            ) {
                Button("Verwijderen", role: .destructive) {
                    if let category = categoryPendingDelete {
                        pantry.deleteCategory(category)
                    }
                }
                Button("Annuleren", role: .cancel) {}
            } message: {
                Text("Producten in deze categorie gaan naar Huishoudelijk & Verzorging. De wijziging synchroniseert naar je andere apparaten.")
            }
        }
    }
}

/// Nieuwe of bestaande categorie bewerken: naam, icoon en kleur.
/// `category == nil` betekent: nieuwe categorie aanmaken.
struct CategoryEditSheet: View {
    @EnvironmentObject var pantry: PantryStore
    @Environment(\.dismiss) private var dismiss

    let category: Category?

    @State private var name = ""
    @State private var icon = "tag"
    @State private var colorName = "teal"
    @State private var didLoad = false

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Naam") {
                    TextField("Bijv. Dranken", text: $name)
                }
                Section("Icoon") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: 12) {
                        ForEach(CategoryIcons.all, id: \.self) { symbol in
                            Button {
                                icon = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.title3)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        icon == symbol
                                            ? CategoryPalette.color(named: colorName).opacity(0.3)
                                            : Color(.tertiarySystemFill),
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .strokeBorder(icon == symbol ? CategoryPalette.color(named: colorName) : .clear, lineWidth: 2)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Icoon \(symbol)")
                            .accessibilityAddTraits(icon == symbol ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("Kleur") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 12) {
                        ForEach(CategoryPalette.all, id: \.name) { entry in
                            Button {
                                colorName = entry.name
                            } label: {
                                Circle()
                                    .fill(entry.color)
                                    .frame(width: 36, height: 36)
                                    .overlay(
                                        Circle().strokeBorder(.primary.opacity(0.1), lineWidth: 1)
                                    )
                                    .overlay {
                                        if colorName == entry.name {
                                            Image(systemName: "checkmark")
                                                .foregroundStyle(.white)
                                                .font(.caption.weight(.bold))
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Kleur \(entry.name)")
                            .accessibilityAddTraits(colorName == entry.name ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(category == nil ? "Nieuwe categorie" : "Categorie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleren") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Opslaan") { save() }
                        .disabled(!isValid)
                }
            }
            .onAppear {
                guard let category, !didLoad else { return }
                name = category.name
                icon = category.icon
                colorName = category.colorName
                didLoad = true
            }
        }
    }

    private func save() {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let category {
            pantry.updateCategory(category, name: cleanedName, icon: icon, colorName: colorName)
        } else {
            pantry.addCategory(name: cleanedName, icon: icon, colorName: colorName)
        }
        dismiss()
    }
}

#Preview {
    CategoryManagerSheet()
        .environmentObject(try! PantryStore(inMemory: true))
}
