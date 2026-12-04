import SwiftUI
import UIKit

struct FoodBrowser: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var referencePhoto: Data? = nil
    let choose: (MealEntry) -> Void
    @State private var search = ""
    @State private var route: FoodRoute?
    @State private var barcode = ""
    @State private var error: String?
    @State private var loading = false
    @State private var draft: FoodItem?

    private enum FoodRoute: String, Identifiable {
        case barcode, label, food
        var id: Self { self }
    }

    var body: some View {
        List {
            if let referencePhoto, let image = UIImage(data: referencePhoto) {
                Section("Foto de referência") {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180)
                        .accessibilityLabel("Foto da refeição para consulta")
                }
            }
            Section {
                Button { barcode = ""; route = .barcode } label: { Label("Código de barras", systemImage: "barcode.viewfinder") }
                Button { barcode = ""; route = .label } label: { Label("Ler rótulo", systemImage: "text.viewfinder") }
                Button { start(FoodItem(name: search, nutrients: Nutrients())) } label: { Label("Cadastrar alimento", systemImage: "plus.circle") }
            }
            Section("Catálogo offline") {
                ForEach(FoodCatalog.search(search, in: model.foods)) { food in
                    Button { start(food) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(food.name).foregroundStyle(.primary)
                            if let brand = food.brand, !brand.isEmpty { Text(brand).font(.caption).foregroundStyle(.secondary) }
                            Text("\(food.nutrients.kcal.display) kcal / 100 \(food.basis.rawValue) · \(food.attribution)")
                                .font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 3)
                    }
                }
            }
        }
        .navigationTitle("Adicionar alimento")
        .searchable(text: $search, prompt: "Arroz, feijão, código de barras…")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        .sheet(item: $route, onDismiss: openPendingFood) { active in
            NavigationStack {
                switch active {
                case .barcode: barcodeScreen
                case .label:
                    LabelReview(completion: { draft = $0; pendingEditor = true }, barcode: Barcode.normalized(barcode))
                case .food:
                    if let draft {
                        FoodEntryEditor(food: draft, creation: draft.source == .manual && !model.foods.contains { $0.id == draft.id }) { entry in
                            choose(entry)
                            shouldClose = true
                        }
                    }
                }
            }
        }
    }

    private var barcodeScreen: some View {
        BarcodeLookup(code: $barcode, error: $error, loading: $loading, lookup: lookup) {
            draft = FoodItem(name: "", barcode: Barcode.normalized(barcode), nutrients: Nutrients())
            pendingEditor = true
            route = nil
        }
    }

    private func start(_ food: FoodItem) { draft = food; route = .food }

    private func openPendingFood() {
        if shouldClose { dismiss() }
        else if draft != nil && pendingEditor { pendingEditor = false; route = .food }
        else { draft = nil }
    }

    @State private var pendingEditor = false
    @State private var shouldClose = false

    private func lookup() async {
        error = nil
        guard let valid = Barcode.normalized(barcode) else { error = BarcodeError.invalid.localizedDescription; return }
        if let cached = model.foods.first(where: { Barcode.matches(valid, $0.barcode) }) {
            draft = cached
            pendingEditor = true
            route = nil
            return
        }
        guard model.data.settings.onlineBarcode else {
            error = "Código ausente do catálogo local. Ative a consulta ao Open Food Facts em Mais → Privacidade ou cadastre o rótulo."
            return
        }
        loading = true
        defer { loading = false }
        do {
            let food = try await OpenFoodFacts.shared.product(valid)
            guard !Task.isCancelled, route == .barcode else { return }
            draft = food
            pendingEditor = true
            route = nil
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}

private struct BarcodeLookup: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var code: String
    @Binding var error: String?
    @Binding var loading: Bool
    let lookup: () async -> Void
    let manual: () -> Void
    @State private var camera = false
    @State private var request: UUID?

    var body: some View {
        Form {
            Section {
                TextField("EAN ou UPC", text: $code).keyboardType(.numberPad)
                Button { camera = true } label: { Label("Abrir câmera", systemImage: "camera.viewfinder") }
                Button("Buscar produto") { request = UUID() }.disabled(loading)
                if loading { ProgressView("Buscando produto") }
                if let error { Text(error).font(.subheadline) }
            }
            Button("Cadastrar manualmente", action: manual).disabled(loading)
        }
        .navigationTitle("Código de barras")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
        .task(id: request) { if request != nil { await lookup() } }
        .sheet(isPresented: $camera) {
            NavigationStack {
                BarcodeCamera { result in
                    code = result
                    camera = false
                    request = UUID()
                } failure: { message in
                    error = message
                    camera = false
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.lime, lineWidth: 3)
                        .frame(width: 250, height: 116).allowsHitTesting(false).accessibilityHidden(true)
                }
                .navigationTitle("Enquadre o código")
                .toolbar { Button("Fechar") { camera = false } }
            }
        }
    }
}

struct FoodEntryEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let food: FoodItem
    var previous: MealEntry? = nil
    let completion: (MealEntry) -> Void
    @State private var draft: FoodItem
    @State private var editing: Bool
    @State private var amount: String
    @State private var unit: String
    @State private var energy: Double?
    @State private var newUnit = ""
    @State private var unitAmount = ""

    init(food: FoodItem, previous: MealEntry? = nil, creation: Bool = false, completion: @escaping (MealEntry) -> Void) {
        self.food = food
        self.previous = previous
        self.completion = completion
        let isNew = creation || food.name.isEmpty || (food.source == .manual && !food.valid)
        _draft = State(initialValue: food)
        _editing = State(initialValue: isNew)
        _energy = State(initialValue: isNew && food.nutrients.kcal == 0 ? nil : food.nutrients.kcal)
        _amount = State(initialValue: previous.map { String($0.amount) } ?? "100")
        _unit = State(initialValue: previous?.unit ?? food.basis.rawValue)
    }

    var body: some View {
        Form {
            if editing { editingFields }
            else {
                Section {
                    Text(draft.name).font(.headline)
                    if let brand = draft.brand, !brand.isEmpty { Text(brand) }
                    Text("A cada 100 \(draft.basis.rawValue)").font(.caption)
                    NutritionLine(total: draft.nutrients)
                    Text(draft.attribution).font(.caption).foregroundStyle(.secondary)
                    if let updated = draft.updated { Text("Dados de \(updated)").font(.caption) }
                    if (draft.source == .openFoodFacts || draft.originalSource == .openFoodFacts),
                       let url = URL(string: "https://world.openfoodfacts.org/") {
                        Link("Consultar fonte Open Food Facts", destination: url)
                    }
                    Button("Corrigir informações") { editing = true }
                }
                nutrientDetails
            }
            Section("Quantidade consumida") {
                DecimalField(title: "Quantidade", text: $amount)
                Picker("Medida", selection: $unit) {
                    ForEach(draft.units, id: \.self) { Text($0).tag($0) }
                }
                if let amount = amount.decimalNumber, let base = draft.baseAmount(amount, unit: unit) {
                    NutritionLine(total: draft.nutrients.scaled(base / 100))
                }
            }
            Button(previous == nil ? "Adicionar ao registro" : "Salvar alteração") { finish() }.buttonStyle(KalAction())
        }
        .navigationTitle("Porção e nutrientes")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        .onChange(of: energy) { if let value = $0 { draft.nutrients.kcal = value } }
        .onChange(of: draft.basis) { _ in draft.portions = []; unit = draft.basis.rawValue }
    }

    private var editingFields: some View {
        Group {
            Section("Dados do alimento") {
                TextField("Nome", text: $draft.name)
                TextField("Marca", text: Binding(get: { draft.brand ?? "" }, set: { draft.brand = $0 }))
                TextField("Categoria", text: $draft.category)
                Picker("Base", selection: $draft.basis) { ForEach(FoodBasis.allCases) { Text("100 \($0.rawValue)").tag($0) } }
                OptionalNumberField(title: "Energia (kcal)", value: $energy)
                OptionalNumberField(title: "Proteínas (g)", value: $draft.nutrients.protein)
                OptionalNumberField(title: "Carboidratos (g)", value: $draft.nutrients.carbs)
                OptionalNumberField(title: "Gorduras (g)", value: $draft.nutrients.fat)
                OptionalNumberField(title: "Fibras (g)", value: $draft.nutrients.fiber)
                OptionalNumberField(title: "Açúcares (g)", value: $draft.nutrients.sugars)
                OptionalNumberField(title: "Gorduras saturadas (g)", value: $draft.nutrients.saturatedFat)
                OptionalNumberField(title: "Sódio (mg)", value: $draft.nutrients.sodium)
            }
            Section("Medidas deste alimento") {
                ForEach(draft.portions) { portion in
                    LabeledContent(portion.name, value: "\(portion.amount.display) \(draft.basis.rawValue)")
                }.onDelete { offsets in
                    draft.portions.remove(atOffsets: offsets)
                    if !draft.units.contains(unit) { unit = draft.basis.rawValue }
                }
                TextField("Medida (colher, xícara, fatia…)", text: $newUnit)
                DecimalField(title: "Equivale a \(draft.basis.rawValue)", text: $unitAmount)
                Button("Adicionar medida") {
                    let name = newUnit.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty, !draft.units.contains(name),
                          let size = unitAmount.decimalNumber, (0.01...10_000).contains(size) else {
                        model.errorMessage = "Informe uma medida única e sua equivalência para este alimento."
                        return
                    }
                    draft.portions.append(FoodPortion(name: name, amount: size))
                    newUnit = ""
                    unitAmount = ""
                }
            }
        }
    }

    private var nutrientDetails: some View {
        Section("Outros nutrientes por 100 \(draft.basis.rawValue)") {
            LabeledContent("Fibras", value: detail(draft.nutrients.fiber, "g"))
            LabeledContent("Açúcares", value: detail(draft.nutrients.sugars, "g"))
            LabeledContent("Gorduras saturadas", value: detail(draft.nutrients.saturatedFat, "g"))
            LabeledContent("Sódio", value: detail(draft.nutrients.sodium, "mg"))
            if let values = draft.micronutrients {
                ForEach(values.keys.sorted().filter { $0 != "Sódio (mg)" }, id: \.self) { key in
                    LabeledContent(key, value: values[key]?.display ?? "Indisponível")
                }
            }
        }
    }

    private func detail(_ value: Double?, _ unit: String) -> String {
        value.map { "\($0.display) \(unit)" } ?? "Indisponível"
    }

    private func finish() {
        var item = draft
        if editing {
            guard let energy else { model.errorMessage = "Informe o valor energético por 100 \(draft.basis.rawValue)."; return }
            item.nutrients.kcal = energy
            item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if item.source != .manual {
                item.id = UUID().uuidString
                item.originalSource = item.source
                item.source = .manual
            }
            item.updated = Date.now.ISO8601Format()
        }
        guard item.valid, let quantity = amount.decimalNumber,
              var entry = MealEntry(food: item, amount: quantity, unit: unit) else {
            model.errorMessage = "Confira o nome, o valor nutricional e a quantidade."
            return
        }
        if let previous { entry.id = previous.id }
        if item.source != .taco, !model.save(item) { return }
        completion(entry)
        dismiss()
    }
}
