import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var document: ExportDocument?
    @State private var exporting = false
    @State private var exportType = UTType.json
    @State private var importPicker = false
    @State private var pendingRestore: Data?
    @State private var confirmErase = false
    @State private var verifying = false

    var body: some View {
        List {
            Section("Kal IA") {
                if let profile = model.data.profile {
                    NavigationLink("Perfil e metas") { ProfileEditor(profile: profile) }
                }
                NavigationLink("Bzn Coach") { CoachView() }
                NavigationLink("Receitas") { RecipeLibraryView() }
                NavigationLink("Categorias de refeição") { MealCategoriesView() }
                NavigationLink("Lembretes") { ReminderEditor(settings: model.data.settings) }
                Picker("Tema", selection: preference(\.theme)) { ForEach(Theme.allCases) { Text($0.rawValue).tag($0) } }
            }
            Section("Privacidade") {
                Toggle("Consultar Open Food Facts", isOn: preference(\.onlineBarcode))
                Text("Ao habilitar, o aplicativo envia o código do produto ao Open Food Facts quando o produto não está no catálogo local.").font(.footnote)
                Toggle("Bloqueio com Face ID ou código", isOn: Binding(get: { model.data.settings.locked }, set: setLock))
                    .disabled(verifying)
            }
            Section("Dados locais") {
                Button("Exportar diário em CSV") { export(.commaSeparatedText) }
                Button("Exportar backup JSON") { export(.json) }
                Text("O backup JSON inclui perfil, diário e fotos. Escolha onde deseja salvar o arquivo.").font(.footnote)
                Button("Restaurar backup JSON") { importPicker = true }
                Button("Excluir todos os dados", role: .destructive) { confirmErase = true }
            }
            Section("Conquistas") {
                Toggle("Mostrar conquistas", isOn: preference(\.achievements))
                if model.data.settings.achievements {
                    ForEach(achievements, id: \.title) { achievement in
                        Label(achievement.title, systemImage: achievement.finished ? "medal.fill" : "medal")
                            .foregroundStyle(achievement.finished ? Palette.interactive : .secondary)
                            .accessibilityValue(achievement.finished ? "Concluída" : "Em andamento")
                    }
                }
            }
            Section("Fontes") {
                if let taco = URL(string: "https://nepa.unicamp.br/tabela-brasileira-de-composicao-de-alimentos-4a-edicao/"),
                   let license = URL(string: "https://opendatacommons.org/licenses/odbl/1-0/") {
                    Link("TACO · NEPA/UNICAMP, 4ª edição (2011)", destination: taco)
                    Link("Open Food Facts · ODbL", destination: license)
                }
            }
        }
        .navigationTitle("Mais")
        .fileExporter(isPresented: $exporting, document: document, contentType: exportType,
                      defaultFilename: exportType == .json ? "KalIA-backup" : "KalIA-diario") { result in
            if case let .failure(error) = result { model.errorMessage = error.localizedDescription }
            document = nil
        }
        .fileImporter(isPresented: $importPicker, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let secured = url.startAccessingSecurityScopedResource()
                defer { if secured { url.stopAccessingSecurityScopedResource() } }
                let bytes = try Data(contentsOf: url)
                _ = try LocalStore.decode(bytes)
                pendingRestore = bytes
            } catch { model.errorMessage = error.localizedDescription }
        }
        .confirmationDialog("Restaurar e substituir dados locais?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }), presenting: pendingRestore) { bytes in
            Button("Restaurar", role: .destructive) {
                model.restore(bytes)
                syncReminders()
            }
        }
        .confirmationDialog("Excluir todos os dados locais?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Excluir tudo", role: .destructive) {
                if model.update({ $0 = AppData() }) {
                    let center = UNUserNotificationCenter.current()
                    center.removeAllPendingNotificationRequests()
                    center.removeAllDeliveredNotifications()
                }
            }
        }
    }

    private func preference<T>(_ key: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { model.data.settings[keyPath: key] }, set: { value in
            model.update { $0.settings[keyPath: key] = value }
        })
    }

    private func setLock(_ enabled: Bool) {
        verifying = true
        Task {
            defer { verifying = false }
            do {
                guard try await DeviceLock.verify() else { return }
                model.update { $0.settings.locked = enabled }
            } catch { model.errorMessage = error.localizedDescription }
        }
    }

    private func export(_ type: UTType) {
        do {
            let bytes = type == .json ? try JSONEncoder().encode(model.data) : Data(model.data.csv().utf8)
            document = ExportDocument(data: bytes)
            exportType = type
            exporting = true
        } catch { model.errorMessage = error.localizedDescription }
    }

    private func syncReminders() {
        Task {
            do { try await ReminderService.apply(model.data.settings) }
            catch { model.errorMessage = error.localizedDescription }
        }
    }

    private var achievements: [AchievementStatus] {
        let days = Set(model.data.meals.map { Calendar.current.startOfDay(for: $0.date) })
        let plannedDays = Set(model.data.plan.map { Calendar.current.startOfDay(for: $0.date) })
        return [AchievementStatus(title: "Primeira refeição", finished: !model.data.meals.isEmpty),
                AchievementStatus(title: "Primeira receita", finished: !model.data.recipes.isEmpty),
                AchievementStatus(title: "Sete dias de acompanhamento", finished: days.count >= 7),
                AchievementStatus(title: "Planejamento semanal", finished: plannedDays.count >= 7)]
    }
}

private struct AchievementStatus {
    var title: String
    var finished: Bool
}

private struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw StoreError.invalidData }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

private struct ReminderEditor: View {
    @EnvironmentObject private var model: AppModel
    @State var settings: Preferences
    @State private var saving = false

    var body: some View {
        Form {
            Section("Horário silencioso") {
                Toggle("Ativar horário silencioso", isOn: $settings.silent)
                if settings.silent {
                    TimeField(title: "Início", minute: $settings.silentStart)
                    TimeField(title: "Fim", minute: $settings.silentEnd)
                }
            }
            ForEach($settings.reminders) { $reminder in
                Section(reminder.title) {
                    Toggle("Ativar", isOn: $reminder.enabled)
                    if reminder.enabled {
                        TimeField(title: "Horário", minute: $reminder.minute)
                        Picker("Frequência", selection: $reminder.weekday) {
                            Text("Todos os dias").tag(0)
                            ForEach(Array(Calendar.current.weekdaySymbols.enumerated()), id: \.offset) { item in
                                Text(item.element.capitalized).tag(item.offset + 1)
                            }
                        }
                        if ReminderService.request(for: reminder, settings: settings) == nil {
                            Text("Este lembrete cai no horário silencioso e não será agendado.").font(.footnote)
                        }
                    }
                }
            }
            Button("Salvar lembretes") {
                let updated = settings
                saving = true
                Task {
                    defer { saving = false }
                    do {
                        try await ReminderService.apply(updated)
                        if model.update({
                            $0.settings.reminders = updated.reminders
                            $0.settings.silent = updated.silent
                            $0.settings.silentStart = updated.silentStart
                            $0.settings.silentEnd = updated.silentEnd
                        }) { confirmationFeedback() }
                        else { try? await ReminderService.apply(model.data.settings) }
                    } catch { model.errorMessage = error.localizedDescription }
                }
            }.buttonStyle(KalAction()).disabled(saving)
        }.navigationTitle("Lembretes")
    }
}

private struct MealCategoriesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var category = ""

    var body: some View {
        Form {
            Section("Categorias atuais") {
                ForEach(model.data.settings.mealNames, id: \.self) { Text($0) }.onDelete { offsets in
                    model.update { $0.settings.mealNames.remove(atOffsets: offsets) }
                }
            }
            TextField("Nova categoria", text: $category)
            Button("Adicionar categoria") {
                let clean = category.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty, !model.data.settings.mealNames.contains(clean),
                   model.update({ $0.settings.mealNames.append(clean) }) { category = "" }
            }
        }.navigationTitle("Categorias")
    }
}
