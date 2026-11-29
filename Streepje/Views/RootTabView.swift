import SwiftUI

/// Globale app-status: welke tab is geselecteerd (gebruikt door o.a.
/// "Bekijk volledige lijst" op het dashboard).
@MainActor
final class AppState: ObservableObject {
    enum Tab {
        case voorraad
        case lijst
    }

    @Published var selectedTab: Tab = .voorraad
}

/// Root: twee tabs — "Voorraad" (dashboard, fase 2) en "Lijst" (de bestaande
/// boodschappenlijst).
struct RootTabView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var pantry: PantryStore
    @EnvironmentObject var list: ShoppingListStore

    private var errorMessage: String? {
        list.errorMessage ?? pantry.errorMessage
    }

    private var isShowingError: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isShown in
                guard !isShown else { return }
                if list.errorMessage != nil {
                    list.errorMessage = nil
                } else {
                    pantry.errorMessage = nil
                }
            }
        )
    }

    var body: some View {
        TabView(selection: $appState.selectedTab) {
            DashboardView()
                .tabItem {
                    Label("Voorraad", systemImage: "cabinet")
                }
                .tag(AppState.Tab.voorraad)

            ShoppingListView()
                .tabItem {
                    Label("Lijst", systemImage: "checklist")
                }
                .tag(AppState.Tab.lijst)
        }
        .alert("Opslagprobleem", isPresented: isShowingError, presenting: errorMessage) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }
}

#Preview {
    RootTabView()
        .environmentObject(AppState())
        .environmentObject(ShoppingListStore(seedItems: []))
        .environmentObject(try! PantryStore(inMemory: true))
}
