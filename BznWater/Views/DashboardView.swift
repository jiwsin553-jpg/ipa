import SwiftUI

@MainActor
struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var showCustom = false
    @State private var showEntries = false
    @State private var appeared = false

    var body: some View {
        let t = Theme(scheme: scheme)
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                header(t)
                heroCard(t)
                paceCard(t)
                wakeCard(t)
                stepCard(t)
                quickLog(t)
                todayPreview(t)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 110)
        }
        .screenBackground(t)
        .sheet(isPresented: $showCustom) {
            CustomAmountSheet()
                .environmentObject(model)
                .presentationDetents([.height(430)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showEntries) {
            EntryListView()
                .environmentObject(model)
                .presentationDetents([.medium, .large])
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { appeared = true }
        }
    }

    // MARK: Header

    private func header(_ t: Theme) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(Fmt.greeting(for: Date()))\(model.greetingName)")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(t.primaryText)
                Text(Fmt.longDate.string(from: Date()).capitalized(with: Locale(identifier: "pt_BR")))
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            Spacer()
            Button {
                Haptics.selection(model.settings.hapticsEnabled)
                model.showSettings = true
            } label: {
                ZStack {
                    Circle().fill(t.card)
                    Circle().stroke(t.separator, lineWidth: 1)
                    BrandLogoView(size: 36, whiteSurface: scheme == .light)
                }
                .frame(width: 46, height: 46)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Perfil e configurações")
        }
        .padding(.top, 8)
    }

    // MARK: Hero

    private func heroCard(_ t: Theme) -> some View {
        VStack(spacing: 18) {
            HStack {
                PillBadge(text: model.statusLabel, tint: model.statusColor)
                Spacer()
                if model.isTrainingDay {
                    PillBadge(text: "Dia de treino", tint: Brand.cyan)
                }
            }

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Brand.blue.opacity(0.30), .clear],
                            center: .center,
                            startRadius: 12,
                            endRadius: 160
                        )
                    )
                    .frame(width: 300, height: 300)
                ProgressRing(progress: model.progress, size: 236, lineWidth: 18) {
                    AnyView(
                        VStack(spacing: 2) {
                            Text("\(model.percent)%")
                                .font(.system(size: 46, weight: .bold, design: .rounded))
                                .foregroundStyle(t.primaryText)
                                .contentTransition(.opacity)
                            Text("\(model.consumedToday) de \(model.targetToday) mL")
                                .font(.system(.footnote, design: .rounded).weight(.medium))
                                .foregroundStyle(t.secondaryText)
                            Text("restam \(Fmt.volume(model.remainingMl))")
                                .font(.system(.caption2, design: .rounded))
                                .foregroundStyle(Brand.cyan)
                        }
                    )
                }
            }
            .padding(.vertical, 6)

            HStack(spacing: 0) {
                metric(t, icon: "drop.fill", value: Fmt.volume(model.consumedToday), label: "Consumido")
                divider(t)
                metric(t, icon: "flag.checkered", value: Fmt.volume(model.targetToday), label: "Meta do dia")
                divider(t)
                metric(t, icon: "hourglass", value: model.isGoalReached ? "Feito" : Fmt.shortVolume(model.remainingMl), label: "Restante")
            }

            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11))
                    .foregroundStyle(Brand.cyan)
                Text(model.isGoalReached ? "Meta de hoje concluída" : "Conclusão prevista")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(t.secondaryText)
                Spacer()
                Text(model.isGoalReached ? "agora" : (model.plan.slots.last.map { Fmt.time($0.drinkEnd) } ?? "—"))
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.primaryText)
            }
            .padding(.top, 2)
        }
        .cardStyle(padding: 20)
        .scaleEffect(appeared ? 1 : 0.96)
        .opacity(appeared ? 1 : 0)
    }

    private func divider(_ t: Theme) -> some View {
        Rectangle().fill(t.separator).frame(width: 1, height: 40)
    }

    private func metric(_ t: Theme, icon: String, value: String, label: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Brand.blue)
            Text(value)
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundStyle(t.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(t.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Rhythm of the day

    private func paceCard(_ t: Theme) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(model.paceColor.opacity(0.14)).frame(width: 44, height: 44)
                Image(systemName: paceIcon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(model.paceColor)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Ritmo do dia · \(model.paceLabel)")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.primaryText)
                Text(model.paceDetail)
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            Spacer()
            Text("\(model.percent)%")
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(model.paceColor)
        }
        .cardStyle(padding: 14)
        .accessibilityElement(children: .combine)
    }

    private var paceIcon: String {
        switch model.dayPace {
        case .ahead: return "hare.fill"
        case .onTrack: return "checkmark.circle.fill"
        case .behind: return "tortoise.fill"
        case .idle: return "sunrise.fill"
        }
    }

    // MARK: Wake / replan

    private func wakeCard(_ t: Theme) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Brand.blue.opacity(0.12)).frame(width: 44, height: 44)
                Image(systemName: "sun.horizon.fill")
                    .foregroundStyle(Brand.blue)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Acordou às \(Fmt.time(model.settings.wakeDate))")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.primaryText)
                Text("Limite \(Fmt.time(model.settings.deadlineDate(on: Date())))")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            Spacer()
            Button {
                Haptics.success(model.settings.hapticsEnabled)
                withAnimation { model.setWakeNow() }
            } label: {
                Text("Acabei de acordar")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Brand.gradient, in: Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .cardStyle(padding: 14)
    }

    // MARK: Current step / rest

    @ViewBuilder
    private func stepCard(_ t: Theme) -> some View {
        if model.isGoalReached {
            completedCard(t)
        } else if let active = model.plan.activeSlot {
            ActiveStepCard(slot: active)
        } else if let resting = model.plan.restingSlot {
            RestStepCard(slot: resting, next: model.plan.nextSlot)
        } else if let completed = model.plan.completedSlot {
            RestStepCard(slot: completed, next: model.plan.nextSlot)
        } else if let next = model.plan.nextSlot {
            UpcomingStepCard(slot: next)
        } else if model.plan.feasibility == .pastDeadline {
            infoCard(t, icon: "moon.zzz.fill", title: "Horário limite encerrado",
                     message: "A meta de hoje ficou parcial. Beba conforme a sede e retome o planejamento amanhã.")
        } else {
            infoCard(t, icon: "checkmark.seal.fill", title: "Nada pendente agora",
                     message: "Seu plano está organizado. A próxima etapa aparece aqui.")
        }
    }

    private func completedCard(_ t: Theme) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 32))
                .foregroundStyle(Brand.cyan)
            VStack(alignment: .leading, spacing: 4) {
                Text("Meta diária concluída")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(t.primaryText)
                Text("\(Fmt.volume(model.consumedToday)) hoje. Continue bebendo conforme a sede.")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            Spacer()
        }
        .cardStyle()
    }

    private func infoCard(_ t: Theme, icon: String, title: String, message: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundStyle(Brand.blue)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(.headline, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.primaryText)
                Text(message)
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .cardStyle()
    }

    // MARK: Quick log

    private func quickLog(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Registro rápido")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(model.settings.quickAmounts.indices, id: \.self) { index in
                    QuickAmountButton(amount: model.settings.quickAmounts[index]) {
                        withAnimation { model.log(amountMl: model.settings.quickAmounts[index]) }
                    }
                }
                Button {
                    withAnimation { model.logBottle() }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "waterbottle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(Fmt.shortVolume(model.bottleMl))
                            .font(.system(.caption, design: .rounded).weight(.bold))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Brand.gradient)
                    )
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Registrar garrafa de \(model.bottleMl) mililitros")

                Button {
                    Haptics.tap(model.settings.hapticsEnabled)
                    showCustom = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(t.primaryText)
                        Text("Outro valor")
                            .font(.system(.caption, design: .rounded).weight(.bold))
                            .foregroundStyle(t.primaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(t.cardElevated)
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(t.separator, lineWidth: 1))
                    )
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Registrar outro valor")

                Button {
                    showEntries = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "list.bullet.rectangle")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(t.primaryText)
                        Text("Registros")
                            .font(.system(.caption, design: .rounded).weight(.bold))
                            .foregroundStyle(t.primaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(t.cardElevated)
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(t.separator, lineWidth: 1))
                    )
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Ver registros de hoje")
            }
        }
        .padding(.top, 4)
    }

    // MARK: Preview

    private func todayPreview(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(title: "Próximas etapas")
                Button {
                    Haptics.selection(model.settings.hapticsEnabled)
                    model.selectedTab = 1
                } label: {
                    Text("Ver plano")
                        .font(.system(.footnote, design: .rounded).weight(.semibold))
                        .foregroundStyle(Brand.blue)
                }
            }
            VStack(spacing: 8) {
                let upcoming = model.plan.slots.filter { $0.start > Date() }.prefix(3)
                if upcoming.isEmpty {
                    Text("Sem novas etapas programadas para hoje.")
                        .font(.system(.footnote, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(Array(upcoming)) { slot in
                        Button {
                            Haptics.selection(model.settings.hapticsEnabled)
                            model.selectedTab = 1
                        } label: {
                            HStack(spacing: 12) {
                                Text(Fmt.time(slot.start))
                                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                    .foregroundStyle(t.primaryText)
                                    .frame(width: 52, alignment: .leading)
                                Capsule().fill(Brand.blue.opacity(0.18)).frame(height: 4)
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(Brand.blue).frame(width: 8, height: 8)
                                    }
                                Text("\(slot.dueMl) mL")
                                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                    .foregroundStyle(Brand.cyan)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(t.secondaryText)
                            }
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Etapa das \(Fmt.time(slot.start)), \(slot.dueMl) mililitros")
                        .accessibilityHint("Abre o planejamento")
                    }
                }
            }
            .cardStyle(padding: 16)
        }
    }
}

// MARK: - Step cards

@MainActor
struct ActiveStepCard: View {
    @EnvironmentObject private var model: AppModel
    var slot: PlanSlot

    private var stepOptions: [Int] {
        let presets = [100, 250, 500].filter { $0 <= slot.remainingMl }
        return presets.isEmpty ? [max(25, min(100, slot.remainingMl))] : presets
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("HORA DE HIDRATAR", systemImage: "drop.fill")
                    .font(.system(.caption, design: .rounded).weight(.heavy))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(Fmt.time(slot.start)) – \(Fmt.time(slot.drinkEnd))")
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }

            Text("Beba \(Fmt.volume(slot.remainingMl)) gradualmente")
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(.white)

            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.22))
                        Capsule()
                            .fill(Color.white)
                            .frame(width: max(6, geo.size.width * slot.progress))
                    }
                }
                .frame(height: 8)
                HStack {
                    Text("\(slot.consumedMl) de \(slot.dueMl) mL")
                    Spacer()
                    CountdownText(until: slot.drinkEnd, font: .system(.caption, design: .rounded).weight(.bold), color: .white)
                }
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
            }

            HStack(spacing: 10) {
                ForEach(stepOptions, id: \.self) { amount in
                    Button {
                        withAnimation { model.log(amountMl: amount, source: "step") }
                    } label: {
                        Text("+\(amount)")
                            .font(.system(.subheadline, design: .rounded).weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                }
                Button {
                    withAnimation { model.skipCurrentStep() }
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 42)
                        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Pular esta etapa")
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Brand.gradient)
                .shadow(color: Brand.blue.opacity(0.35), radius: 20, y: 10)
        )
    }
}

@MainActor
struct RestStepCard: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    var slot: PlanSlot
    var next: PlanSlot?

    var body: some View {
        let t = Theme(scheme: scheme)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("INTERVALO DE HIDRATAÇÃO", systemImage: "cup.and.saucer.fill")
                    .font(.system(.caption, design: .rounded).weight(.heavy))
                    .foregroundStyle(Brand.cyan)
                Spacer()
                PillBadge(text: "Descanso")
            }
            Text("Você concluiu esta etapa.")
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(t.primaryText)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                CountdownText(until: slot.restEnd, font: .system(size: 40, weight: .bold, design: .rounded), color: t.primaryText)
                Text("restantes")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }

            HStack(spacing: 12) {
                if let next {
                    Label("Próxima às \(Fmt.time(next.start)) · \(next.dueMl) mL", systemImage: "clock")
                        .font(.system(.caption, design: .rounded).weight(.medium))
                        .foregroundStyle(t.secondaryText)
                }
                Spacer()
                Button {
                    withAnimation { model.log(amountMl: 250, source: "rest") }
                } label: {
                    Text("Bebi mesmo assim")
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .foregroundStyle(Brand.cyan)
                }
            }

            Text("O intervalo organiza a meta. Se tiver sede, beba — o app redistribui o restante automaticamente.")
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(t.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cardStyle()
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Brand.cyan.opacity(0.25), lineWidth: 1)
        )
    }
}

@MainActor
struct UpcomingStepCard: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    var slot: PlanSlot

    var body: some View {
        let t = Theme(scheme: scheme)
        HStack(spacing: 16) {
            ProgressRing(progress: 0, size: 62, lineWidth: 6, showsWave: false) {
                AnyView(
                    Image(systemName: "drop.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Brand.blue)
                )
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Próxima hidratação às \(Fmt.time(slot.start))")
                    .font(.system(.headline, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.primaryText)
                Text("\(Fmt.volume(slot.dueMl)) até \(Fmt.time(slot.drinkEnd))")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            Spacer()
            CountdownText(until: slot.start, font: .system(.subheadline, design: .rounded).weight(.bold), color: Brand.cyan)
        }
        .cardStyle(padding: 16)
    }
}
