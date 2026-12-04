import Foundation

struct PlanResult {
    var meals: [PlannedMeal]
    var average: Nutrients
    var messages: [String]
    var estimatedCost: Double? = nil
    var budgetExceeded = false
}

enum MealPlanner {
    static func library(_ foods: [FoodItem]) -> [Recipe] {
        let lookup = Dictionary(foods.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let templates: [(String, String, Int, [(Int, Double)], String)] = [
            ("Frango com arroz e feijão", "High Protein", 20, [(3, 150), (tacoChicken, 125), (tacoBeans, 100)],
             "Aqueça o arroz e o feijão já cozidos. Grelhe o frango até cozinhar por completo e monte o prato."),
            ("Prato de arroz integral e lentilha", "Vegetarianas", 20, [(1, 160), (577, 160), (tacoBroccoli, 100)],
             "Aqueça os grãos cozidos. Sirva com o brócolis cozido e ajuste os temperos."),
            ("Aveia, banana e iogurte", "Café da manhã", 5, [(7, 45), (tacoBanana, 110), (tacoYogurt, 170)],
             "Fatie a banana, misture o iogurte com a aveia e sirva."),
            ("Batata-doce e frango grelhado", "Pós-treino", 25, [(tacoSweetPotato, 170), (tacoChicken, 120), (tacoBroccoli, 100)],
             "Cozinhe a batata e o brócolis até ficarem macios. Grelhe o frango e sirva."),
            ("Tigela de arroz e feijão", "Econômicas", 10, [(3, 150), (tacoBeans, 170), (tacoBroccoli, 80)],
             "Aqueça os ingredientes já cozidos e tempere a gosto."),
            ("Ovos com pão francês", "Lanches rápidos", 15, [(tacoEgg, 100), (tacoBread, 50)],
             "Cozinhe os ovos, corte em fatias e sirva com o pão."),
            ("Iogurte com banana", "Pré-treino", 5, [(tacoYogurt, 200), (tacoBanana, 130), (7, 25)],
             "Misture o iogurte, a banana picada e os flocos de aveia."),
            ("Frango, brócolis e lentilha", "Cutting", 20, [(tacoChicken, 130), (tacoBroccoli, 140), (577, 150)],
             "Grelhe o frango e acompanhe de brócolis e lentilha cozidos."),
            ("Arroz integral, frango e legumes", "Almoço", 25, [(1, 160), (tacoChicken, 120), (tacoBroccoli, 130)],
             "Sirva o arroz integral e o brócolis cozidos com frango recém-grelhado."),
            ("Ovos, batata-doce e brócolis", "Jantar", 20, [(tacoEgg, 100), (tacoSweetPotato, 180), (tacoBroccoli, 100)],
             "Cozinhe os ovos, a batata e o brócolis separadamente. Monte o prato.")
        ]
        return templates.enumerated().compactMap { index, template in
            let (name, category, time, ingredients, instructions) = template
            let entries = ingredients.compactMap { code, grams in
                lookup["taco-\(code)"].flatMap { MealEntry(food: $0, amount: grams, unit: "g") }
            }
            guard entries.count == ingredients.count else { return nil }
            let id = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(index)))
            return Recipe(id: id, name: name, category: category, instructions: instructions, minutes: time, ingredients: entries)
        }
    }

    static func generate(days: Int, starting day: Date, profile: UserProfile, recipes: [Recipe],
                         prices: [String: Double] = [:], calendar: Calendar = .current) -> PlanResult {
        let candidates = recipes.filter { eligible($0, profile: profile) }
        guard !candidates.isEmpty else {
            return PlanResult(meals: [], average: .zero, messages: ["Nenhuma receita atende às preferências, restrições e ao tempo informados."])
        }
        let goal = NutritionEngine.goal(for: profile).target
        let slots = times(wake: profile.waking, sleep: profile.sleeping, workout: profile.lifting > 0 ? profile.workout : nil, count: profile.mealCount)
        var meals: [PlannedMeal] = []
        var uses: [String: Int] = [:]
        let dayCount = max(1, min(days, 7))
        let budget = profile.weeklyBudget.map { $0 * Double(dayCount) / 7 }
        let perSlotBudget = budget.map { $0 / Double(dayCount * max(1, slots.count)) }
        for offset in 0..<dayCount {
            guard let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: day)) else { continue }
            var remaining = goal
            for (index, minute) in slots.enumerated() {
                let target = remaining.scaled(1 / Double(slots.count - index))
                let ranked = candidates.compactMap { recipe -> (Recipe, Double)? in
                    guard recipe.total.kcal > 0,
                          let scaled = rescale(recipe, factor: min(2.5, max(0.35, target.kcal / recipe.total.kcal))) else { return nil }
                    let similarity = error(scaled.total, target)
                    let preferred = recipe.ingredients.filter { matchesList($0.food, profile.favorites) }.count
                    let available = recipe.ingredients.filter { matchesList($0.food, profile.pantry) }.count
                    let economical = profile.weeklyBudget != nil && recipe.category == "Econômicas" ? 0.12 : 0
                    let anchor = index == 0 && recipe.category == "Café da manhã" ? 0.16 : 0
                    let reuse = Double(uses[recipe.name, default: 0]) * 0.065
                    let bonus = Double(preferred) * 0.06 + Double(available) * 0.08 + economical + anchor
                    let pricePenalty: Double
                    if let available = perSlotBudget {
                        let estimate = cost(scaled.ingredients, prices: prices)
                        pricePenalty = estimate.map { max(0, $0 - available) / max(1, available) * 0.65 } ?? 0.18
                    } else { pricePenalty = 0 }
                    return (scaled, similarity + reuse + pricePenalty - bonus)
                }
                guard let selected = ranked.min(by: { $0.1 < $1.1 })?.0,
                      let time = dateAt(minute, from: date, calendar: calendar) else { continue }
                meals.append(PlannedMeal(recipe: selected, date: time))
                uses[selected.name, default: 0] += 1
                remaining = remainder(remaining, selected.total)
            }
        }
        let average = meals.reduce(Nutrients.zero) { $0 + $1.total }.scaled(1 / Double(dayCount))
        var messages: [String] = []
        if meals.count < profile.mealCount * dayCount { messages.append("O intervalo disponível comporta \(slots.count) refeições por dia com pelo menos 90 minutos entre elas.") }
        if error(average, goal) > 0.22 || meals.isEmpty {
            messages.append("As receitas disponíveis não atingem todas as metas. Revise os totais antes de usar o plano.")
        }
        let estimated = cost(meals.flatMap(\.recipe.ingredients), prices: prices)
        let budgetExceeded = budget.flatMap { limit in estimated.map { $0 > limit } } ?? false
        if let budget {
            if budgetExceeded { messages.append("O plano excede o orçamento de R$ \(budget.display) para o período. Ajuste as receitas, preços ou orçamento.") }
            else if estimated == nil { messages.append("Cadastre os preços que faltam para verificar o orçamento de R$ \(budget.display) no período.") }
        }
        return PlanResult(meals: meals, average: average, messages: messages,
                          estimatedCost: estimated, budgetExceeded: budgetExceeded)
    }

    static func eligible(_ recipe: Recipe, profile: UserProfile) -> Bool {
        guard !recipe.ingredients.isEmpty, recipe.minutes <= profile.prepMinutes else { return false }
        let sensitive = [profile.allergies, profile.restrictions, profile.excluded].joined(separator: ",").searchKey
        let tags = sensitive.split(whereSeparator: { ",;\n".contains($0) }).map(String.init)
        let vegetarian = sensitive.contains("vegetarian"), vegan = sensitive.contains("vegan")
        let gluten = sensitive.contains("gluten"), lactose = sensitive.contains("lactose")
        let animalTerms = ["carne", "frango", "bife", "peixe", "atum", "sardinha", "suin", "costela", "camarao"]
        let dairyTerms = ["leite", "iogurte", "queijo", "whey", "manteiga", "requeijao"]
        return recipe.ingredients.allSatisfy { entry in
            let name = (entry.food.name + " " + entry.food.category).searchKey
            if (vegetarian || vegan) && animalTerms.contains(where: name.contains) { return false }
            if vegan && (name.contains("ovo") || name.contains("mel")) { return false }
            if (vegan || lactose) && dairyTerms.contains(where: name.contains) { return false }
            if gluten && ["trigo", "centeio", "cevada", "pao", "aveia", "macarrao"].contains(where: name.contains) { return false }
            if sensitive.contains("leite") && dairyTerms.contains(where: name.contains) { return false }
            if sensitive.contains("ovo") && ["ovo", "maionese"].contains(where: name.contains) { return false }
            return !tags.contains { matches(entry.food, $0) }
        }
    }

    static func equivalent(to entry: MealEntry, candidates: [FoodItem], profile: UserProfile) -> [MealEntry] {
        guard entry.total.kcal > 0, !entry.food.category.isEmpty else { return [] }
        return candidates.compactMap { food -> MealEntry? in
            guard food.id != entry.food.id, food.category == entry.food.category, food.nutrients.kcal > 10,
                  food.basis == entry.food.basis, matchesPreparation(entry.food, food),
                  let replacement = MealEntry(food: food, amount: (entry.total.kcal * 100 / food.nutrients.kcal).rounded(),
                                              unit: food.basis.rawValue),
                  (10...500).contains(replacement.baseAmount),
                  eligible(Recipe(name: food.name, minutes: 0, ingredients: [replacement]), profile: profile)
            else { return nil }
            return replacement
        }.sorted { error($0.total, entry.total) < error($1.total, entry.total) }.prefix(5).map { $0 }
    }

    private static func matchesPreparation(_ a: FoodItem, _ b: FoodItem) -> Bool {
        let preparations = ["cru", "cozid", "grelhad", "assad", "frit"]
        func preparation(_ food: FoodItem) -> String? {
            preparations.first { prefix in food.name.terms.contains { $0.hasPrefix(prefix) } }
        }
        return preparation(a) == preparation(b)
    }

    static func times(wake: Int, sleep: Int, workout: Int?, count: Int) -> [Int] {
        let end = (sleep <= wake ? sleep + 1440 : sleep) - 30
        let start = wake + 30
        let available = end - start
        guard available >= 0 else { return [] }
        let slots = min(count, available / 90 + 1)
        guard slots >= 2 else { return [start] }
        var times = (0..<slots).map { start + $0 * available / (slots - 1) }
        guard let workout else { return times }
        let training = workout < wake ? workout + 1440 : workout
        for proposed in [training - 90, training + 60] where proposed >= start && proposed <= end {
            guard let index = times.indices.min(by: { abs(times[$0] - proposed) < abs(times[$1] - proposed) }) else { continue }
            if (index == 0 || proposed - times[index - 1] >= 90) &&
                (index == times.count - 1 || times[index + 1] - proposed >= 90) { times[index] = proposed }
        }
        return times
    }

    static func dateAt(_ minute: Int, from date: Date, calendar: Calendar = .current) -> Date? {
        guard let day = calendar.date(byAdding: .day, value: minute / 1440, to: calendar.startOfDay(for: date)) else { return nil }
        return calendar.date(bySettingHour: (minute % 1440) / 60, minute: minute % 60, second: 0, of: day)
    }

    static func shopping(_ plan: [PlannedMeal], existing: [ShoppingItem]) -> [ShoppingItem] {
        var items: [String: ShoppingItem] = [:]
        for entry in plan.flatMap(\.recipe.ingredients) {
            let id = entry.food.id
            let old = existing.first { $0.id == id }
            var item = items[id] ?? ShoppingItem(id: id, name: entry.food.name, amount: 0, basis: entry.food.basis,
                                                 checked: old?.checked ?? false)
            item.amount += entry.baseAmount
            items[id] = item
        }
        return items.values.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    static func cost(_ entries: [MealEntry], prices: [String: Double]) -> Double? {
        guard !entries.isEmpty else { return nil }
        var total = 0.0
        for entry in entries {
            guard let price = prices[entry.food.id], (0...100_000).contains(price) else { return nil }
            total += price * entry.baseAmount / 1000
        }
        return total
    }

    private static func matches(_ food: FoodItem, _ terms: String) -> Bool {
        let query = terms.terms.filter { !["de", "da", "do", "sem", "nao", "consumo"].contains($0) }
        return !query.isEmpty && query.allSatisfy { term in food.name.terms.contains { $0.hasPrefix(term) } }
    }

    private static func matchesList(_ food: FoodItem, _ list: String) -> Bool {
        list.split(whereSeparator: { ",;\n".contains($0) }).contains { matches(food, String($0)) }
    }

    private static func rescale(_ recipe: Recipe, factor: Double) -> Recipe? {
        var scaled = recipe
        scaled.ingredients = recipe.ingredients.compactMap {
            MealEntry(food: $0.food, amount: max(1, ($0.baseAmount * factor).rounded()), unit: $0.food.basis.rawValue)
        }
        return scaled.ingredients.count == recipe.ingredients.count ? scaled : nil
    }

    private static func error(_ total: Nutrients, _ goal: Nutrients) -> Double {
        func distance(_ actual: Double?, _ target: Double?) -> Double {
            guard let target else { return 0 }
            guard let actual else { return 1 }
            return abs(actual - target) / max(1, target)
        }
        return 0.45 * distance(total.kcal, goal.kcal) + 0.27 * distance(total.protein, goal.protein) +
            0.12 * distance(total.carbs, goal.carbs) + 0.10 * distance(total.fat, goal.fat) +
            0.06 * distance(total.fiber, goal.fiber)
    }

    private static func remainder(_ target: Nutrients, _ used: Nutrients) -> Nutrients {
        func remaining(_ a: Double?, _ b: Double?) -> Double? { a.map { max(0, $0 - (b ?? 0)) } }
        return Nutrients(kcal: max(0, target.kcal - used.kcal), protein: remaining(target.protein, used.protein),
                         carbs: remaining(target.carbs, used.carbs), fat: remaining(target.fat, used.fat),
                         fiber: remaining(target.fiber, used.fiber))
    }

    private static let tacoChicken = 410
    private static let tacoBeans = 561
    private static let tacoBroccoli = 100
    private static let tacoBanana = 182
    private static let tacoYogurt = 448
    private static let tacoSweetPotato = 88
    private static let tacoEgg = 488
    private static let tacoBread = 53
}
