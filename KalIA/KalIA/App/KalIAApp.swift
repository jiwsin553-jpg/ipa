import LocalAuthentication
import SwiftUI

enum AppTab: Hashable { case dashboard, diary, planner, progress, more }

@main
@MainActor
struct KalIAApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab = AppTab.dashboard
    @State private var showSplash = true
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
                } else if let profile = model.data.profile {
                    TabView(selection: $tab) {
                        NavigationStack { DashboardView(profile: profile, tab: $tab) }
                            .tabItem { Label("Hoje", systemImage: "circle.dotted.circle") }.tag(AppTab.dashboard)
                        NavigationStack { DiaryView() }
                            .tabItem { Label("Diário", systemImage: "book.closed") }.tag(AppTab.diary)
                        NavigationStack { PlannerView() }
                            .tabItem { Label("Plano", systemImage: "calendar") }.tag(AppTab.planner)
                        NavigationStack { ProgressViewScreen() }
                            .tabItem { Label("Evolução", systemImage: "chart.xyaxis.line") }.tag(AppTab.progress)
                        NavigationStack { SettingsView() }
                            .tabItem { Label("Mais", systemImage: "ellipsis.circle") }.tag(AppTab.more)
                    }
                } else {
                    NavigationStack { ProfileEditor(profile: UserProfile(), onboarding: true) }
                }
            }
            .overlay {
                if showSplash {
                    ZStack {
                        Palette.ink.ignoresSafeArea()
                        PulsingLogo(reduceMotion: reduceMotion)
                    }.accessibilityHidden(true).transition(.opacity)
                }
            }
            .task {
                try? await Task.sleep(nanoseconds: reduceMotion ? 0 : 450_000_000)
                if reduceMotion { showSplash = false }
                else { withAnimation(.easeOut(duration: 0.24)) { showSplash = false } }
            }
            .onChange(of: phase) { if $0 == .background { unlocked = false } }
            .onOpenURL { url in
                guard url.scheme == "kalia" else { return }
                model.day = Calendar.current.startOfDay(for: .now)
                if url.host == "plano" { tab = .planner }
                else if url.host == "diario" { tab = .diary }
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

private struct PulsingLogo: View {
    let reduceMotion: Bool
    @State private var shown = false
    var body: some View {
        Image("Mark").resizable().scaledToFit().frame(width: 100)
            .scaleEffect(shown || reduceMotion ? 1 : 0.78)
            .opacity(shown || reduceMotion ? 1 : 0.45)
            .onAppear { withAnimation(.easeOut(duration: 0.38)) { shown = true } }
    }
}
