import SwiftUI
import UIKit

struct DiaryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var deleting: Meal?

    var body: some View {
        List {
            Section {
                DatePicker("Data", selection: $model.day, displayedComponents: .date)
                NutritionLine(total: model.data.total(on: model.day))
            }
            let meals = model.data.meals(on: model.day)
            if meals.isEmpty {
                EmptyPanel(title: "Nenhuma refeição", detail: "As refeições registradas por foto aparecem aqui.", symbol: "book.closed")
            }
            ForEach(meals) { meal in
                Section {
                    VStack(alignment: .leading, spacing: 5) {
                        LabeledContent(meal.name, value: meal.date.formatted(date: .omitted, time: .shortened)).font(.headline)
                        NutritionLine(total: meal.total)
                    }
                    .swipeActions {
                        Button("Excluir", role: .destructive) { deleting = meal }
                    }
                    ForEach(meal.entries) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            LabeledContent(entry.food.name, value: "\(entry.amount.display) \(entry.unit)")
                            if let names = entry.recognizedFoodNames, !names.isEmpty {
                                Text(names.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                            }
                            NutritionLine(total: entry.total)
                        }
                    }
                    if let photo = meal.photo, let image = UIImage(data: photo) {
                        Image(uiImage: image).resizable().scaledToFill().frame(height: 130).clipped()
                            .accessibilityLabel("Foto de \(meal.name)")
                    }
                }
            }
        }
        .navigationTitle("Histórico")
        .confirmationDialog("Excluir refeição?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { meal in
            Button("Excluir", role: .destructive) { model.update { $0.meals.removeAll { $0.id == meal.id } } }
        }
    }


}

struct MealEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Meal
    @State private var adding = false
    @State private var editing: MealEntry?

    init(meal: Meal) { _draft = State(initialValue: meal) }

    var body: some View {
        Form {
            Section("Refeição") {
                TextField("Nome da refeição", text: $draft.name)
                Menu("Usar uma categoria") {
                    ForEach(model.data.settings.mealNames, id: \.self) { name in
                        Button(name) { draft.name = name }
                    }
                }
                DatePicker("Horário", selection: $draft.date, displayedComponents: .hourAndMinute)
                NutritionLine(total: draft.total)
            }
            Section("Alimentos") {
                ForEach(draft.entries) { entry in
                    Button { editing = entry } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(entry.food.name, value: "\(entry.amount.display) \(entry.unit)")
                            if let names = entry.recognizedFoodNames, !names.isEmpty {
                                Text(names.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                            }
                            NutritionLine(total: entry.total)
                        }
                    }
                }.onDelete { draft.entries.remove(atOffsets: $0) }
                Button { adding = true } label: { Label("Adicionar alimento", systemImage: "plus.circle") }
            }
            Section("Foto e preparo") {
                PhotoInput(photo: $draft.photo)
                if let photo = draft.photo {
                    PhotoEstimateView(photo: photo, foods: model.catalog) { recognized in
                        let existing = Set(draft.entries.map(\.food.id))
                        draft.entries.append(contentsOf: recognized.filter { !existing.contains($0.food.id) })
                    }
                }
                TextField("Ingredientes, óleo e preparo", text: $draft.notes, axis: .vertical)
            }
            Section {
                Button("Salvar refeição") { save() }.buttonStyle(KalAction())
                Button("Salvar como favorita") {
                    var saved = draft
                    saved.id = UUID()
                    saved.planID = nil
                    if model.update({ $0.favorites.append(saved) }) { confirmationFeedback() }
                }.disabled(!ready)
                Button("Salvar como receita") {
                    let recipe = Recipe(name: draft.name, instructions: draft.notes, ingredients: draft.entries)
                    if model.update({ $0.recipes.append(recipe) }) { confirmationFeedback() }
                }.disabled(!ready)
            }
        }
        .navigationTitle("Refeição")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
        .sheet(isPresented: $adding) {
            NavigationStack { FoodBrowser(referencePhoto: draft.photo) { draft.entries.append($0) } }
        }
        .sheet(item: $editing) { entry in
            NavigationStack { FoodEntryEditor(food: entry.food, previous: entry) { draft.entries.upserting($0) } }
        }
    }

    private var ready: Bool { !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !draft.entries.isEmpty }

    private func save() {
        guard ready else { model.errorMessage = "Informe o nome e adicione pelo menos um alimento."; return }
        if model.save(draft) {
            confirmationFeedback()
            dismiss()
        }
    }
}
