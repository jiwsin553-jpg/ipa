import SwiftUI

struct CoachView: View {
    @EnvironmentObject private var model: AppModel
    @State private var text = ""
    @State private var answer = ""
    private let questions = ["Quanto falta de proteína?", "Quantas calorias ainda tenho?", "O que posso comer no jantar?",
                             "Quais alimentos têm mais proteína?", "Como foi minha semana?", "Minha dieta está consistente?",
                             "O que preparo com os ingredientes de casa?"]

    var body: some View {
        List {
            Section("Perguntas") {
                ForEach(questions, id: \.self) { question in
                    Button(question) { text = question; answer = reply(question) }
                }
                TextField("Digite uma pergunta", text: $text).submitLabel(.send).onSubmit { answer = reply(text) }
                Button("Consultar") { answer = reply(text) }.disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !answer.isEmpty {
                Section("Resposta") { Text(answer).textSelection(.enabled) }
            }
        }
        .navigationTitle("Bzn Coach")
    }

    private func reply(_ question: String) -> String {
        guard let profile = model.data.profile else { return "Cadastre seu perfil para consultar suas metas." }
        let terms = question.searchKey
        let total = model.data.total(on: model.day)
        let goal = NutritionEngine.goal(for: profile).target
        if terms.contains("alimentos") && terms.contains("protein") {
            let candidates = model.foods.filter {
                ($0.nutrients.protein ?? 0) >= 10 && $0.basis == .grams &&
                MealEntry(food: $0, amount: 100, unit: "g").map {
                    MealPlanner.eligible(Recipe(name: $0.food.name, minutes: 0, ingredients: [$0]), profile: profile)
                } == true
            }.sorted { ($0.nutrients.protein ?? 0) > ($1.nutrients.protein ?? 0) }
            let names = candidates.prefix(5).map { "\($0.name) · \($0.nutrients.protein?.display ?? "—") g por 100 g" }
            return names.isEmpty ? "Nenhum alimento compatível encontrado." : names.joined(separator: "\n")
        }
        if terms.contains("protein") {
            guard let eaten = total.protein, let target = goal.protein else {
                return "Defina uma meta de proteína e confira se todos os alimentos registrados têm esse dado."
            }
            return eaten >= target ? "A meta de proteínas foi atingida no dia selecionado." :
                "Faltam \((target - eaten).display) g de proteína no dia selecionado."
        }
        if terms.contains("caloria") || terms.contains("kcal") {
            let gap = goal.kcal - total.kcal
            return gap >= 0 ? "Restam \(gap.display) kcal no dia selecionado." : "O registro está \(abs(gap).display) kcal acima da meta."
        }
        if terms.contains("semana") || terms.contains("consisten") {
            let week = ProgressMetrics.period(model.data, days: 7, ending: model.day)
            guard let average = week.average else { return "Ainda não há refeições registradas nesse período." }
            return "Você registrou refeições em \(week.logDays) de 7 dias. Nos dias com registro, a média foi \(average.kcal.display) kcal e \(average.protein?.display ?? "valor indisponível de") g de proteína por dia."
        }
        if terms.contains("jantar") || terms.contains("ingrediente") || terms.contains("prepar") {
            let recipes = (MealPlanner.library(model.catalog) + model.data.recipes).filter { MealPlanner.eligible($0, profile: profile) }
            let pantry = Set(profile.pantry.terms)
            let matching = recipes.filter { recipe in
                if terms.contains("jantar") { return ["Jantar", "Econômicas", "Vegetarianas", "High Protein"].contains(recipe.category) }
                return !pantry.isEmpty && recipe.ingredients.contains { !pantry.isDisjoint(with: $0.food.name.terms) }
            }
            return matching.isEmpty ? "Nenhuma receita compatível. Revise os ingredientes em casa e o tempo de preparo no perfil." :
                matching.prefix(3).map { "\($0.name) · \($0.total.kcal.display) kcal · \($0.minutes) min" }.joined(separator: "\n")
        }
        return "Posso consultar calorias, proteínas, registros da semana e receitas a partir do seu perfil e diário."
    }
}
