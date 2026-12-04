import SwiftUI

struct ProfileEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var profile: UserProfile
    @State private var step = 0
    @State private var manual = false
    @State private var calories: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?
    @State private var fiber: Double?
    let onboarding: Bool

    init(profile: UserProfile, onboarding: Bool = false) {
        _profile = State(initialValue: profile)
        _manual = State(initialValue: profile.manual != nil)
        _calories = State(initialValue: profile.manual?.kcal)
        _protein = State(initialValue: profile.manual?.protein)
        _carbs = State(initialValue: profile.manual?.carbs)
        _fat = State(initialValue: profile.manual?.fat)
        _fiber = State(initialValue: profile.manual?.fiber)
        self.onboarding = onboarding
    }

    var body: some View {
        Form {
            if onboarding {
                Section {
                    if step == 0 {
                        Image("BrazilianMeal").resizable().scaledToFill()
                            .frame(height: 146).clipped().clipShape(RoundedRectangle(cornerRadius: 16))
                            .accessibilityHidden(true)
                        Text("Controle sua alimentação. Transforme seu físico.").font(.title2.bold())
                    }
                    ProgressView(value: Double(step + 1), total: 4).accessibilityLabel("Etapa \(step + 1) de 4")
                }
            }
            if !onboarding || step == 0 { measurements }
            if !onboarding || step == 1 { routine }
            if !onboarding || step == 2 { preferences }
            if !onboarding || step == 3 { goals }
            Section {
                if onboarding && step < 3 {
                    Button("Continuar") { navigate(1) }.buttonStyle(KalAction())
                } else {
                    Button(onboarding ? "Começar" : "Salvar perfil") { save() }.buttonStyle(KalAction())
                }
                if onboarding && step > 0 { Button("Voltar") { navigate(-1) } }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(onboarding ? "Kal IA" : "Perfil e metas")
    }

    private var measurements: some View {
        Section("Perfil") {
            TextField("Seu nome", text: $profile.name).textContentType(.givenName)
            Stepper("Idade: \(profile.age) anos", value: $profile.age, in: 18...110)
            Picker("Sexo no cálculo", selection: $profile.sex) {
                ForEach(MetabolicSex.allCases) { Text($0.rawValue).tag($0) }
            }
            requiredNumber("Altura (cm)", value: $profile.height)
            requiredNumber("Peso atual (kg)", value: $profile.weight)
            OptionalNumberField(title: "Peso desejado (kg)", value: $profile.desiredWeight)
            OptionalNumberField(title: "Gordura corporal (%)", value: $profile.bodyFat)
            OptionalNumberField(title: "Circunferência abdominal (cm)", value: $profile.waist)
        }
    }

    private var routine: some View {
        Section("Rotina") {
            Picker("Atividade total", selection: $profile.activity) {
                ForEach(Activity.allCases) { Text($0.rawValue).tag($0) }
            }
            Text("Inclua os treinos no nível de atividade. As calorias do treino não são somadas novamente.").font(.footnote)
            Stepper("Musculação: \(profile.lifting) dias/semana", value: $profile.lifting, in: 0...7)
            Stepper("Duração do treino: \(profile.workoutDuration) min", value: $profile.workoutDuration, in: 0...360, step: 5)
            Stepper("Cardio: \(profile.cardio) dias/semana", value: $profile.cardio, in: 0...7)
            TimeField(title: "Acordar", minute: $profile.waking)
            TimeField(title: "Dormir", minute: $profile.sleeping)
            TimeField(title: "Treinar", minute: $profile.workout)
            Stepper("Refeições: \(profile.mealCount)", value: $profile.mealCount, in: 2...6)
        }
    }

    private var preferences: some View {
        Section("Alimentação") {
            TextField("Alimentos favoritos", text: $profile.favorites)
            TextField("Alimentos que evita", text: $profile.excluded)
            TextField("Alergias e intolerâncias", text: $profile.allergies)
            TextField("Restrições alimentares", text: $profile.restrictions)
            TextField("Ingredientes em casa", text: $profile.pantry)
            Text("Separe os ingredientes ou restrições por vírgulas. Confira os ingredientes e os rótulos ao usar o plano.").font(.footnote)
            OptionalNumberField(title: "Orçamento semanal (R$)", value: $profile.weeklyBudget)
            Stepper("Preparo: \(profile.prepMinutes) min", value: $profile.prepMinutes, in: 0...720, step: 5)
            TextField("Suplementos utilizados", text: $profile.supplements)
        }
    }

    private var goals: some View {
        Section("Objetivo") {
            Picker("Objetivo", selection: $profile.objective) {
                ForEach(Objective.allCases) { Text($0.rawValue).tag($0) }
            }
            if profile.objective == .cutting {
                Stepper("Déficit inicial: \(profile.cuttingPercent.display)%", value: $profile.cuttingPercent, in: 10...20)
            }
            Toggle("Usar metas informadas por mim", isOn: $manual)
            if manual || profile.objective == .custom {
                OptionalNumberField(title: "Energia (kcal/dia)", value: $calories)
                OptionalNumberField(title: "Proteínas (g/dia)", value: $protein)
                OptionalNumberField(title: "Carboidratos (g/dia)", value: $carbs)
                OptionalNumberField(title: "Gorduras (g/dia)", value: $fat)
                OptionalNumberField(title: "Fibras (g/dia)", value: $fiber)
            }
            let estimate = NutritionEngine.goal(for: profile)
            LabeledContent("TMB estimada", value: "\(estimate.basal.display) kcal")
            LabeledContent("Gasto diário estimado", value: "\(estimate.expenditure.display) kcal")
            Text("TMB pela equação de Mifflin–St Jeor para adultos. Gasto diário = TMB × fator de atividade (\(profile.activity.factor.display)). Proteínas e carboidratos fornecem 4 kcal/g e gorduras 9 kcal/g. Rótulos podem divergir por fibras, polióis e arredondamento.").font(.footnote)
        }
    }

    private func requiredNumber(_ title: String, value: Binding<Double>) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .number.locale(Locale(identifier: "pt_BR")))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
        }
    }

    private func navigate(_ direction: Int) {
        if reduceMotion { step += direction }
        else { withAnimation(.easeInOut(duration: 0.2)) { step += direction } }
    }

    private func save() {
        var candidate = profile
        candidate.name = candidate.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if manual || profile.objective == .custom {
            guard let calories else {
                model.errorMessage = "Informe a meta diária de energia."
                return
            }
            candidate.manual = Nutrients(kcal: calories, protein: protein, carbs: carbs, fat: fat, fiber: fiber)
        } else { candidate.manual = nil }
        guard candidate.valid else {
            model.errorMessage = "Confira o nome, a idade, as medidas e as metas. O cálculo inicial é destinado a adultos."
            return
        }
        if model.update({ $0.profile = candidate }) {
            confirmationFeedback()
            if !onboarding { dismiss() }
        }
    }
}
