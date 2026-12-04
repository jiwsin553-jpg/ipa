import Foundation

struct Nutrients: Codable, Equatable {
    var kcal: Double = 0
    var protein: Double? = nil
    var carbs: Double? = nil
    var fat: Double? = nil
    var fiber: Double? = nil
    var sugars: Double? = nil
    var saturatedFat: Double? = nil
    var sodium: Double? = nil

    static let zero = Self(kcal: 0, protein: 0, carbs: 0, fat: 0, fiber: 0, sugars: 0, saturatedFat: 0, sodium: 0)

    var valid: Bool {
        [kcal, protein, carbs, fat, fiber, sugars, saturatedFat, sodium].compactMap { $0 }
            .allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 100_000 }
    }

    func scaled(_ factor: Double) -> Self {
        Self(kcal: kcal * factor, protein: protein.map { $0 * factor }, carbs: carbs.map { $0 * factor },
             fat: fat.map { $0 * factor }, fiber: fiber.map { $0 * factor }, sugars: sugars.map { $0 * factor },
             saturatedFat: saturatedFat.map { $0 * factor }, sodium: sodium.map { $0 * factor })
    }

    static func + (lhs: Self, rhs: Self) -> Self {
        func sum(_ a: Double?, _ b: Double?) -> Double? {
            guard let a, let b else { return nil }
            return a + b
        }
        return Self(kcal: lhs.kcal + rhs.kcal, protein: sum(lhs.protein, rhs.protein), carbs: sum(lhs.carbs, rhs.carbs),
                    fat: sum(lhs.fat, rhs.fat), fiber: sum(lhs.fiber, rhs.fiber), sugars: sum(lhs.sugars, rhs.sugars),
                    saturatedFat: sum(lhs.saturatedFat, rhs.saturatedFat), sodium: sum(lhs.sodium, rhs.sodium))
    }
}

enum MetabolicSex: String, Codable, CaseIterable, Identifiable {
    case male = "Masculino", female = "Feminino"
    var id: Self { self }
}

enum Activity: String, Codable, CaseIterable, Identifiable {
    case sedentary = "Sedentária", light = "Leve", moderate = "Moderada", high = "Alta", veryHigh = "Muito alta"
    var id: Self { self }
    var factor: Double {
        switch self {
        case .sedentary: return 1.2
        case .light: return 1.375
        case .moderate: return 1.55
        case .high: return 1.725
        case .veryHigh: return 1.9
        }
    }
}

enum Objective: String, Codable, CaseIterable, Identifiable {
    case cutting = "Cutting", recomp = "Recomposição", maintain = "Manutenção", gain = "Ganho muscular", custom = "Personalizado"
    var id: Self { self }
}

struct UserProfile: Codable {
    var name = ""
    var age = 25
    var sex = MetabolicSex.male
    var height = 170.0
    var weight = 70.0
    var desiredWeight: Double?
    var bodyFat: Double?
    var waist: Double?
    var lifting = 0
    var workoutDuration = 45
    var cardio = 0
    var activity = Activity.sedentary
    var waking = 420
    var sleeping = 1320
    var workout = 1080
    var mealCount = 4
    var favorites = ""
    var excluded = ""
    var allergies = ""
    var restrictions = ""
    var pantry = ""
    var weeklyBudget: Double?
    var prepMinutes = 30
    var supplements = ""
    var objective = Objective.maintain
    var cuttingPercent = 15.0
    var manual: Nutrients?

    var valid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (18...110).contains(age) && (80...260).contains(height) && (20...400).contains(weight) &&
        (2...6).contains(mealCount) && (10...20).contains(cuttingPercent) &&
        optionalInRange(desiredWeight, 20...400) && optionalInRange(bodyFat, 1...75) &&
        optionalInRange(waist, 30...300) && optionalInRange(weeklyBudget, 0...1_000_000) &&
        [waking, sleeping, workout].allSatisfy { (0..<1440).contains($0) } &&
        (0...7).contains(lifting) && (0...7).contains(cardio) &&
        (0...360).contains(workoutDuration) && (0...720).contains(prepMinutes) &&
        (objective != .custom || manual != nil) &&
        (manual.map { $0.valid && (1...15_000).contains($0.kcal) } ?? true)
    }
}

func optionalInRange(_ value: Double?, _ range: ClosedRange<Double>) -> Bool {
    value.map(range.contains) ?? true
}

struct NutritionGoal {
    var basal: Double
    var expenditure: Double
    var target: Nutrients
    var difference: Double { target.kcal - expenditure }

    var perMeal: [Nutrients] = []
}

enum NutritionEngine {
    static func goal(for profile: UserProfile) -> NutritionGoal {
        let constant = profile.sex == .male ? 5.0 : -161.0
        let basal = 10 * profile.weight + 6.25 * profile.height - 5 * Double(profile.age) + constant
        let expenditure = basal * profile.activity.factor
        let adjustment: Double
        switch profile.objective {
        case .cutting: adjustment = -profile.cuttingPercent / 100
        case .recomp: adjustment = -0.05
        case .maintain, .custom: adjustment = 0
        case .gain: adjustment = 0.08
        }
        let kcal = max(basal, expenditure * (1 + adjustment), 1_400).rounded()
        let desiredProtein = profile.weight * (profile.lifting > 0 ? (profile.objective == .cutting ? 2 : 1.6) : 1.2)
        let protein = min(desiredProtein, kcal * 0.35 / 4).rounded(.down)
        let fat = (kcal * 0.28 / 9).rounded(.down)
        let carbs = ((kcal - protein * 4 - fat * 9) / 4).rounded(.down)
        let target = profile.manual ?? Nutrients(kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: (kcal * 0.014).rounded())
        let count = max(1, min(profile.mealCount, 6))
        return NutritionGoal(basal: basal, expenditure: expenditure, target: target,
                             perMeal: Array(repeating: target.scaled(1 / Double(count)), count: count))
    }
}

extension String {
    var searchKey: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased()
    }

    var terms: [String] {
        searchKey.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    var decimalNumber: Double? {
        Double(trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "."))
    }

    var csvCell: String {
        let guarded = first.map { "=+-@\t\r".contains($0) } == true ? "'" + self : self
        return "\"" + guarded.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

extension Double {
    var display: String { formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "pt_BR"))) }
}
