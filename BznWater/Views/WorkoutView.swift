import SwiftUI

@MainActor
struct WorkoutView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme

    private let weekdayLabels = ["D", "S", "T", "Q", "Q", "S", "S"]

    var body: some View {
        let t = Theme(scheme: scheme)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    statusCard(t)
                    configCard(t)
                    splitCard(t)
                    safetyCard(t)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 110)
                .padding(.top, 6)
            }
            .screenBackground(t)
            .navigationTitle("Musculação")
        }
    }

    // MARK: Status

    private func statusCard(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.isTrainingDay ? "Hoje é dia de treino" : "Hoje é dia de descanso")
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(t.primaryText)
                    Text("Meta de hoje: \(Fmt.volume(model.targetToday))")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                }
                Spacer()
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(Brand.blue)
            }

            if let start = model.settings.workoutStart(on: Date()) {
                HStack(spacing: 12) {
                    infoChip(t, icon: "clock", text: Fmt.time(start))
                    infoChip(t, icon: "timer", text: "\(model.settings.trainingDurationMinutes) min")
                    infoChip(t, icon: "flame", text: model.settings.trainingIntensity.label)
                }
            }
        }
        .cardStyle()
    }

    private func infoChip(_ t: Theme, icon: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12))
            Text(text).font(.system(.caption, design: .rounded).weight(.semibold))
        }
        .foregroundStyle(t.primaryText)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(t.cardElevated, in: Capsule())
    }

    // MARK: Config

    private func configCard(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Sua rotina", subtitle: "Usada para distribuir a hidratação ao redor do treino.")

            Toggle(isOn: Binding(
                get: { model.settings.trainingEnabled },
                set: { value in model.updateSettings { $0.trainingEnabled = value } }
            )) {
                Text("Modo musculação")
                    .font(.system(.subheadline, design: .rounded).weight(.medium))
                    .foregroundStyle(t.primaryText)
            }
            .tint(Brand.blue)

            if model.settings.trainingEnabled {
                divider(t)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Dias de treino")
                        .font(.system(.subheadline, design: .rounded).weight(.medium))
                        .foregroundStyle(t.primaryText)
                    HStack(spacing: 6) {
                        ForEach(0..<7, id: \.self) { index in
                            let weekday = index + 1
                            let active = model.settings.trainingDays.contains(weekday)
                            Button {
                                Haptics.selection(model.settings.hapticsEnabled)
                                model.updateSettings {
                                    if active { $0.trainingDays.remove(weekday) } else { $0.trainingDays.insert(weekday) }
                                }
                            } label: {
                                Text(weekdayLabels[index])
                                    .font(.system(.caption, design: .rounded).weight(.bold))
                                    .foregroundStyle(active ? .white : t.secondaryText)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(active ? Brand.blue : t.cardElevated)
                                    )
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel(weekdayName(weekday))
                            .accessibilityAddTraits(active ? .isSelected : [])
                        }
                    }
                    Text("\(model.settings.trainingDays.count)x por semana")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                }

                divider(t)

                HStack {
                    Text("Horário do treino")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(t.primaryText)
                    Spacer()
                    DatePicker(
                        "",
                        selection: Binding(
                            get: {
                                Calendar.current.date(bySettingHour: model.settings.trainingHour,
                                                     minute: model.settings.trainingMinute,
                                                     second: 0, of: Date()) ?? Date()
                            },
                            set: { date in
                                model.updateSettings {
                                    $0.trainingHour = Calendar.current.component(.hour, from: date)
                                    $0.trainingMinute = Calendar.current.component(.minute, from: date)
                                }
                            }
                        ),
                        displayedComponents: [.hourAndMinute]
                    )
                    .labelsHidden()
                }

                stepperRow(t, title: "Duração do treino", value: "\(model.settings.trainingDurationMinutes) min") {
                    model.updateSettings { $0.trainingDurationMinutes = max(20, $0.trainingDurationMinutes - 10) }
                } plus: {
                    model.updateSettings { $0.trainingDurationMinutes = min(180, $0.trainingDurationMinutes + 10) }
                }

                divider(t)

                HStack {
                    Text("Intensidade")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(t.primaryText)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { model.settings.trainingIntensity },
                        set: { v in model.updateSettings { $0.trainingIntensity = v } }
                    )) {
                        ForEach(TrainingIntensity.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 210)
                }
                Text(model.settings.trainingIntensity.guidance)
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(t.secondaryText)

                divider(t)

                weightRow(t)

                divider(t)

                Toggle(isOn: Binding(
                    get: { model.settings.resolvedTrainingTargetEnabled },
                    set: { value in model.updateSettings { $0.trainingTargetEnabled = value } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ajustar meta em dias de treino")
                            .font(.system(.subheadline, design: .rounded).weight(.medium))
                            .foregroundStyle(t.primaryText)
                        Text("Opcional. Desligado, a meta diária vale para todos os dias.")
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(t.secondaryText)
                    }
                }
                .tint(Brand.blue)

                if model.settings.resolvedTrainingTargetEnabled {
                    targetRow(t, title: "Meta em dia de treino", value: max(model.settings.dailyTargetMl, model.settings.trainingDayTargetMl)) { value in
                        model.updateSettings { $0.trainingDayTargetMl = value }
                    }
                    targetRow(t, title: "Meta em dia de descanso", value: max(model.settings.dailyTargetMl, model.settings.restDayTargetMl)) { value in
                        model.updateSettings { $0.restDayTargetMl = value }
                    }
                }
            }
        }
        .cardStyle()
    }

    private func divider(_ t: Theme) -> some View {
        Rectangle().fill(t.separator).frame(height: 1)
    }

    private func stepperRow(_ t: Theme, title: String, value: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(.system(.subheadline, design: .rounded)).foregroundStyle(t.primaryText)
            Spacer()
            HStack(spacing: 12) {
                Button(action: minus) {
                    Image(systemName: "minus").frame(width: 30, height: 30)
                        .background(t.cardElevated, in: Circle())
                        .foregroundStyle(t.primaryText)
                }
                Text(value)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.primaryText)
                    .frame(minWidth: 62)
                Button(action: plus) {
                    Image(systemName: "plus").frame(width: 30, height: 30)
                        .background(t.cardElevated, in: Circle())
                        .foregroundStyle(t.primaryText)
                }
            }
        }
    }

    private func weightRow(_ t: Theme) -> some View {
        HStack {
            Text("Peso corporal").font(.system(.subheadline, design: .rounded)).foregroundStyle(t.primaryText)
            Spacer()
            TextField("kg", text: Binding(
                get: {
                    model.settings.weightKg > 0 ? String(format: "%.1f", model.settings.weightKg) : ""
                },
                set: { newValue in
                    let normalized = newValue.replacingOccurrences(of: ",", with: ".")
                    model.updateSettings { $0.weightKg = max(0, Double(normalized) ?? 0) }
                }
            ))
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .frame(width: 70)
            .foregroundStyle(t.primaryText)
            Text("kg").font(.system(.caption, design: .rounded)).foregroundStyle(t.secondaryText)
        }
    }

    private func targetRow(_ t: Theme, title: String, value: Int, onChange: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(.subheadline, design: .rounded)).foregroundStyle(t.primaryText)
                Spacer()
                Text(Fmt.volume(value))
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(Brand.blue)
            }
            Slider(
                value: Binding(get: { Double(value) }, set: { onChange(Int($0 / 100) * 100) }),
                in: 2000...6000,
                step: 100
            )
            .tint(Brand.blue)
        }
    }

    // MARK: Split

    private func splitCard(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Distribuição do treino", subtitle: "Fração da meta diária, não volume adicional.")
            if let start = model.settings.workoutStart(on: Date()) {
                splitRow(t, phase: "Pré-treino", detail: "60 min antes · \(Fmt.time(start.addingTimeInterval(-3600)))", volume: Int(Double(model.targetToday) * 0.1), tint: Brand.cyan)
                splitRow(t, phase: "Durante o treino", detail: "\(Fmt.time(start)) – \(Fmt.time(start.addingTimeInterval(TimeInterval(model.settings.trainingDurationMinutes * 60))))", volume: Int(Double(model.targetToday) * 0.2), tint: Brand.blue)
                splitRow(t, phase: "Pós-treino", detail: "Até 60 min depois", volume: Int(Double(model.targetToday) * 0.1), tint: Brand.cyan)
                splitRow(t, phase: "Restante do dia", detail: "\(model.plan.slots.count) etapas planejadas", volume: Int(Double(model.targetToday) * 0.6), tint: Brand.blue.opacity(0.6))
                Text("O app não soma água automaticamente por peso ou intensidade. Se quiser aumentar a meta em dias de treino, ajuste acima — com acompanhamento profissional se necessário.")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(t.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Hoje não é dia de treino. A distribuição segue o plano normal do dia.")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
        }
        .cardStyle()
    }

    private func splitRow(_ t: Theme, phase: String, detail: String, volume: Int, tint: Color) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3).fill(tint).frame(width: 4, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(phase)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.primaryText)
                Text(detail)
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            Spacer()
            Text(Fmt.volume(volume))
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(t.primaryText)
        }
    }

    // MARK: Safety

    private func safetyCard(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Segurança", systemImage: "heart.text.square.fill")
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundStyle(Brand.cyan)
            Text("Beba ao longo do dia, em intervalos. Evite grandes volumes em pouco tempo. As necessidades variam por pessoa, clima, medicamentos e saúde — este app organiza sua rotina, não substitui orientação médica.")
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(t.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cardStyle()
    }

    private func weekdayName(_ weekday: Int) -> String {
        let names = ["Domingo", "Segunda", "Terça", "Quarta", "Quinta", "Sexta", "Sábado"]
        return names[max(0, min(6, weekday - 1))]
    }
}
