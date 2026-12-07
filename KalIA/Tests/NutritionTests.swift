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
        let ids = Set(entries.map(\.food.id))
        XCTAssertFalse(ids.isDisjoint(with: ["taco-3", "taco-573", "taco-410", "taco-157"]),
                       "Foto do prato feito. Itens reconhecidos: \(ids)")
        XCTAssertTrue(entries.allSatisfy { $0.valid && $0.total.kcal > 0 })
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
