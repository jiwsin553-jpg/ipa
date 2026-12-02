import SwiftUI

@MainActor
struct PlanningView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var showWakeEditor = false
    @State private var tempWake = Date()

    var body: some View {
        let t = Theme(scheme: scheme)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    summary(t)
                    if let message = model.plan.feasibility.message {
                        safetyBanner(t, message: message)
                    }
                    if model.plan.slots.isEmpty {
                        EmptyStateView(
                            icon: model.isGoalReached ? "checkmark.seal" : "calendar.badge.exclamationmark",
                            title: model.isGoalReached ? "Meta já concluída" : "Sem etapas disponíveis",
                            message: model.isGoalReached
                                ? "Você atingiu a meta de hoje. O planejamento será renovado amanhã."
                                : "Ajuste o horário limite ou sua meta para gerar um novo planejamento."
                        )
                        .cardStyle()
                    } else {
                        timeline(t)
                    }
                    legend(t)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 110)
                .padding(.top, 6)
            }
            .background(t.background.ignoresSafeArea())
            .navigationTitle("Planejamento")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        tempWake = model.settings.wakeDate
                        showWakeEditor = true
                    } label: {
                        Label("Ajustar", systemImage: "slider.horizontal.3")
                    }
                }
            }
            .sheet(isPresented: $showWakeEditor) {
                wakeSheet(t)
            }
        }
    }

    private func summary(_ t: Theme) -> some View {
        VStack(spacing: 14) {
            HStack {
                labeled(t, title: "Meta do dia", value: Fmt.volume(model.targetToday), icon: "target")
                Divider().frame(height: 42)
                labeled(t, title: "Total planejado", value: Fmt.volume(model.plan.plannedMl), icon: "chart.bar.fill")
                Divider().frame(height: 42)
                labeled(t, title: "Etapas", value: "\(model.plan.slots.count)", icon: "list.number")
            }
            Divider()
            HStack {
                Text("Acordou \(Fmt.time(model.settings.wakeDate)) · limite \(Fmt.time(model.settings.deadlineDate(on: Date())))")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
                Spacer()
                Button {
                    withAnimation { model.setWakeNow() }
                } label: {
                    Text("Recalcular agora")
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .foregroundStyle(Brand.blue)
                }
            }
        }
        .cardStyle()
    }

    private func labeled(_ t: Theme, title: String, value: String, icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 14)).foregroundStyle(Brand.blue)
            Text(value)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(t.primaryText)
            Text(title)
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(t.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    private func safetyBanner(_ t: Theme, message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.shield.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(t.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func timeline(_ t: Theme) -> some View {
        VStack(spacing: 0) {
            ForEach(model.plan.slots) { slot in
                let index = model.plan.slots.firstIndex(where: { $0.id == slot.id }) ?? 0
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        ZStack {
                            Circle()
                                .fill(statusColor(slot).opacity(0.15))
                                .frame(width: 34, height: 34)
                            Image(systemName: statusIcon(slot))
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(statusColor(slot))
                        }
                        if index < model.plan.slots.count - 1 {
                            Rectangle()
                                .fill(t.separator)
                                .frame(width: 2)
                                .frame(maxHeight: .infinity)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(Fmt.time(slot.start)) – \(Fmt.time(slot.drinkEnd))")
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .foregroundStyle(t.primaryText)
                            Spacer()
                            Text(Fmt.volume(slot.dueMl))
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .foregroundStyle(statusColor(slot))
                        }
                        HStack(spacing: 8) {
                            Text(slot.status.label)
                                .font(.system(.caption2, design: .rounded).weight(.semibold))
                                .foregroundStyle(statusColor(slot))
                            if slot.phase != .day {
                                Text("· \(slot.phase.label)")
                                    .font(.system(.caption2, design: .rounded))
                                    .foregroundStyle(t.secondaryText)
                            }
                            Spacer()
                            if slot.restEnd > slot.drinkEnd {
                                Text("descanso até \(Fmt.time(slot.restEnd))")
                                    .font(.system(.caption2, design: .rounded))
                                    .foregroundStyle(t.secondaryText)
                            }
                        }
                        if slot.consumedMl > 0 {
                            ProgressView(value: slot.progress)
                                .tint(statusColor(slot))
                            Text("\(slot.consumedMl) mL consumidos")
                                .font(.system(.caption2, design: .rounded))
                                .foregroundStyle(t.secondaryText)
                        }
                    }
                    .padding(.bottom, 22)
                }
            }
        }
        .cardStyle(padding: 18)
    }

    private func legend(_ t: Theme) -> some View {
        HStack(spacing: 14) {
            legendItem(t, title: "Concluída", status: .completed)
            legendItem(t, title: "Ativa", status: .active)
            legendItem(t, title: "Pendente", status: .upcoming)
            Spacer()
        }
    }

    private func legendItem(_ t: Theme, title: String, status: SlotStatus) -> some View {
        HStack(spacing: 5) {
            Circle().fill(statusColor(synthetic(status))).frame(width: 7, height: 7)
            Text(title)
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(t.secondaryText)
        }
    }

    private func synthetic(_ status: SlotStatus) -> PlanSlot {
        PlanSlot(id: status.rawValue, index: 0, start: Date(), drinkEnd: Date(), restEnd: Date(),
                 dueMl: 0, consumedMl: 0, phase: .day, status: status)
    }

    private func statusColor(_ slot: PlanSlot) -> Color {
        switch slot.status {
        case .completed: return Brand.cyan
        case .active: return Brand.blue
        case .resting: return Brand.blue.opacity(0.7)
        case .missed: return .orange
        case .skipped: return .gray
        default: return Brand.blue.opacity(0.55)
        }
    }

    private func statusIcon(_ slot: PlanSlot) -> String {
        switch slot.status {
        case .completed: return "checkmark"
        case .active: return "drop.fill"
        case .resting: return "pause.fill"
        case .missed: return "exclamationmark"
        case .skipped: return "forward.fill"
        default: return "clock"
        }
    }

    private func wakeSheet(_ t: Theme) -> some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Informe o horário em que você acordou. O plano inteiro é recalculado a partir dele.")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(t.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.top, 10)
                DatePicker("Acordei às", selection: $tempWake, displayedComponents: [.hourAndMinute])
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                Button("Gerar novo planejamento") {
                    withAnimation { model.setWake(tempWake) }
                    showWakeEditor = false
                }
                .buttonStyle(PrimaryButtonStyle())
                Spacer()
            }
            .padding(22)
            .background(t.background.ignoresSafeArea())
            .navigationTitle("Ajustar início")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { showWakeEditor = false }
                }
            }
        }
    }
}
