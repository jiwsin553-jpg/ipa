import SwiftUI

struct PlannerView: View {
    @EnvironmentObject private var model: AppModel
    @State private var days = 7
    @State private var start = Calendar.current.startOfDay(for: .now)
    @State private var proposal: PlanResult?
    @State private var registration: Meal?
    @State private var adjusting = false
    @State private var wake = 420
    @State private var replacing = false

    var body: some View {
        List {
            Section("Planejamento") {
                DatePicker("Começar em", selection: $start, displayedComponents: .date)
                Picker("Período", selection: $days) {
                    Text("Um dia").tag(1)
                    Text("Uma semana").tag(7)
                }.pickerStyle(.segmented)
                Button("Gerar sugestões") { generate() }.buttonStyle(KalAction())
                NavigationLink { RecipeLibraryView() } label: { Label("Receitas", systemImage: "book") }
                NavigationLink { ShoppingView() } label: { Label("Lista de compras", systemImage: "cart") }
                NavigationLink { IngredientPricesView() } label: { Label("Preços locais", systemImage: "tag") }
                Button { wake = model.data.profile?.waking ?? 420; adjusting = true } label: {
                    Label("Ajustar horários de hoje", systemImage: "clock.arrow.circlepath")
                }.disabled(model.data.plan.isEmpty)
            }
            if let proposal {
                Section("Revisão") {
                    LabeledContent("Média diária sugerida") { NutritionLine(total: proposal.average) }
                    if let estimated = proposal.estimatedCost {
                        LabeledContent("Custo estimado do plano", value: "R$ \(estimated.display)")
                    }
                    ForEach(proposal.messages, id: \.self) { Text($0).font(.footnote) }
                    ForEach(proposal.meals) { item in planRow(item) }
                    if !proposal.meals.isEmpty {
                        Button("Aplicar planejamento") {
                            if model.data.plan.isEmpty { apply() }
                            else { replacing = true }
                        }.disabled(proposal.budgetExceeded)
                    }
                    Button("Descartar sugestões", role: .cancel) { self.proposal = nil }
                }
            }
            Section("Plano salvo") {
                if model.data.plan.isEmpty {
                    EmptyPanel(title: "Nenhum plano salvo", detail: "Gere sugestões e revise os totais para montar sua semana.", symbol: "calendar")
                }
                ForEach(model.data.plan.sorted { $0.date < $1.date }) { item in
                    NavigationLink {
                        PlannedMealDetail(meal: item, logged: logged.contains(item.id)) { current in
                            registration = Meal(name: current.recipe.name, date: current.date, entries: current.recipe.ingredients, planID: current.id)
                        }
                    } label: {
                        planRow(item)
                    }
                }
            }
        }
        .navigationTitle("Plano alimentar")
        .onChange(of: days) { _ in proposal = nil }
        .onChange(of: start) { _ in proposal = nil }
        .onChange(of: model.data.settings.foodPrices) { _ in proposal = nil }
        .sheet(item: $registration) { meal in NavigationStack { MealEditor(meal: meal) } }
        .sheet(isPresented: $adjusting) {
            NavigationStack {
                Form {
                    TimeField(title: "Acordei hoje às", minute: $wake)
                    Button("Redistribuir refeições de hoje") { adapt() }
                }.navigationTitle("Ajustar horários")
                    .toolbar { Button("Fechar") { adjusting = false } }
            }.presentationDetents([.medium])
        }
        .confirmationDialog("Substituir o plano salvo?", isPresented: $replacing, titleVisibility: .visible) {
            Button("Substituir plano", role: .destructive) { apply() }
        } message: { Text("As refeições registradas continuarão no diário.") }
    }

    private var logged: Set<UUID> { Set(model.data.meals.compactMap(\.planID)) }

    private func planRow(_ meal: PlannedMeal) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(meal.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            Text(meal.recipe.name).font(.headline)
            NutritionLine(total: meal.total)
            if logged.contains(meal.id) { Label("Registrada", systemImage: "checkmark.circle").font(.caption) }
        }.padding(.vertical, 3)
    }

    private func generate() {
        guard let profile = model.data.profile else { return }
        let library = MealPlanner.library(model.catalog) + model.data.recipes
        proposal = MealPlanner.generate(days: days, starting: start, profile: profile, recipes: library,
                                        prices: model.data.settings.foodPrices ?? [:])
    }

    private func apply() {
        guard let proposal else { return }
        if model.update({
            $0.plan = proposal.meals
            $0.shopping = MealPlanner.shopping(proposal.meals, existing: $0.shopping)
        }) {
            self.proposal = nil
            confirmationFeedback()
        }
    }

    private func adapt() {
        guard let profile = model.data.profile else { return }
        let calendar = Calendar.current
        let now = Date.now
        let today = model.data.plan.filter { calendar.isDateInToday($0.date) }.sorted { $0.date < $1.date }
        let unlogged = today.filter { !logged.contains($0.id) }
        guard !unlogged.isEmpty else { model.errorMessage = "Não há refeições pendentes no plano de hoje."; return }
        let last = model.data.meals(on: now).map(\.date).max()
        let earliest = max(now, last?.addingTimeInterval(90 * 60) ?? now)
        let parts = calendar.dateComponents([.hour, .minute], from: earliest)
        let current = calendar.isDate(earliest, inSameDayAs: now) ? (parts.hour ?? 0) * 60 + (parts.minute ?? 0) : 1440
        let startMinute = max(wake, current)
        let endMinute = profile.sleeping <= wake ? profile.sleeping + 1440 : profile.sleeping
        guard current < 1440, startMinute + 60 <= endMinute else { model.errorMessage = "Não há tempo suficiente até seu horário de dormir."; return }
        let times = MealPlanner.times(wake: startMinute, sleep: endMinute, workout: profile.lifting > 0 ? profile.workout : nil, count: unlogged.count)
        guard times.count == unlogged.count else {
            model.errorMessage = "O intervalo atende \(times.count) de \(unlogged.count) refeições com espaçamento de 90 minutos. Edite os horários individualmente."
            return
        }
        let mapped = zip(unlogged, times).compactMap { meal, minute -> PlannedMeal? in
            guard let date = MealPlanner.dateAt(minute, from: now) else { return nil }
            var updated = meal
            updated.date = date
            return updated
        }
        if model.update({ data in for meal in mapped { data.plan.upserting(meal) } }) {
            adjusting = false
            confirmationFeedback()
        }
    }
}

private struct PlannedMealDetail: View {
    @EnvironmentObject private var model: AppModel
    let meal: PlannedMeal
    let logged: Bool
    let register: (PlannedMeal) -> Void
    @State private var date = Date.now

    private var current: PlannedMeal { model.data.plan.first { $0.id == meal.id } ?? meal }

    var body: some View {
        Form {
            Section {
                Image(systemName: "fork.knife.circle.fill").font(.system(size: 42)).foregroundStyle(Palette.interactive)
                    .accessibilityHidden(true)
                NutritionLine(total: current.total)
                DatePicker("Data e horário", selection: $date).disabled(logged)
                if !logged {
                    Button("Salvar horário") { update { $0.date = date } }
                    Button("Registrar no diário") { register(current) }.buttonStyle(KalAction())
                } else { Label("Já registrada", systemImage: "checkmark.circle") }
            }
            Section("Ingredientes") {
                ForEach(current.recipe.ingredients) { entry in
                    VStack(alignment: .leading, spacing: 5) {
                        LabeledContent(entry.food.name, value: "\(entry.baseAmount.display) \(entry.food.basis.rawValue)")
                        if let portion = entry.food.portions.first {
                            Text("\((entry.baseAmount / portion.amount).display) × \(portion.name)").font(.footnote)
                        }
                        if !logged, let profile = model.data.profile {
                            let equivalents = MealPlanner.equivalent(to: entry, candidates: model.foods, profile: profile)
                            if !equivalents.isEmpty {
                                Menu("Substituir ingrediente") {
                                    ForEach(equivalents) { alternative in
                                        Button("\(alternative.food.name) · \(alternative.baseAmount.display) \(alternative.unit)") {
                                            var replacement = alternative
                                            replacement.id = entry.id
                                            update { $0.recipe.ingredients.upserting(replacement) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Section("Preparo · \(current.recipe.minutes) min") {
                Text(current.recipe.instructions.isEmpty ? "Preparo não informado." : current.recipe.instructions)
            }
        }
        .navigationTitle(current.recipe.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { date = current.date }
    }

    private func update(_ mutate: (inout PlannedMeal) -> Void) {
        var item = current
        mutate(&item)
        if model.update({
            $0.plan.upserting(item)
            $0.shopping = MealPlanner.shopping($0.plan, existing: $0.shopping)
        }) { confirmationFeedback() }
    }
}
