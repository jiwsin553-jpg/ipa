import SwiftUI

struct ShoppingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var edited: ShoppingItem?
    @State private var amount = ""

    var body: some View {
        List {
            if model.data.shopping.isEmpty {
                EmptyPanel(title: "Lista vazia", detail: "Salve um planejamento para reunir os ingredientes.", symbol: "cart")
            }
            ForEach(model.data.shopping) { item in
                HStack(spacing: 12) {
                    Button {
                        var changed = item
                        changed.checked.toggle()
                        model.update { $0.shopping.upserting(changed) }
                    } label: {
                        Image(systemName: item.checked ? "checkmark.circle.fill" : "circle")
                            .font(.title2).frame(minWidth: 44, minHeight: 44)
                    }.buttonStyle(.borderless).accessibilityLabel(item.checked ? "Desmarcar \(item.name)" : "Marcar \(item.name) como comprado")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).strikethrough(item.checked)
                        if item.basis == .grams && item.name.searchKey.contains("cozid") {
                            let ratio = model.data.settings.cookingYields?[item.id] ?? 1
                            Stepper("Rendimento cozido/cru: \(ratio.display)×", value: Binding(get: { ratio }, set: { value in
                                model.update { data in
                                    var yields = data.settings.cookingYields ?? [:]
                                    yields[item.id] = value
                                    data.settings.cookingYields = yields
                                }
                            }), in: 0.2...5, step: 0.1).font(.caption)
                            if model.data.settings.cookingYields?[item.id] != nil, ratio > 0 {
                                Text("Comprar \((item.amount / ratio).display) g crus").font(.footnote.bold())
                            }
                        }
                        Text("\(item.amount.display) \(item.basis.rawValue)").font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        amount = String(item.amount)
                        edited = item
                    } label: { Image(systemName: "pencil").frame(minWidth: 44, minHeight: 44) }
                        .buttonStyle(.borderless).accessibilityLabel("Editar quantidade de \(item.name)")
                }
            }
        }
        .navigationTitle("Lista de compras")
        .alert("Ajustar quantidade", isPresented: Binding(get: { edited != nil }, set: { if !$0 { edited = nil } }), presenting: edited) { item in
            TextField(item.basis.rawValue, text: $amount).keyboardType(.decimalPad)
            Button("Salvar") {
                guard let quantity = amount.decimalNumber, (0...100_000).contains(quantity) else {
                    model.errorMessage = "Informe uma quantidade válida."
                    return
                }
                var changed = item
                changed.amount = quantity
                model.update { $0.shopping.upserting(changed) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { Text($0.name) }
    }
}

struct IngredientPricesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var search = ""
    @State private var selected: FoodItem?
    @State private var price = ""

    var body: some View {
        List {
            Section {
                Text("Informe o preço dos ingredientes por quilo ou litro. O plano estima o custo das quantidades efetivamente usadas.")
                    .font(.footnote)
            }
            Section("Ingredientes") {
                let catalog = MealPlanner.library(model.catalog) + model.data.recipes
                let raw = catalog.flatMap(\.ingredients).map(\.food) + model.data.foods
                let unique = Dictionary(raw.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                let foods = unique.values.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
                ForEach(FoodCatalog.search(search, in: foods)) { food in
                    Button {
                        if let current = model.data.settings.foodPrices?[food.id] { price = String(current) }
                        else { price = "" }
                        selected = food
                    } label: {
                        LabeledContent(food.name, value: priceLabel(food)).foregroundStyle(.primary)
                    }
                }
            }
        }
        .navigationTitle("Preços locais")
        .searchable(text: $search, prompt: "Buscar ingrediente")
        .alert("Preço do ingrediente", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }), presenting: selected) { food in
            TextField(food.basis == .grams ? "R$/kg" : "R$/L", text: $price).keyboardType(.decimalPad)
            Button("Salvar") {
                guard let value = price.decimalNumber, (0...100_000).contains(value) else {
                    model.errorMessage = "Informe um preço válido."
                    return
                }
                model.update { data in
                    var prices = data.settings.foodPrices ?? [:]
                    prices[food.id] = value
                    data.settings.foodPrices = prices
                }
            }
            Button("Remover preço", role: .destructive) {
                model.update { $0.settings.foodPrices?.removeValue(forKey: food.id) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { Text($0.name) }
    }

    private func priceLabel(_ food: FoodItem) -> String {
        guard let cost = model.data.settings.foodPrices?[food.id] else { return "Sem preço" }
        return "R$ \(cost.display)/\(food.basis == .grams ? "kg" : "L")"
    }
}
