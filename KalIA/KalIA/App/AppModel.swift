import Foundation
import SwiftUI
#if KALIA_WIDGETS
import WidgetKit
#endif

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var day = Calendar.current.startOfDay(for: .now)
    @Published var errorMessage: String?
    @Published private(set) var bootError: String?
    private(set) var catalog: [FoodItem] = []
    private var store: LocalStore?

    init() { reload() }

    func reload() {
        do {
            let candidate = try LocalStore()
            data = try candidate.load()
            catalog = try FoodCatalog().bundled
            store = candidate
            bootError = nil
            refreshWidgets()
        } catch {
            store = nil
            bootError = error.localizedDescription
        }
    }

    @Published private(set) var analyzingPhoto = false
    @Published private(set) var photoMessage: String?

    func registerPhoto(_ photo: Data) async {
        guard !analyzingPhoto else { return }
        analyzingPhoto = true
        photoMessage = nil
        let date = Date.now
        defer { analyzingPhoto = false }
        do {
            let entries = try await MealPhotoAnalysis.analyze(photo, foods: catalog)
            guard !entries.isEmpty else {
                photoMessage = "Nenhum alimento reconhecido. Tente uma foto mais próxima, com boa luz."
                return
            }
            let meal = Meal(name: "Refeição por foto", date: date, entries: entries, photo: photo)
            if save(meal) {
                photoMessage = "Salvo no histórico · \(meal.total.kcal.display) kcal nos alimentos identificados."
            }
        } catch {
            photoMessage = "Não foi possível analisar a foto. Tente novamente."
        }
    }

    var foods: [FoodItem] { data.foods + data.cachedProducts + catalog }
    var goal: NutritionGoal? { data.profile.map(NutritionEngine.goal) }

    @discardableResult
    func update(_ transform: (inout AppData) -> Void) -> Bool {
        guard let store else { return false }
        var candidate = data
        transform(&candidate)
        do {
            try store.save(candidate)
            data = candidate
            refreshWidgets()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func save(_ meal: Meal) -> Bool { update { $0.meals.upserting(meal) } }

    private func refreshWidgets() {
        #if KALIA_WIDGETS
        let now = Date.now
        if let goal, !data.settings.locked {
            let total = data.total(on: now)
            let logged = Set(data.meals.compactMap(\.planID))
            let next = data.plan.filter { $0.date >= now && !logged.contains($0.id) }.min { $0.date < $1.date }
            WidgetSnapshot.save(WidgetSnapshot(date: now, remaining: goal.target.kcal - total.kcal, goal: goal.target.kcal,
                                               protein: total.protein, carbs: total.carbs, fat: total.fat,
                                               next: next?.recipe.name, nextDate: next?.date))
        } else { WidgetSnapshot.save(nil) }
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    @discardableResult
    func save(_ food: FoodItem) -> Bool {
        update {
            if food.source == .openFoodFacts {
                $0.cachedProducts.upserting(food)
            } else if food.source == .manual {
                $0.foods.upserting(food)
            }
        }
    }

    func restore(_ bytes: Data) {
        do {
            let restored = try LocalStore.decode(bytes)
            update { current in
                let keepLock = current.settings.locked
                current = restored
                current.settings.locked = keepLock
            }
        } catch { errorMessage = error.localizedDescription }
    }
}

extension Array where Element: Identifiable {
    mutating func upserting(_ item: Element) {
        if let index = firstIndex(where: { $0.id == item.id }) { self[index] = item }
        else { append(item) }
    }
}
