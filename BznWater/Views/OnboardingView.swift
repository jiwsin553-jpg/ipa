import SwiftUI

@MainActor
struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var step = 0
    @State private var name = ""
    @State private var weight = ""
    @State private var target: Double = 4000
    @State private var bottle: Double = 1000
    @State private var wake = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var deadline = Calendar.current.date(bySettingHour: 23, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var trainingEnabled = true
    @State private var trainingDays: Set<Int> = [2, 3, 4, 5, 6, 7]
    @State private var trainingHour = 18
    @State private var theme: AppTheme = .system
    @State private var notificationsGranted = false
    @State private var finishing = false

    private let totalSteps = 5

    var body: some View {
        let t = Theme(scheme: scheme)
        ZStack {
            t.background.ignoresSafeArea()
            VStack(spacing: 0) {
                progressBar(t)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)

                TabView(selection: $step) {
                    welcome(t).tag(0)
                    identity(t).tag(1)
                    hydration(t).tag(2)
                    schedule(t).tag(3)
                    finish(t).tag(4)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut, value: step)

                bottomBar(t)
            }
        }
        .interactiveDismissDisabled()
    }

    private func progressBar(_ t: Theme) -> some View {
        HStack(spacing: 5) {
            ForEach(0..<totalSteps, id: \.self) { index in
                Capsule()
                    .fill(index <= step ? Brand.blue : t.ringTrack)
                    .frame(height: 4)
            }
        }
    }

    // MARK: Steps

    private func welcome(_ t: Theme) -> some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Circle().fill(Brand.blue.opacity(0.1)).frame(width: 220, height: 220)
                ProgressRing(progress: 0.62, size: 190, lineWidth: 14) {
                    AnyView(
                        Image(systemName: "drop.fill")
                            .font(.system(size: 62, weight: .semibold))
                            .foregroundStyle(Brand.gradient)
                    )
                }
            }
            Text("Bzn Water")
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(t.primaryText)
            Text("Sua hidratação. Seu ritmo.")
                .font(.system(.title3, design: .rounded).weight(.medium))
                .foregroundStyle(Brand.cyan)
            Text("Um assistente de hidratação que se adapta ao seu dia, ao seu treino e ao seu corpo. Sem cobranças, sem horários engessados.")
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(t.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private func identity(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            stepHeader(t, title: "Como podemos te chamar?", subtitle: "Usamos seu nome apenas para personalizar a experiência. Tudo fica no dispositivo.")
            TextField("Nome ou apelido", text: $name)
                .font(.system(.title3, design: .rounded))
                .padding(16)
                .background(t.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .foregroundStyle(t.primaryText)
            HStack {
                TextField("Peso (opcional)", text: $weight)
                    .keyboardType(.decimalPad)
                Text("kg").foregroundStyle(t.secondaryText)
            }
            .padding(16)
            .background(t.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .foregroundStyle(t.primaryText)
            Text("O peso não altera sua meta automaticamente. Ele só ajuda a contextualizar o modo musculação.")
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(t.secondaryText)
            Spacer()
        }
        .padding(24)
    }

    private func hydration(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            stepHeader(t, title: "Sua meta de água", subtitle: "Defina o volume diário e o tamanho da sua garrafa.")
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Meta diária").font(.system(.subheadline, design: .rounded)).foregroundStyle(t.secondaryText)
                    Spacer()
                    Text(Fmt.volume(Int(target)))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .foregroundStyle(Brand.blue)
                }
                Slider(value: $target, in: 1500...6000, step: 100).tint(Brand.blue)
            }
            .cardStyle()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Minha garrafa").font(.system(.subheadline, design: .rounded)).foregroundStyle(t.secondaryText)
                    Spacer()
                    Text(Fmt.shortVolume(Int(bottle)))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .foregroundStyle(Brand.cyan)
                }
                Slider(value: $bottle, in: 300...3000, step: 50).tint(Brand.cyan)
            }
            .cardStyle()

            Text("Metas acima de 4 L são permitidas. O planejamento sempre respeita um limite de segurança por hora e avisa quando o tempo não é suficiente.")
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(t.secondaryText)
            Spacer()
        }
        .padding(24)
    }

    private func schedule(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            stepHeader(t, title: "Sua rotina", subtitle: "Horários de referência — o app recalcula tudo quando você acorda.")
            VStack(spacing: 14) {
                DatePicker("Acordo normalmente", selection: $wake, displayedComponents: [.hourAndMinute])
                Divider()
                DatePicker("Limite para concluir", selection: $deadline, displayedComponents: [.hourAndMinute])
            }
            .font(.system(.subheadline, design: .rounded))
            .foregroundStyle(t.primaryText)
            .cardStyle()

            Toggle(isOn: $trainingEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pratico musculação").font(.system(.subheadline, design: .rounded).weight(.medium))
                    Text("Ativa metas e distribuição específicas")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                }
            }
            .tint(Brand.blue)
            .foregroundStyle(t.primaryText)
            .cardStyle(padding: 16)

            if trainingEnabled {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Dias de treino")
                        .font(.system(.subheadline, design: .rounded).weight(.medium))
                        .foregroundStyle(t.primaryText)
                    HStack(spacing: 6) {
                        ForEach(1...7, id: \.self) { weekday in
                            let active = trainingDays.contains(weekday)
                            Button {
                                if active { trainingDays.remove(weekday) } else { trainingDays.insert(weekday) }
                                Haptics.selection()
                            } label: {
                                Text(["D", "S", "T", "Q", "Q", "S", "S"][weekday - 1])
                                    .font(.system(.caption, design: .rounded).weight(.bold))
                                    .foregroundStyle(active ? .white : t.secondaryText)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(active ? Brand.blue : t.cardElevated)
                                    )
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }
                .cardStyle(padding: 16)
            }
            Spacer()
        }
        .padding(24)
    }

    private func finish(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            stepHeader(t, title: "Quase pronto", subtitle: "Escolha seu tema e ative os lembretes.")
            Picker("Tema", selection: $theme) {
                ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

            Button {
                Task { @MainActor in
                    notificationsGranted = await NotificationService.shared.requestAuthorization()
                    Haptics.success()
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: notificationsGranted ? "bell.badge.fill" : "bell.slash.fill")
                        .foregroundStyle(notificationsGranted ? Brand.cyan : t.secondaryText)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(notificationsGranted ? "Lembretes ativados" : "Ativar lembretes")
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundStyle(t.primaryText)
                        Text("Avisos nas horas certas, mesmo com o app fechado.")
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(t.secondaryText)
                    }
                    Spacer()
                }
            }
            .cardStyle(padding: 16)

            VStack(alignment: .leading, spacing: 8) {
                Label("Privacidade", systemImage: "lock.shield.fill")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(Brand.blue)
                Text("Nenhum login, nenhum servidor. Seus dados ficam no iPhone. A integração com Apple Saúde é opcional e pede sua permissão.")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
            .cardStyle(padding: 16)

            Spacer()
        }
        .padding(24)
    }

    private func stepHeader(_ t: Theme, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(t.primaryText)
            Text(subtitle)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(t.secondaryText)
        }
        .padding(.bottom, 4)
    }

    // MARK: Bottom

    private func bottomBar(_ t: Theme) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                if step > 0 {
                    Button {
                        withAnimation { step -= 1 }
                    } label: {
                        Text("Voltar")
                            .font(.system(.headline, design: .rounded))
                            .foregroundStyle(t.secondaryText)
                    }
                }
                Button {
                    if step < totalSteps - 1 {
                        withAnimation { step += 1 }
                        Haptics.selection()
                    } else {
                        finishOnboarding()
                    }
                } label: {
                    Text(step == totalSteps - 1 ? "Começar" : "Continuar")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(finishing)
            }
            if step == 4 {
                Text("As metas são personalizáveis e as necessidades variam individualmente. Este app não substitui orientação médica.")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(t.secondaryText)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }

    private func finishOnboarding() {
        finishing = true
        let weightValue = Double(weight.replacingOccurrences(of: ",", with: ".")) ?? 0
        model.settingsStore.update { s in
            s.name = name
            s.weightKg = weightValue
            s.dailyTargetMl = Int(target)
            s.trainingDayTargetMl = Int(target)
            s.restDayTargetMl = Int(target)
            s.trainingTargetEnabled = false
            s.bottleMl = Int(bottle)
            s.preferredStepMl = min(1000, max(250, Int(bottle) / 2))
            s.wakeHour = Calendar.current.component(.hour, from: wake)
            s.wakeMinute = Calendar.current.component(.minute, from: wake)
            s.deadlineHour = Calendar.current.component(.hour, from: deadline)
            s.deadlineMinute = Calendar.current.component(.minute, from: deadline)
            s.trainingEnabled = trainingEnabled
            s.trainingDays = trainingDays
            s.trainingHour = trainingHour
            s.theme = theme
            s.notificationsEnabled = notificationsGranted
            s.wakeDate = s.routineWake(on: Date())
            s.planGenerated = true
            s.onboardingDone = true
        }
        model.rebuildPlan()
        withAnimation(.easeInOut) { model.showOnboarding = false }
    }
}
