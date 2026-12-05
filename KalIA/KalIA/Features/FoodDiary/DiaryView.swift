import SwiftUI
import UIKit

struct DiaryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var editing: Meal?
    @State private var copying = false
    @State private var deleting: Meal?

    var body: some View {
        List {
            Section {
                DatePicker("Data", selection: $model.day, displayedComponents: .date)
                NutritionLine(total: model.data.total(on: model.day))
                Button { editing = Meal(name: model.data.settings.mealNames.first ?? "Refeição", date: mealDate(model.day)) } label: {
                    Label("Nova refeição", systemImage: "plus.circle")
                }
                Button { copying = true } label: { Label("Copiar refeição", systemImage: "doc.on.doc") }
            }
            let meals = model.data.meals(on: model.day)
            if meals.isEmpty {
                EmptyPanel(title: "Nenhuma refeição", detail: "Registre os alimentos deste dia ou copie uma refeição anterior.", symbol: "book.closed")
            }
            ForEach(meals) { meal in
                Section {
                    Button { editing = meal } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            LabeledContent(meal.name, value: meal.date.formatted(date: .omitted, time: .shortened)).font(.headline)
                            NutritionLine(total: meal.total)
                        }.foregroundStyle(.primary)
                    }
                    .swipeActions {
                        Button("Excluir", role: .destructive) { deleting = meal }
                        Button("Duplicar") { editing = meal.copied(to: model.day) }.tint(Palette.interactive)
                    }
                    ForEach(meal.entries) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            LabeledContent(entry.food.name, value: "\(entry.amount.display) \(entry.unit)")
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
        .navigationTitle("Diário alimentar")
        .sheet(item: $editing) { meal in NavigationStack { MealEditor(meal: meal) } }
        .sheet(isPresented: $copying, onDismiss: openCopiedMeal) {
            NavigationStack {
                List {
                    Section("Favoritas") {
                        if model.data.favorites.isEmpty { Text("Nenhuma refeição favorita.").foregroundStyle(.secondary) }
                        ForEach(model.data.favorites) { meal in
                            Button(meal.name) { queueCopy(meal) }
                                .swipeActions {
                                    Button("Remover", role: .destructive) { model.update { $0.favorites.removeAll { $0.id == meal.id } } }
                                }
                        }
                    }
                    Section("Dias anteriores") {
                        let history = model.data.meals.filter { $0.date < Calendar.current.startOfDay(for: model.day) }
                            .sorted { $0.date > $1.date }
                        if history.isEmpty { Text("Nenhum registro anterior.").foregroundStyle(.secondary) }
                        ForEach(history) { meal in
                            Button {
                                queueCopy(meal)
                            } label: {
                                LabeledContent(meal.name, value: meal.date.formatted(date: .abbreviated, time: .omitted))
                            }
                        }
                    }
                }
                .navigationTitle("Copiar refeição")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { copying = false } } }
            }
        }
        .confirmationDialog("Excluir refeição?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { meal in
            Button("Excluir", role: .destructive) { model.update { $0.meals.removeAll { $0.id == meal.id } } }
        }
    }

    @State private var copied: Meal?
    private func queueCopy(_ meal: Meal) { copied = meal.copied(to: model.day); copying = false }
    private func openCopiedMeal() { editing = copied; copied = nil }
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
                            LabeledContent(entry.food.name, value: "\(entry.amount.display) \(entry.unit)").foregroundStyle(.primary)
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
