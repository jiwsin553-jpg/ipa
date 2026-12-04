import SwiftUI

@MainActor
struct SettingsSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    private var deadlineBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: model.settings.deadlineHour,
                                     minute: model.settings.deadlineMinute,
                                     second: 0, of: Date()) ?? Date()
            },
            set: { date in
                model.updateSettings {
                    $0.deadlineHour = Calendar.current.component(.hour, from: date)
                    $0.deadlineMinute = Calendar.current.component(.minute, from: date)
                }
            }
        )
    }

    private var wakeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: model.settings.wakeHour,
                                     minute: model.settings.wakeMinute,
                                     second: 0, of: Date()) ?? Date()
            },
            set: { model.setWakeRoutine($0) }
        )
    }

    var body: some View {
        let t = Theme(scheme: scheme)
        NavigationStack {
            Form {
                Section("Identidade") {
                    TextField("Nome ou apelido", text: Binding(
                        get: { model.settings.name },
                        set: { v in model.updateSettings { $0.name = v } }
                    ))
                }

                Section {
                    stepper("Meta diária", value: model.settings.dailyTargetMl, range: 4000...8000, step: 100, suffix: "mL") { v in
                        model.updateSettings { $0.dailyTargetMl = v }
                    }
                    stepper("Capacidade da garrafa", value: model.settings.bottleMl, range: 200...3000, step: 50, suffix: "mL") { v in
                        model.updateSettings { $0.bottleMl = v }
                    }
                    stepper("Água por etapa", value: model.settings.preferredStepMl, range: 100...1000, step: 50, suffix: "mL") { v in
                        model.updateSettings { $0.preferredStepMl = v }
                    }
                    stepper("Intervalo entre etapas", value: model.settings.restIntervalMinutes, range: 0...120, step: 5, suffix: "min") { v in
                        model.updateSettings { $0.restIntervalMinutes = v }
                    }
                } header: {
                    Text("Hidratação")
                } footer: {
                    Text("Uma meta única para todos os dias. O app limita a distribuição a um ritmo seguro e redistribui o restante quando o tempo é curto.")
                }

                Section("Horários") {
                    DatePicker("Costumo acordar", selection: wakeBinding, displayedComponents: [.hourAndMinute])
                    DatePicker("Limite para concluir", selection: deadlineBinding, displayedComponents: [.hourAndMinute])
                    Button("Acabei de acordar agora") {
                        model.setWakeNow()
                    }
                }

                Section("Registro rápido") {
                    ForEach(model.settings.quickAmounts.indices, id: \.self) { index in
                        HStack {
                            Text("Botão \(index + 1)")
                            Spacer()
                            Stepper("\(model.settings.quickAmounts[index]) mL", value: Binding(
                                get: { model.settings.quickAmounts[index] },
                                set: { v in model.updateSettings { $0.quickAmounts[index] = max(50, min(1000, v)) } }
                            ), in: 50...1000, step: 50)
                        }
                    }
                }

                Section("Notificações") {
                    Toggle("Lembretes de hidratação", isOn: Binding(
                        get: { model.settings.notificationsEnabled },
                        set: { v in
                            if v {
                                Task { _ = await model.requestNotifications() }
                            } else {
                                model.updateSettings { $0.notificationsEnabled = false }
                                NotificationService.shared.cancelAll()
                            }
                        }
                    ))
                    Toggle("Som", isOn: Binding(
                        get: { model.settings.soundEnabled },
                        set: { v in model.updateSettings { $0.soundEnabled = v } }
                    ))
                    Stepper("Antecedência do aviso: \(model.settings.notificationLeadMinutes) min", value: Binding(
                        get: { model.settings.notificationLeadMinutes },
                        set: { v in model.updateSettings { $0.notificationLeadMinutes = v } }
                    ), in: 5...60, step: 5)
                    Toggle("Feedback háptico", isOn: Binding(
                        get: { model.settings.hapticsEnabled },
                        set: { v in model.updateSettings { $0.hapticsEnabled = v } }
                    ))
                    if model.settings.notificationsPaused {
                        Button("Reativar lembretes agora") {
                            model.resumeNotifications()
                        }
                    } else {
                        Menu("Pausar lembretes") {
                            Button("Por 1 hora") { model.pauseNotifications(hours: 1) }
                            Button("Por 2 horas") { model.pauseNotifications(hours: 2) }
                            Button("Até amanhã") { model.pauseNotifications(hours: 12) }
                        }
                    }
                }

                Section("Períodos de silêncio") {
                    Toggle("Silenciar lembretes", isOn: Binding(
                        get: { model.settings.quietHoursEnabled },
                        set: { v in model.updateSettings { $0.quietHoursEnabled = v } }
                    ))
                    if model.settings.quietHoursEnabled {
                        Stepper("Início: \(model.settings.quietStartHour)h", value: Binding(
                            get: { model.settings.quietStartHour },
                            set: { v in model.updateSettings { $0.quietStartHour = v } }
                        ), in: 0...23)
                        Stepper("Fim: \(model.settings.quietEndHour)h", value: Binding(
                            get: { model.settings.quietEndHour },
                            set: { v in model.updateSettings { $0.quietEndHour = v } }
                        ), in: 0...23)
                        Text("Lembretes que cairiam nesse intervalo são movidos para o fim do silêncio.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Aparência") {
                    Picker("Tema", selection: Binding(
                        get: { model.settings.theme },
                        set: { v in model.updateSettings { $0.theme = v } }
                    )) {
                        ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Dados") {
                    Button("Refazer configuração inicial") {
                        model.settingsStore.update {
                            $0.onboardingDone = false
                            $0.planGenerated = false
                        }
                        dismiss()
                        model.showOnboarding = true
                    }
                    Button("Excluir todos os registros", role: .destructive) {
                        model.deleteAllData()
                    }
                }

                Section {
                    Text("Seu ritmo, sua hidratação. Este app não substitui orientação médica.")
                        .font(.caption)
                        .foregroundStyle(t.secondaryText)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground(t)
            .navigationTitle("Configurações")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Concluir") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func stepper(_ title: String, value: Int, range: ClosedRange<Int>, step: Int, suffix: String, onChange: @escaping (Int) -> Void) -> some View {
        Stepper(value: Binding(
            get: { value },
            set: { newValue in onChange(newValue) }
        ), in: range, step: step) {
            HStack {
                Text(title)
                Spacer()
                Text(suffix == "mL" ? Fmt.volume(value) : "\(value) \(suffix)")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
