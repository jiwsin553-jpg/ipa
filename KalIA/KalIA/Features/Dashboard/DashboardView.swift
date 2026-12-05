import SwiftUI
import UIKit

struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let profile: UserProfile
    @Binding var tab: AppTab
    @State private var adding = false
    @State private var quickMeal: Meal?
    @State private var calendarOpen = false

    var body: some View {
        let goal = NutritionEngine.goal(for: profile)
        let total = model.data.total(on: model.day)
        let meals = model.data.meals(on: model.day)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                dateStrip
                if !model.data.favorites.isEmpty || !model.data.meals.isEmpty {
                    Menu {
                        ForEach(model.data.favorites.prefix(8)) { meal in
                            Button("Favorita · \(meal.name)") { quickMeal = meal.copied(to: model.day) }
                        }
                        ForEach(model.data.meals.sorted { $0.date > $1.date }.prefix(6)) { meal in
                            Button("\(meal.name) · \(meal.total.kcal.display) kcal") { quickMeal = meal.copied(to: model.day) }
                        }
                    } label: { Label("Repetir refeição", systemImage: "arrow.counterclockwise") }
                }
                calories(total: total, goal: goal)
                macroCard(total: total, target: goal.target)
                Label(suggestion(total: total, target: goal.target), systemImage: "sparkle")
                    .font(.subheadline).foregroundStyle(.secondary)
                sectionTitle("Refeições", action: "Abrir diário") { tab = .diary }
                KalCard {
                    if meals.isEmpty {
                        EmptyPanel(title: "Seu diário está aberto", detail: "Adicione sua primeira refeição do dia.", symbol: "fork.knife")
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(meals) { meal in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(meal.name).font(.headline)
                                    NutritionLine(total: meal.total)
                                }
                            }
                        }
                    }
                }
                if let next = model.data.plan.filter({ $0.date >= .now && !loggedPlanIDs.contains($0.id) })
                    .sorted(by: { $0.date < $1.date }).first {
                    sectionTitle("Próxima refeição", action: "Ver plano") { tab = .planner }
                    KalCard {
                        Label("\(next.date.formatted(date: .abbreviated, time: .shortened)) · \(next.recipe.name)", systemImage: "clock")
                            .font(.headline)
                    }
                }
                sectionTitle("Peso", action: "Ver evolução") { tab = .progress }
                KalCard {
                    VStack(alignment: .leading, spacing: 6) {
                        let weight = model.data.progress.sorted { $0.date > $1.date }.compactMap(\.weight).first ?? profile.weight
                        Text("\(weight.display) kg").font(.title2.bold()).monospacedDigit()
                        Text(weightTrend).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }.padding(18)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Kal IA")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { calendarOpen = true } label: { Label("Escolher data", systemImage: "calendar") }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button { adding = true } label: { Label("Registrar refeição", systemImage: "plus") }
                .buttonStyle(KalAction()).padding(.horizontal, 18).padding(.vertical, 8)
                .background(.regularMaterial)
        }
        .sheet(isPresented: $adding) {
            NavigationStack { MealEditor(meal: Meal(name: "Almoço", date: mealDate(model.day))) }
        }
        .sheet(item: $quickMeal) { meal in NavigationStack { MealEditor(meal: meal) } }
        .sheet(isPresented: $calendarOpen) {
            NavigationStack {
                DatePicker("Data do diário", selection: $model.day, displayedComponents: .date)
                    .datePickerStyle(.graphical).padding().navigationTitle("Escolher data")
                    .toolbar { Button("OK") { calendarOpen = false } }
            }.presentationDetents([.medium, .large])
        }
    }

    private var loggedPlanIDs: Set<UUID> { Set(model.data.meals.compactMap(\.planID)) }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Olá, \(profile.name)").font(.largeTitle.bold())
                Text(profile.objective.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.interactive)
            }
            Spacer()
            Image("Mark").resizable().scaledToFit().frame(width: 50).accessibilityHidden(true)
        }
    }

    private var dateStrip: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let anchor = calendar.isDate(today, inSameDayAs: model.day) ? today : model.day
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(-5...1, id: \.self) { offset in
                    if let date = calendar.date(byAdding: .day, value: offset, to: anchor) {
                        let selected = calendar.isDate(date, inSameDayAs: model.day)
                        Button {
                            model.day = date
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            VStack(spacing: 6) {
                                Text(date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "pt_BR"))))
                                    .font(.caption)
                                Text(date.formatted(.dateTime.day())).font(.body.bold()).monospacedDigit()
                            }.frame(minWidth: 42).padding(.vertical, 10)
                                .foregroundStyle(selected ? Palette.ink : .primary)
                                .background(selected ? Palette.lime : Palette.card, in: RoundedRectangle(cornerRadius: 13))
                        }.buttonStyle(.plain)
                            .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month().locale(Locale(identifier: "pt_BR"))))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func calories(total: Nutrients, goal: NutritionGoal) -> some View {
        KalCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Energia").font(.headline)
                let fraction = min(1, total.kcal / max(1, goal.target.kcal))
                let remaining = goal.target.kcal - total.kcal
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 22) { ring(fraction, remaining: remaining); calorieStats(total, goal) }
                    VStack(alignment: .leading, spacing: 16) { ring(fraction, remaining: remaining); calorieStats(total, goal) }
                }
            }
        }
    }

    private func calorieStats(_ total: Nutrients, _ goal: NutritionGoal) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            stat("Consumidas", value: "\(total.kcal.display) kcal")
            stat("Meta diária", value: "\(goal.target.kcal.display) kcal")
            stat(goal.difference < 0 ? "Déficit planejado" : "Ajuste planejado", value: "\(abs(goal.difference).display) kcal")
        }.fixedSize(horizontal: true, vertical: false)
    }

    private func ring(_ fraction: Double, remaining: Double) -> some View {
        ZStack {
            Circle().stroke(.secondary.opacity(0.20), lineWidth: 9)
            Circle().trim(from: 0, to: fraction)
                .stroke(remaining < 0 ? Palette.alert : Palette.interactive, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: fraction)
            VStack(spacing: 3) {
                Text(abs(remaining).display).font(.system(.title, design: .rounded).bold()).monospacedDigit()
                    .minimumScaleFactor(0.55).lineLimit(1)
                Text(remaining < 0 ? "kcal acima" : "kcal restantes").font(.caption).foregroundStyle(.secondary)
            }.padding(9)
        }.frame(width: 142, height: 142)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(abs(remaining).display) quilocalorias \(remaining < 0 ? "acima da meta" : "restantes")")
    }

    private func macroCard(total: Nutrients, target: Nutrients) -> some View {
        KalCard {
            VStack(alignment: .leading, spacing: 13) {
                Text("Macronutrientes e fibras").font(.headline)
                macro("Proteínas", total.protein, target.protein, Palette.interactive)
                macro("Carboidratos", total.carbs, target.carbs, Palette.carbs)
                macro("Gorduras", total.fat, target.fat, Palette.fat)
                macro("Fibras", total.fiber, target.fiber, Palette.fiber)
            }
        }
    }

    private func macro(_ title: String, _ value: Double?, _ target: Double?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            stat(title, value: "\(value?.display ?? "—") / \(target?.display ?? "—") g")
            if let value, let target, target > 0 {
                let ratio = min(value / target, 1)
                ProgressView(value: ratio).tint(color)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: ratio)
                    .accessibilityHidden(true)
            }
        }.accessibilityElement(children: .combine)
    }

    private func stat(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).bold().monospacedDigit()
        }.font(.subheadline)
    }

    private func sectionTitle(_ title: String, action: String, open: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action, action: open).font(.subheadline.weight(.semibold))
        }
    }

    private func suggestion(total: Nutrients, target: Nutrients) -> String {
        guard let protein = total.protein, let target = target.protein else {
            return "Confira o plano para escolher a próxima refeição."
        }
        let gap = target - protein
        return gap > 0 ? "Faltam \(gap.display) g para sua meta de proteínas." : "Você atingiu sua meta de proteínas."
    }

    private var weightTrend: String {
        guard let delta = ProgressMetrics.weightChange(model.data.progress, ending: .now) else {
            return "Adicione pesagens ao longo de 14 dias para consultar a tendência."
        }
        return "Variação entre médias semanais: \(delta > 0 ? "+" : "")\(delta.display) kg."
    }
}

func mealDate(_ day: Date, now: Date = .now) -> Date {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
    return Calendar.current.date(bySettingHour: parts.hour ?? 12, minute: parts.minute ?? 0, second: 0, of: day) ?? day
}
