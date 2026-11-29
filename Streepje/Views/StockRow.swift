import SwiftUI

/// Eén rij in de voorraadlijst: categoriedot, naam met status of categorie en grote
/// +/− knoppen. Een tik op de rest van de regel opent het product.
struct StockRow: View {
    let item: PantryItem
    /// Kleur van de categoriedot; de caller resolvedt die via de store,
    /// zodat ook zelfgemaakte categorieën hun eigen kleur krijgen.
    var categoryColor: Color = CategoryDefinition.household.color
    let subtitle: String
    var onOpen: () -> Void
    var onIncrease: () -> Void
    var onDecrease: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            // In een `List`-rij heeft elke knop een eigen knopstijl nodig; anders
            // activeert één tik meerdere knoppen.
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(categoryColor)
                        .frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.body)
                            .lineLimit(2)
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(item.isLow ? Color.orange : Color.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.name), \(subtitle)")
            .accessibilityHint("Opent het product")

            stepButton("minus", label: "Eén minder: \(item.name)", action: onDecrease)
                .disabled(item.quantity <= 0)

            Text("\(item.quantity)")
                .monospacedDigit()
                .font(.body.weight(.semibold))
                .frame(minWidth: 28)
                .accessibilityLabel("Aantal \(item.quantity)")

            stepButton("plus", label: "Eén meer: \(item.name)", action: onIncrease)
        }
    }

    private func stepButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(Color(uiColor: .secondarySystemFill), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

#Preview("Ruim voldoende") {
    sampleRow(quantity: 3, threshold: 1, subtitle: "Granen & Pasta")
}

#Preview("Bijna op") {
    sampleRow(quantity: 1, threshold: 2, subtitle: "Bijna op")
}

#Preview("Op") {
    sampleRow(quantity: 0, threshold: 1, subtitle: "Staat op de lijst")
}

private func sampleRow(quantity: Int, threshold: Int, subtitle: String) -> some View {
    StockRow(
        item: PantryItem(
            barcode: "8710398723456",
            name: "Hagelslag puur",
            categoryID: "grains",
            quantity: quantity,
            threshold: threshold,
            defaultStock: 2
        ),
        subtitle: subtitle,
        onOpen: {},
        onIncrease: {},
        onDecrease: {}
    )
    .padding()
}
