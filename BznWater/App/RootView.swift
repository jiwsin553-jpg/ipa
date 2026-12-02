import SwiftUI
import UIKit

@MainActor
struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let t = Theme(scheme: scheme)
        ZStack {
            TabView(selection: $model.selectedTab) {
                DashboardView()
                    .tabItem { Label("Início", systemImage: "house.fill") }
                    .tag(0)

                PlanningView()
                    .tabItem { Label("Planejamento", systemImage: "list.bullet.rectangle.portrait.fill") }
                    .tag(1)

                WorkoutView()
                    .tabItem { Label("Treino", systemImage: "dumbbell.fill") }
                    .tag(2)

                HistoryView()
                    .tabItem { Label("Histórico", systemImage: "chart.bar.xaxis") }
                    .tag(3)

                ProfileView()
                    .tabItem { Label("Perfil", systemImage: "person.fill") }
                    .tag(4)
            }
            .tint(Brand.blue)
            .onAppear { configureTabBar(scheme) }
            .onChange(of: scheme) { configureTabBar($0) }

            if model.showOnboarding {
                OnboardingView()
                    .environmentObject(model)
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .background(t.background.ignoresSafeArea())
        .sheet(isPresented: $model.showSettings) {
            SettingsSheet()
                .environmentObject(model)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                model.reload()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .bznNavigate)) { note in
            guard let raw = note.object as? String, let dest = AppRouter.Destination(rawValue: raw) else { return }
            switch dest {
            case .dashboard: model.selectedTab = 0
            case .planning: model.selectedTab = 1
            case .workout: model.selectedTab = 2
            case .history: model.selectedTab = 3
            case .profile: model.selectedTab = 4
            }
        }
        .overlay(alignment: .top) {
            if let toast = model.toast, model.showOnboarding == false, model.selectedTab != 0 {
                ToastView(text: toast)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
                            withAnimation { model.toast = nil }
                        }
                    }
            }
        }
    }

    private func configureTabBar(_ scheme: ColorScheme) {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(scheme == .dark ? Brand.deepNavy : Brand.lightBg)
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
}
