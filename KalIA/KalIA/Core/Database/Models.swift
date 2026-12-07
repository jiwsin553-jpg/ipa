import Foundation

enum FoodBasis: String, Codable, CaseIterable, Identifiable {
    case grams = "g", milliliters = "ml"
    var id: Self { self }
}

enum FoodSource: String, Codable {
    case photo = "NutriConsistNet V2 · estimativa visual"
    case taco = "TACO · NEPA/UNICAMP", openFoodFacts = "Open Food Facts · ODbL", manual = "Cadastro pessoal"
}

struct FoodPortion: Codable, Identifiable {
    var name: String
    var amount: Double
    var id: String { name }
}

struct FoodItem: Codable, Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var brand: String? = nil
    var category: String = ""
    var barcode: String? = nil
    var basis = FoodBasis.grams
    var nutrients: Nutrients
    var portions: [FoodPortion] = []
    var source = FoodSource.manual
    var updated: String? = nil
    var micronutrients: [String: Double]? = nil
    var originalSource: FoodSource? = nil

    var attribution: String {
        originalSource.map { "\(source.rawValue) · \($0.rawValue)" } ?? source.rawValue
    }

    var valid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        nutrients.valid && nutrients.kcal <= 1_000 &&
        portions.allSatisfy { !$0.name.isEmpty && (0.01...10_000).contains($0.amount) } &&
        Set(portions.map(\.name)).count == portions.count
    }

    func baseAmount(_ quantity: Double, unit: String) -> Double? {
        guard (0.01...10_000).contains(quantity) else { return nil }
        let multiplier = unit == basis.rawValue ? 1 : portions.first { $0.name == unit }?.amount
        guard let multiplier, (0.01...20_000).contains(quantity * multiplier) else { return nil }
        return quantity * multiplier
    }

    var units: [String] { [basis.rawValue] + portions.map(\.name).filter { $0 != basis.rawValue } }
}

struct MealEntry: Codable, Identifiable {
    var id = UUID()
    var food: FoodItem
    var amount: Double
    var baseAmount: Double
    var unit: String
    var recognizedFoodNames: [String]? = nil
    var total: Nutrients { food.nutrients.scaled(baseAmount / 100) }

    init?(food: FoodItem, amount: Double, unit: String) {
        guard let base = food.baseAmount(amount, unit: unit) else { return nil }
        self.food = food
        self.amount = amount
        self.baseAmount = base
        self.unit = unit
    }

    var valid: Bool { food.valid && food.baseAmount(amount, unit: unit) == baseAmount }
}

struct Meal: Codable, Identifiable {
    static let defaults = ["Café da manhã", "Lanche da manhã", "Almoço", "Lanche da tarde", "Pré-treino", "Pós-treino", "Jantar", "Ceia"]

    var id = UUID()
    var name: String
    var date: Date
    var entries: [MealEntry] = []
    var photo: Data? = nil
    var notes = ""
    var planID: UUID? = nil
    var total: Nutrients { entries.reduce(.zero) { $0 + $1.total } }

    func copied(to day: Date, calendar: Calendar = .current) -> Self {
        var copy = self
        copy.id = UUID()
        copy.planID = nil
        let time = calendar.dateComponents([.hour, .minute], from: date)
        copy.date = calendar.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0, of: day) ?? day
        return copy
    }
}

struct Recipe: Codable, Identifiable {
    static let categories = ["High Protein", "Cutting", "Econômicas", "Pré-treino", "Pós-treino", "Café da manhã", "Almoço", "Jantar", "Lanches rápidos", "Vegetarianas"]
    var id = UUID()
    var name: String
    var category = "Almoço"
    var instructions = ""
    var minutes = 15
    var ingredients: [MealEntry] = []
    var total: Nutrients { ingredients.reduce(.zero) { $0 + $1.total } }
}

struct PlannedMeal: Codable, Identifiable {
    var id = UUID()
    var recipe: Recipe
    var date: Date
    var total: Nutrients { recipe.total }
}

struct BodyRecord: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var weight: Double? = nil
    var waist: Double? = nil
    var bodyFat: Double? = nil
    var measurements = ""
    var training = ""
    var photo: Data? = nil

    var valid: Bool {
        optionalInRange(weight, 20...400) && optionalInRange(waist, 30...300) &&
        optionalInRange(bodyFat, 1...75) &&
        (weight != nil || waist != nil || bodyFat != nil || photo != nil || !measurements.isEmpty || !training.isEmpty)
    }
}

struct ShoppingItem: Codable, Identifiable {
    var id: String
    var name: String
    var amount: Double
    var basis: FoodBasis
    var checked = false
}

enum Theme: String, Codable, CaseIterable, Identifiable {
    case automatic = "Sistema", dark = "Escuro", light = "Claro"
    var id: Self { self }
}

struct Reminder: Codable, Identifiable {
    static let names = ["Horário da refeição", "Registro alimentar", "Planejamento de amanhã", "Registro de peso", "Revisão semanal", "Lista de compras"]
    var id = UUID()
    var title: String
    var enabled = false
    var minute = 1080
    var weekday = 0
}

struct Preferences: Codable {
    var theme = Theme.automatic
    var locked = false
    var achievements = true
    var onlineBarcode = false
    var silent = false
    var silentStart = 1320
    var silentEnd = 420
    var reminders = Reminder.names.map { Reminder(title: $0) }
    var mealNames = Meal.defaults
    var foodPrices: [String: Double]? = nil
    var cookingYields: [String: Double]? = nil
}

struct AppData: Codable {
    var version = 1
    var profile: UserProfile? = nil
    var foods: [FoodItem] = []
    var cachedProducts: [FoodItem] = []
    var meals: [Meal] = []
    var favorites: [Meal] = []
    var recipes: [Recipe] = []
    var plan: [PlannedMeal] = []
    var shopping: [ShoppingItem] = []
    var progress: [BodyRecord] = []
    var settings = Preferences()

    var valid: Bool {
        version == 1 && (profile?.valid ?? true) &&
        unique(foods, id: \.id) && unique(cachedProducts, id: \.id) &&
        unique(meals, id: \.id) && unique(favorites, id: \.id) &&
        unique(recipes, id: \.id) && unique(plan, id: \.id) &&
        unique(progress, id: \.id) && unique(shopping, id: \.id) &&
        foods.allSatisfy { $0.valid && $0.source == .manual } &&
        cachedProducts.allSatisfy { $0.valid && $0.source == .openFoodFacts } &&
        (meals + favorites).allSatisfy { unique($0.entries, id: \.id) && $0.entries.allSatisfy(\.valid) } &&
        (recipes + plan.map(\.recipe)).allSatisfy { unique($0.ingredients, id: \.id) && $0.ingredients.allSatisfy(\.valid) } &&
        progress.allSatisfy(\.valid) && shopping.allSatisfy { (0...100_000).contains($0.amount) } &&
        (settings.foodPrices?.values.allSatisfy { (0...100_000).contains($0) } ?? true) &&
        unique(settings.reminders, id: \.id) && (0..<1440).contains(settings.silentStart) &&
        (0..<1440).contains(settings.silentEnd) &&
        settings.reminders.allSatisfy { (0..<1440).contains($0.minute) && (0...7).contains($0.weekday) }
    }

    private func unique<T, ID: Hashable>(_ items: [T], id: KeyPath<T, ID>) -> Bool {
        Set(items.map { $0[keyPath: id] }).count == items.count
    }

    func meals(on date: Date, calendar: Calendar = .current) -> [Meal] {
        meals.filter { calendar.isDate($0.date, inSameDayAs: date) }.sorted { $0.date < $1.date }
    }

    func total(on date: Date, calendar: Calendar = .current) -> Nutrients {
        meals(on: date, calendar: calendar).reduce(.zero) { $0 + $1.total }
    }

    func csv() -> String {
        let heading = "data;refeição;alimento;quantidade;unidade;kcal;proteína_g;carboidrato_g;gordura_g;fibra_g;fonte"
        let rows = meals.sorted { $0.date < $1.date }.flatMap { meal in
            meal.entries.map { entry -> String in
                let total = entry.total
                return [meal.date.ISO8601Format().csvCell, meal.name.csvCell, entry.food.name.csvCell,
                        entry.amount.display.csvCell, entry.unit.csvCell, total.kcal.display.csvCell,
                        (total.protein?.display ?? "").csvCell, (total.carbs?.display ?? "").csvCell,
                        (total.fat?.display ?? "").csvCell, (total.fiber?.display ?? "").csvCell, entry.food.attribution.csvCell]
                    .joined(separator: ";")
            }
        }
        return ([heading] + rows).joined(separator: "\r\n")
    }
}
