import Foundation
import UIKit
import Vision
import XCTest
@testable import KalIA

final class NutritionTests: XCTestCase {
    func testPhotoAnalysisOnBundledMeal() async throws {
        let bundle = Bundle(for: AppModel.self)
        let photo = try XCTUnwrap(UIImage(named: "BrazilianMeal", in: bundle, compatibleWith: nil)?.jpegData(compressionQuality: 0.9))
        let foods = try FoodCatalog(bundle: bundle).bundled
        let entries = try await MealPhotoAnalysis.analyze(photo, foods: foods)
        let plate = try XCTUnwrap(entries.first)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(plate.food.source, .photo)
        let expected = foods.filter { ["taco-3", "taco-573", "taco-410", "taco-157"].contains($0.id) }
        XCTAssertFalse(Set(plate.recognizedFoodNames ?? []).isDisjoint(with: expected.map(\.name) + ["Arroz", "Feijão", "Frango", "Tomate"]))
        XCTAssertTrue(entries.allSatisfy { $0.valid && $0.total.kcal > 0 })
    }
    func testWholePlateOnHeldOutMeals() async throws {
        let bundle = Bundle(for: NutritionTests.self)
        let manifest = try XCTUnwrap(bundle.url(forResource: "plate-reference", withExtension: "csv"))
        let rows = try String(contentsOf: manifest, encoding: .utf8).split(whereSeparator: \.isNewline).dropFirst()
        let foods = try FoodCatalog(bundle: Bundle(for: AppModel.self)).bundled
        var errors: [Double] = [], massErrors: [Double] = []
        var paired: [Double] = [], baseline: [Double] = []
        for row in rows {
            let fields = row.split(separator: ",")
            let url = try XCTUnwrap(bundle.url(forResource: String(fields[0]), withExtension: "jpg"))
            let kcal = try XCTUnwrap(Double(fields[1]))
            let grams = try XCTUnwrap(Double(fields[2]))
            let previous = try XCTUnwrap(Double(fields[3]))
            let entries = try await MealPhotoAnalysis.analyze(Data(contentsOf: url), foods: foods)
            guard let plate = entries.first, plate.food.source == .photo else { continue }
            let error = abs(plate.total.kcal - kcal)
            errors.append(error)
            massErrors.append(abs(plate.amount - grams))
            if previous > 0 {
                paired.append(error)
                baseline.append(abs(previous - kcal))
            }
        }
        func mean(_ x: [Double]) -> Double { x.reduce(0, +) / Double(max(1, x.count)) }
        print("PLATE_BENCH returned=\(errors.count)/\(rows.count) kcalMAE=\(mean(errors)) massMAE=\(mean(massErrors)) paired=\(paired.count) old=\(mean(baseline)) new=\(mean(paired))")
        XCTAssertEqual(rows.count, 64)
        XCTAssertGreaterThanOrEqual(errors.count, 58)
        XCTAssertGreaterThanOrEqual(paired.count, 26)
        XCTAssertLessThan(mean(errors), 54)
        XCTAssertLessThan(mean(massErrors), 36)
        XCTAssertLessThan(mean(paired), mean(baseline))
    }
    func testBrazilianMealsAgainstPreviousEstimator() async throws {
        let bundle = Bundle(for: NutritionTests.self)
        guard bundle.url(forResource: "emei-55", withExtension: "png") != nil else {
            throw XCTSkip("Use a opção brazilian_test para incluir as fotos de referência.")
        }
        let foods = try FoodCatalog(bundle: Bundle(for: AppModel.self)).bundled
        // Serving weights from the manual. Kcal use representative prepared TACO foods.
        let dishes: [(page: Int, mass: Double, kcal: Double?, expected: [String])] = [
            (53,276,325.88,["arroz","lentilha","frango","agrião"]),
            (55,252,313.06,["arroz","feijão","carne bovina","couve"]),
            (57,241,271.95,["arroz","feijão","ovo","beterraba"]),
            (58,255,284.94,["arroz","feijão","carne bovina","abobrinha"]),
            (59,295,293.12,["arroz","feijão","peixe","acelga"]),
            (61,280,336.09,["arroz","feijão","frango","mandioquinha"]),
            (62,280,311.69,["arroz","feijão","frango","berinjela"]),
            (52,259,nil,["arroz","feijão","ovo","escarola"]),
            (56,275,nil,["arroz","feijão","salsicha","purê"])
        ]
        var baselineWeightError = Double.infinity
        var baselineCalorieError = Double.infinity
        var baselineHits = 0
        var baselineReturned = 0
        for regional in [false, true] {
            var massErrors = [Double](), calorieErrors = [Double]()
            var correct = 0, named = 0
            for dish in dishes {
                let url = try XCTUnwrap(bundle.url(forResource: "emei-\(dish.page)", withExtension: "png"))
                let entries = try await MealPhotoAnalysis.analyze(Data(contentsOf: url), foods: foods, useRegionalAnalysis: regional)
                let names = entries.flatMap { $0.recognizedFoodNames ?? [$0.food.name] }
                let labels = Set(names.map { name -> String in
                    let lower = name.lowercased()
                    if lower.contains("carne, bovina") { return "carne bovina" }
                    if lower.contains("merluza") { return "peixe" }
                    if lower.contains("baroa") { return "mandioquinha" }
                    return lower.components(separatedBy: ",")[0]
                })
                let mass = entries.reduce(0) { $0 + $1.amount }
                let kcal = entries.reduce(0) { $0 + $1.total.kcal }
                if !entries.isEmpty {
                    massErrors.append(abs(mass - dish.mass))
                    if let reference = dish.kcal { calorieErrors.append(abs(reference - kcal)) }
                }
                correct += labels.intersection(dish.expected).count
                named += labels.count
                print("BR_DISH regional=\(regional) page=\(dish.page) grams=\(mass) kcal=\(kcal) labels=\(labels.sorted())")
            }
            let weightError = massErrors.reduce(0,+) / Double(max(1, massErrors.count))
            let calorieError = calorieErrors.reduce(0,+) / Double(max(1, calorieErrors.count))
            if regional {
                XCTAssertGreaterThanOrEqual(massErrors.count, baselineReturned)
                XCTAssertLessThan(weightError, baselineWeightError)
                XCTAssertLessThan(calorieError, baselineCalorieError)
                XCTAssertGreaterThan(correct, baselineHits)
            } else {
                baselineReturned = massErrors.count
                baselineWeightError = weightError
                baselineCalorieError = calorieError
                baselineHits = correct
            }
            XCTAssertGreaterThanOrEqual(massErrors.count, 7)
            print("BR_TOTAL regional=\(regional) served=\(massErrors.count)/9 correct=\(correct)/36 reported=\(named) kcalMAE=\(calorieErrors.reduce(0,+)/Double(max(1, calorieErrors.count))) gramsMAE=\(massErrors.reduce(0,+)/Double(max(1, massErrors.count)))")
        }
    }
    @MainActor
    func testAutomaticPhotoRegistration() async throws {
        let model = AppModel()
        let photo = try XCTUnwrap(UIImage(named: "BrazilianMeal")?.jpegData(compressionQuality: 0.9))
        let before = model.data.meals.count
        await model.registerPhoto(Data())
        XCTAssertEqual(model.data.meals.count, before)
        await model.registerPhoto(photo)
        XCTAssertEqual(model.data.meals.count, before + 1)
        let meal = try XCTUnwrap(model.data.meals.last)
        defer { model.update { $0.meals.removeAll { $0.id == meal.id } } }
        XCTAssertEqual(meal.photo, photo)
        XCTAssertGreaterThan(meal.total.kcal, 0)
        XCTAssertTrue(try LocalStore().load().meals.contains { $0.id == meal.id })
    }
    func testPhotoReferencesUseCatalogPortions() throws {
        let catalog = try FoodCatalog(bundle: Bundle(for: AppModel.self)).bundled
        for ref in MealPhotoAnalysis.references.values {
            let food = try XCTUnwrap(catalog.first { $0.id == "taco-\(ref.code)" })
            let entry = try XCTUnwrap(MealEntry(food: food, amount: ref.grams, unit: "g"))
            XCTAssertTrue(entry.valid)
        }
    }
    func testPhotoPortionRespondsToVisibleExtent() {
        XCTAssertEqual(MealPhotoAnalysis.portion(reference: 100, fraction: 0.0625), 50)
        XCTAssertEqual(MealPhotoAnalysis.portion(reference: 100, fraction: 0.5625), 150)
        XCTAssertEqual(MealPhotoAnalysis.portion(reference: 100, fraction: 0.25), 100)
    }
    func testMifflinAndActivityFactor() {
        var profile = UserProfile(name: "Teste", age: 30, height: 180, weight: 80)
        profile.activity = .moderate
        profile.lifting = 4
        let goal = NutritionEngine.goal(for: profile)
        XCTAssertEqual(goal.basal, 1780, accuracy: 0.001)
        XCTAssertEqual(goal.expenditure, 2759, accuracy: 0.001)
        profile.lifting = 2
        XCTAssertEqual(NutritionEngine.goal(for: profile).expenditure, goal.expenditure)
        profile.sex = .female
        XCTAssertEqual(NutritionEngine.goal(for: profile).basal, 1614, accuracy: 0.001)
    }

    func testCuttingAndManualTargets() throws {
        var profile = UserProfile(name: "Teste", age: 30, height: 180, weight: 80)
        profile.activity = .moderate
        profile.objective = .cutting
        profile.lifting = 4
        let goal = NutritionEngine.goal(for: profile)
        XCTAssertEqual(goal.target.kcal, 2345)
        XCTAssertEqual(goal.target.protein, 160)
        let proteinEnergy = try XCTUnwrap(goal.target.protein) * 4
        let carbEnergy = try XCTUnwrap(goal.target.carbs) * 4
        let fatEnergy = try XCTUnwrap(goal.target.fat) * 9
        let macros = proteinEnergy + carbEnergy + fatEnergy
        XCTAssertLessThan(goal.target.kcal - macros, 4)
        XCTAssertEqual(goal.perMeal.reduce(.zero) { $0 + $1.kcal }, goal.target.kcal, accuracy: 0.001)
        profile.manual = Nutrients(kcal: 2200, protein: 130)
        XCTAssertEqual(NutritionEngine.goal(for: profile).target, profile.manual)
    }

    func testPortionsAndMissingNutrients() throws {
        let food = FoodItem(name: "Teste", nutrients: Nutrients(kcal: 120, protein: 5),
                            portions: [FoodPortion(name: "fatia", amount: 30)])
        let entry = try XCTUnwrap(MealEntry(food: food, amount: 2, unit: "fatia"))
        XCTAssertEqual(entry.baseAmount, 60)
        XCTAssertEqual(entry.total.kcal, 72, accuracy: 0.001)
        XCTAssertEqual(entry.total.protein, 3)
        XCTAssertNil(entry.total.carbs)
        XCTAssertNil(MealEntry(food: food, amount: 1, unit: "ml"))
        XCTAssertNil(MealEntry(food: food, amount: -.infinity, unit: "g"))
        let meal = Meal(name: "Teste", date: .now, entries: [entry, entry])
        XCTAssertEqual(meal.total.kcal, 144, accuracy: 0.001)
        XCTAssertNil(meal.total.fat)
    }

    func testSearchAndCatalogOffline() throws {
        let catalog = try FoodCatalog(bundle: Bundle(for: AppModel.self))
        XCTAssertEqual(catalog.bundled.count, 591)
        XCTAssertTrue(FoodCatalog.search("aroz integral cozido", in: catalog.bundled).contains { $0.id == "taco-1" })
        XCTAssertTrue(FoodCatalog.search("feijao carioca", in: catalog.bundled).contains { $0.id == "taco-561" })
        XCTAssertTrue(FoodCatalog.search("impossivel123", in: catalog.bundled).isEmpty)
        XCTAssertEqual(MealPlanner.library(catalog.bundled).count, 10)
    }

    func testPlanAdaptsAndReportsIncompatibility() throws {
        let catalog = try FoodCatalog(bundle: Bundle(for: AppModel.self))
        let library = MealPlanner.library(catalog.bundled)
        var profile = UserProfile(name: "Teste")
        profile.restrictions = "vegetariana, lactose"
        let starting = Date(timeIntervalSince1970: 1_700_000_000)
        let result = MealPlanner.generate(days: 7, starting: starting, profile: profile, recipes: library)
        XCTAssertEqual(result.meals.count, 28)
        XCTAssertTrue(result.meals.allSatisfy { MealPlanner.eligible($0.recipe, profile: profile) })
        XCTAssertFalse(MealPlanner.shopping(result.meals, existing: []).isEmpty)
        let sample = try XCTUnwrap(result.meals.first?.recipe.ingredients.first)
        XCTAssertNil(MealPlanner.cost([sample], prices: [:]))
        XCTAssertEqual(try XCTUnwrap(MealPlanner.cost([sample], prices: [sample.food.id: 10])), sample.baseAmount / 100, accuracy: 0.001)
        profile.prepMinutes = 0
        XCTAssertTrue(MealPlanner.generate(days: 1, starting: starting, profile: profile, recipes: library).meals.isEmpty)
        let times = MealPlanner.times(wake: 11 * 60, sleep: 22 * 60, workout: 16 * 60, count: 6)
        XCTAssertEqual(times.count, 6)
        XCTAssertTrue(zip(times, times.dropFirst()).allSatisfy { $0.1 - $0.0 >= 90 })
    }

    func testDaySwitchAndProgress() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -10_800))
        let time = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 23, minute: 55)))
        let next = time.addingTimeInterval(600)
        let food = FoodItem(name: "Teste", nutrients: Nutrients(kcal: 50))
        let item = try XCTUnwrap(MealEntry(food: food, amount: 100, unit: "g"))
        var data = AppData()
        data.meals = [Meal(name: "Ceia", date: time, entries: [item])]
        XCTAssertEqual(data.total(on: time, calendar: calendar).kcal, 50)
        XCTAssertEqual(data.total(on: next, calendar: calendar).kcal, 0)
        XCTAssertEqual(ProgressMetrics.period(data, days: 7, ending: next, calendar: calendar).logDays, 1)
    }
}
