import SwiftUI
import UIKit

@MainActor
struct ProfileView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var confirmDelete = false
    @State private var showShare = false
    @State private var exportURL: URL?

    var body: some View {
        let t = Theme(scheme: scheme)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    profileCard(t)
                    statsRow(t)
                    settingsGroup(t)
                    aboutCard(t)
                    Button {
                        confirmDelete = true
                    } label: {
                        Text("Excluir todos os dados")
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 110)
                .padding(.top, 6)
            }
            .background(t.background.ignoresSafeArea())
            .navigationTitle("Perfil")
            .alert("Excluir todos os dados?", isPresented: $confirmDelete) {
                Button("Cancelar", role: .cancel) {}
                Button("Excluir", role: .destructive) {
                    model.deleteAllData()
                }
            } message: {
                Text("Histórico, registros e planejamento serão apagados deste dispositivo. Esta ação não pode ser desfeita.")
            }
            .sheet(isPresented: $showShare) {
                if let exportURL {
                    ShareSheet(items: [exportURL])
                }
            }
        }
    }

    private func profileCard(_ t: Theme) -> some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Brand.gradient)
                    .frame(width: 78, height: 78)
                Text(initials)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            VStack(spacing: 4) {
                Text(model.settings.name.isEmpty ? "Atleta Bzn" : model.settings.name)
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(t.primaryText)
                Text("Sua hidratação. Seu ritmo.")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            HStack(spacing: 10) {
                PillBadge(text: "Meta \(Fmt.volume(model.settings.dailyTargetMl))", tint: Brand.blue)
                PillBadge(text: "Garrafa \(Fmt.shortVolume(model.settings.bottleMl))", tint: Brand.cyan)
                if model.settings.weightKg > 0 {
                    PillBadge(text: String(format: "%.0f kg", model.settings.weightKg), tint: t.secondaryText)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .cardStyle(padding: 22)
    }

    private var initials: String {
        let parts = model.settings.name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first }.map(String.init).joined()
        return letters.isEmpty ? "B" : letters.uppercased()
    }

    private func statsRow(_ t: Theme) -> some View {
        HStack(spacing: 12) {
            StatTile(icon: "calendar", value: "\(model.settings.trainingDays.count)x", caption: "Treinos/semana")
            StatTile(icon: "target", value: "\(model.history.filter { $0.completed }.count)", caption: "Metas batidas", tint: Brand.cyan)
        }
    }

    private func settingsGroup(_ t: Theme) -> some View {
        VStack(spacing: 0) {
            row(t, icon: "gearshape.fill", title: "Configurações", subtitle: "Meta, garrafa, horários, tema", tint: Brand.blue) {
                model.showSettings = true
            }
            Divider().background(t.separator)
            row(t, icon: "square.and.arrow.up", title: "Exportar histórico", subtitle: "Arquivo CSV dos seus registros", tint: Brand.cyan) {
                exportURL = model.exportCSV()
                showShare = exportURL != nil
            }
            Divider().background(t.separator)
            row(t, icon: "heart.fill", title: "Apple Saúde", subtitle: model.settings.healthKitEnabled ? "Integração ativa" : "Integração desativada", tint: .pink) {
                toggleHealth()
            }
            Divider().background(t.separator)
            row(t, icon: "bell.badge.fill", title: "Notificações", subtitle: model.settings.notificationsEnabled ? "Ativas" : "Desativadas", tint: .orange) {
                Task { _ = await model.requestNotifications() }
            }
        }
        .cardStyle(padding: 4)
    }

    private func row(_ t: Theme, icon: String, title: String, subtitle: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap(model.settings.hapticsEnabled)
            action()
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(tint.opacity(0.14))
                        .frame(width: 38, height: 38)
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(.subheadline, design: .rounded).weight(.medium))
                        .foregroundStyle(t.primaryText)
                    Text(subtitle)
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(t.secondaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .buttonStyle(PressableStyle())
    }

    private func toggleHealth() {
        Task { @MainActor in
            if model.settings.healthKitEnabled {
                model.updateSettings { $0.healthKitEnabled = false }
                model.toast = "Integração com Apple Saúde desativada"
            } else {
                let granted = await HealthKitService.shared.requestAuthorization()
                model.updateSettings { $0.healthKitEnabled = granted }
                model.toast = granted ? "Apple Saúde conectada" : "Permissão não concedida"
            }
        }
    }

    private func aboutCard(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "drop.fill")
                    .foregroundStyle(Brand.blue)
                Text("Bzn Water")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(t.primaryText)
                Spacer()
                Text("v1.0")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            Text("Sua hidratação. Seu ritmo. Ferramenta de organização pessoal — não substitui orientação médica. Necessidades de hidratação variam individualmente.")
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(t.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cardStyle()
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
