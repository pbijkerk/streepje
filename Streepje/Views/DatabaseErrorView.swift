import SwiftUI

/// Foutscherm als de voorraaddatabase niet kan worden geopend (#28). De app wijzigt dan niets.
struct DatabaseErrorView: View {
    let errorCode: String

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundStyle(.orange)
                Text("Je voorraad kan niet worden geopend")
                    .font(.title2.weight(.bold))
                Text("Streepje heeft je gegevens niet gewist of verplaatst.")
                Text("Verwijder de app niet. Daarmee verlies je gegevens die alleen op dit toestel staan.")
                    .fontWeight(.semibold)
                Text("Sluit de app helemaal af en open haar opnieuw. Lukt het dan nog niet, wacht dan op een update.")
                Text("Foutcode: \(errorCode)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .multilineTextAlignment(.center)
            .padding(32)
        }
    }
}

#Preview {
    DatabaseErrorView(errorCode: "SwiftData.SwiftDataError 1")
}
