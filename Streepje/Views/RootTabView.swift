import SwiftUI

/// Globale app-status: welke tab is geselecteerd en of de scanner open is.
@MainActor
final class AppState: ObservableObject {
    enum Tab {
        case voorraad
        case lijst
    }

    @Published var selectedTab: Tab = .voorraad
    @Published var isScanning = false
}

/// Root: de tabs "Voorraad" en "Lijst" met een eigen onderbalk, met in het midden de
/// scanknop. De scanner en de widgetlink worden hier afgehandeld, zodat ze op beide
/// tabs hetzelfde werken.
struct RootTabView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var pantry: PantryStore
    @EnvironmentObject var list: ShoppingListStore

    @State private var isKeyboardVisible = false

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
        VStack(spacing: 0) {
            TabView(selection: $appState.selectedTab) {
                DashboardView()
                    .toolbar(.hidden, for: .tabBar)
                    .tag(AppState.Tab.voorraad)

                ShoppingListView()
                    .toolbar(.hidden, for: .tabBar)
                    .tag(AppState.Tab.lijst)
            }

            // Bij een open toetsenbord verbergen, zodat de lijst de ruimte houdt.
            if !isKeyboardVisible {
                bottomBar
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
        // Scannen = inboeken in de voorraad (issue #8).
        .scanToBookIn(isScanning: $appState.isScanning)
        // Deep link van de Lock Screen-widget: streepje://scan — scannen hoort bij
        // de voorraad, dus open de scanner op de Voorraad-tab (issue #8).
        .onOpenURL { url in
            guard url.scheme == "streepje" else { return }
            appState.selectedTab = .voorraad
            appState.isScanning = true
        }
        .alert("Opslagprobleem", isPresented: isShowingError, presenting: errorMessage) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }

    // MARK: - Onderbalk

    private var bottomBar: some View {
        HStack(spacing: 0) {
            tabButton("Voorraad", systemImage: "cabinet", tab: .voorraad)
            scanButton
            tabButton("Lijst", systemImage: "checklist", tab: .lijst)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private var scanButton: some View {
        Button {
            Haptics.light()
            appState.isScanning = true
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "barcode.viewfinder")
                    .font(.title)
                Text("Scan")
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(.white)
            .frame(width: 72, height: 72)
            .background(Color.accentColor, in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Scannen en inboeken in voorraad")
    }

    private func tabButton(_ title: String, systemImage: String, tab: AppState.Tab) -> some View {
        let isSelected = appState.selectedTab == tab
        return Button {
            appState.selectedTab = tab
        } label: {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.title3)
                Text(title)
                    .font(.caption.weight(isSelected ? .bold : .regular))
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    RootTabView()
        .environmentObject(AppState())
        .environmentObject(ShoppingListStore(seedItems: []))
        .environmentObject(try! PantryStore(inMemory: true))
}
