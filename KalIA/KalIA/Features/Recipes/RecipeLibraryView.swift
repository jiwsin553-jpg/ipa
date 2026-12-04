import SwiftUI

struct RecipeLibraryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var filter = ""
    @State private var category = "Todas"
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var minutes: Double?
    @State private var editing: Recipe?
    @State private var registering: Meal?

    var body: some View {
        List {
            Section("Filtros") {
                Picker("Categoria", selection: $category) {
                    ForEach(["Todas"] + Recipe.categories, id: \.self) { Text($0).tag($0) }
                }
                OptionalNumberField(title: "Até kcal", value: $kcal)
                OptionalNumberField(title: "Pelo menos proteína (g)", value: $protein)
                OptionalNumberField(title: "Até minutos de preparo", value: $minutes)
            }
            Section("Receitas") {
                let recipes = filtered
                if recipes.isEmpty {
                    EmptyPanel(title: "Nenhuma receita encontrada", detail: "Ajuste os filtros ou cadastre sua receita.", symbol: "book")
                }
                ForEach(recipes) { recipe in
                    NavigationLink {
                        RecipeDetail(recipe: recipe) { registering = Meal(name: recipe.name, date: mealDate(model.day), entries: recipe.ingredients) }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(recipe.name).font(.headline)
                            Text("\(recipe.category) · \(recipe.minutes) min").font(.caption).foregroundStyle(.secondary)
                            NutritionLine(total: recipe.total)
                        }
                    }.swipeActions {
                        if model.data.recipes.contains(where: { $0.id == recipe.id }) {
                            Button("Editar") { editing = recipe }.tint(Palette.interactive)
                            Button("Excluir", role: .destructive) { model.update { $0.recipes.removeAll { $0.id == recipe.id } } }
                        }
                    }
                }
            }
        }
        .navigationTitle("Receitas")
        .searchable(text: $filter, prompt: "Receita ou ingrediente")
        .toolbar {
            Button { editing = Recipe(name: "") } label: { Label("Criar receita", systemImage: "plus") }
        }
        .sheet(item: $editing) { recipe in NavigationStack { RecipeEditor(recipe: recipe) } }
        .sheet(item: $registering) { meal in NavigationStack { MealEditor(meal: meal) } }
    }

    private var filtered: [Recipe] {
        (model.data.recipes + MealPlanner.library(model.catalog)).filter { recipe in
            (category == "Todas" || category == recipe.category) &&
            (kcal.map { recipe.total.kcal <= $0 } ?? true) &&
            (protein.map { target in recipe.total.protein.map { $0 >= target } ?? false } ?? true) &&
            (minutes.map { Double(recipe.minutes) <= $0 } ?? true) &&
            (filter.isEmpty || recipe.name.searchKey.contains(filter.searchKey) ||
             recipe.ingredients.contains { $0.food.name.searchKey.contains(filter.searchKey) })
        }
    }
}

private struct RecipeDetail: View {
    let recipe: Recipe
    let register: () -> Void

    var body: some View {
        List {
            if recipe.name == "Frango com arroz e feijão" {
                Image("BrazilianMeal").resizable().scaledToFill().frame(height: 160).clipped().accessibilityHidden(true)
            }
            Section {
                NutritionLine(total: recipe.total)
                Button("Registrar no diário", action: register).buttonStyle(KalAction())
            }
            Section("Ingredientes") {
                ForEach(recipe.ingredients) { entry in
                    LabeledContent(entry.food.name, value: "\(entry.amount.display) \(entry.unit)")
                }
            }
            Section("Preparo · \(recipe.minutes) min") {
                Text(recipe.instructions.isEmpty ? "Preparo não informado." : recipe.instructions)
            }
        }.navigationTitle(recipe.name).navigationBarTitleDisplayMode(.inline)
    }
}

private struct RecipeEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var recipe: Recipe
    @State private var adding = false

    var body: some View {
        Form {
            TextField("Nome", text: $recipe.name)
            Picker("Categoria", selection: $recipe.category) {
                ForEach(Recipe.categories, id: \.self) { Text($0).tag($0) }
            }
            Stepper("Preparo: \(recipe.minutes) min", value: $recipe.minutes, in: 0...720, step: 5)
            TextField("Modo de preparo", text: $recipe.instructions, axis: .vertical)
            Section("Ingredientes") {
                ForEach(recipe.ingredients) { entry in
                    LabeledContent(entry.food.name, value: "\(entry.amount.display) \(entry.unit)")
                }.onDelete { recipe.ingredients.remove(atOffsets: $0) }
                Button("Adicionar ingrediente") { adding = true }
            }
            NutritionLine(total: recipe.total)
            Button("Salvar receita") {
                if model.update({ $0.recipes.upserting(recipe) }) { dismiss() }
            }.buttonStyle(KalAction())
                .disabled(recipe.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || recipe.ingredients.isEmpty)
        }
        .navigationTitle("Editar receita")
        .toolbar { Button("Cancelar") { dismiss() } }
        .sheet(isPresented: $adding) {
            NavigationStack { FoodBrowser { recipe.ingredients.append($0) } }
        }
    }
}
