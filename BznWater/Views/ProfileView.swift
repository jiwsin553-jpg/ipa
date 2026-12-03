import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
struct ProfileView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var confirmDelete = false
    @State private var showShare = false
    @State private var showImporter = false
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
            .screenBackground(t)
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
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                if case .success(let url) = result {
                    model.importBackup(from: url)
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
            StatTile(icon: "flame.fill", value: "\(model.currentStreak)", caption: "Dias seguidos", tint: .orange)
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
                if let url = model.exportCSV() {
                    exportURL = url
                    showShare = true
                } else {
                    model.toast = "Não foi possível exportar o histórico."
                }
            }
            Divider().background(t.separator)
            row(t, icon: "externaldrive.fill.badge.checkmark", title: "Backup completo", subtitle: "Histórico e ajustes em JSON", tint: Brand.violet) {
                if let url = model.exportBackup() {
                    exportURL = url
                    showShare = true
                } else {
                    model.toast = "Não foi possível gerar o backup."
                }
            }
            Divider().background(t.separator)
            row(t, icon: "arrow.down.doc.fill", title: "Restaurar backup", subtitle: "Importar um arquivo .json", tint: Brand.mint) {
                showImporter = true
            }
            Divider().background(t.separator)
            row(t, icon: "heart.fill", title: "Apple Saúde", subtitle: model.settings.healthKitEnabled ? "Integração ativa" : "Integração desativada", tint: .pink) {
                toggleHealth()
            }
            Divider().background(t.separator)
            row(t, icon: "bell.badge.fill", title: "Notificações", subtitle: model.settings.notificationsEnabled ? "Ativas" : "Desativadas", tint: .orange) {
                Task { _ = await model.requestNotifications() }
            }
            Divider().background(t.separator)
            widgetRow(t)
        }
        .cardStyle(padding: 4)
    }

    private func widgetRow(_ t: Theme) -> some View {
        Menu {
            ForEach(WidgetStyle.allCases) { style in
                Button {
                    Haptics.tap(model.settings.hapticsEnabled)
                    model.updateSettings { $0.widgetStyle = style }
                } label: {
                    if model.settings.resolvedWidgetStyle == style {
                        Label(style.label, systemImage: "checkmark")
                    } else {
                        Text(style.label)
                    }
                }
            }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Brand.violet.opacity(0.14))
                        .frame(width: 38, height: 38)
                    Image(systemName: "rectangle.3.group.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Brand.violet)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Widget")
                        .font(.system(.subheadline, design: .rounded).weight(.medium))
                        .foregroundStyle(t.primaryText)
                    Text(model.settings.resolvedWidgetStyle.detail)
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(t.secondaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .accessibilityLabel("Estilo do widget: \(model.settings.resolvedWidgetStyle.label)")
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

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "v\(short) (\(build))"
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
                Text(appVersion)
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            Text("Ferramenta de organização pessoal. Não substitui orientação médica.")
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
