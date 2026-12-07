import LocalAuthentication
import SwiftUI

enum AppTab: Hashable { case dashboard, diary }

@main
@MainActor
struct KalIAApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var phase
    @State private var tab = AppTab.dashboard
    @State private var unlocked = false
    @State private var authError: String?

    var body: some Scene {
        WindowGroup {
            Group {
                if let error = model.bootError {
                    VStack(spacing: 16) {
                        EmptyPanel(title: "Não foi possível abrir o Kal IA", detail: error, symbol: "externaldrive.badge.exclamationmark")
                        Button("Tentar novamente") { model.reload() }.buttonStyle(KalAction())
                    }.padding(24)
                } else if model.data.settings.locked && !unlocked {
                    VStack(spacing: 20) {
                        Image("Mark").resizable().scaledToFit().frame(width: 84).accessibilityHidden(true)
                        Text("Kal IA bloqueado").font(.title.bold())
                        Button("Desbloquear") { authenticate() }.buttonStyle(KalAction())
                        if let authError { Text(authError).foregroundStyle(.secondary) }
                    }.padding(24)
                } else {
                    TabView(selection: $tab) {
                        NavigationStack { DashboardView() }
                            .tabItem { Label("Hoje", systemImage: "camera") }.tag(AppTab.dashboard)
                        NavigationStack { DiaryView() }
                            .tabItem { Label("Histórico", systemImage: "clock") }.tag(AppTab.diary)
                    }
                }
            }
            .onChange(of: phase) { if $0 == .background { unlocked = false } }
            .onOpenURL { url in
                guard url.scheme == "kalia" else { return }
                model.day = Calendar.current.startOfDay(for: .now)
                if url.host == "diario" { tab = .diary }
                else { tab = .dashboard }
            }
            .alert("Kal IA", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.errorMessage ?? "")
            }
            .environmentObject(model)
            .environment(\.locale, Locale(identifier: "pt_BR"))
            .tint(Palette.interactive)
            .preferredColorScheme(model.data.settings.theme == .automatic ? nil : (model.data.settings.theme == .dark ? .dark : .light))
        }
    }

    private func authenticate() {
        Task {
            do {
                unlocked = try await DeviceLock.verify()
                authError = nil
            } catch { authError = error.localizedDescription }
        }
    }
}
