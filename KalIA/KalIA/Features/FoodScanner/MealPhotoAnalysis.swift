import SwiftUI
import Vision

enum MealPhotoAnalysis {
    // Editable reference portions. A single photograph provides no physical scale.
    struct Reference {
        let words: Set<String>
        let code: Int
        let grams: Double
        init(_ words: [String], _ code: Int, _ grams: Double) {
            self.words = Set(words)
            self.code = code
            self.grams = grams
        }
    }

    static let references = [
        Reference(["rice", "white rice", "cooked rice"], 3, 130),
        Reference(["beans", "bean", "pinto bean", "pinto beans"], 561, 100),
        Reference(["chicken", "grilled chicken", "chicken breast", "roast chicken"], 410, 120),
        Reference(["steak", "beef", "beefsteak"], 346, 120),
        Reference(["salmon"], 317, 120),
        Reference(["egg", "eggs", "boiled egg", "hard boiled egg"], 488, 50),
        Reference(["bread", "bread roll", "baguette"], 53, 50),
        Reference(["french fries", "fries", "french fry"], 93, 85),
        Reference(["potato", "potatoes"], 91, 110),
        Reference(["tomato", "tomatoes"], 157, 70),
        Reference(["broccoli"], 100, 75),
        Reference(["carrot", "carrots"], 109, 60),
        Reference(["lettuce"], 78, 35),
        Reference(["cucumber"], 142, 60),
        Reference(["banana"], 182, 90),
        Reference(["apple"], 222, 130),
        Reference(["orange"], 214, 130),
        Reference(["strawberry", "strawberries"], 239, 80),
        Reference(["watermelon"], 235, 150),
        Reference(["yogurt", "yoghurt"], 448, 170)
    ]

    static func analyze(_ photo: Data, foods: [FoodItem]) async throws -> [MealEntry] {
        let job = Task.detached(priority: .userInitiated) { () throws -> [MealEntry] in
            let handler = VNImageRequestHandler(data: photo)
            var best: [Int: Float] = [:]
            var regionsWithFood: [Int: Int] = [:]
            let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
            let regions = [whole] + [0.0, 0.45].flatMap { x in
                [0.0, 0.45].map { y in CGRect(x: x, y: y, width: 0.55, height: 0.55) }
            }
            for region in regions {
                try Task.checkCancellation()
                let request = VNClassifyImageRequest()
                request.regionOfInterest = region
                #if targetEnvironment(simulator)
                request.usesCPUOnly = true
                #endif
                try handler.perform([request])
                let observations = request.results ?? []
                var recognizedHere: Set<Int> = []
                for result in observations where result.confidence >= 0.35 {
                    let label = result.identifier.lowercased().replacingOccurrences(of: "_", with: " ")
                    guard let ref = references.first(where: { $0.words.contains(label) }) else { continue }
                    best[ref.code] = max(best[ref.code] ?? 0, result.confidence)
                    recognizedHere.insert(ref.code)
                }
                if region != whole {
                    for code in recognizedHere { regionsWithFood[code, default: 0] += 1 }
                }
            }
            return references.filter { best[$0.code] != nil }.sorted { best[$0.code]! > best[$1.code]! }.compactMap { ref in
                guard let food = foods.first(where: { $0.id == "taco-\(ref.code)" }) else { return nil }
                return MealEntry(food: food, amount: portion(reference: ref.grams, regions: regionsWithFood[ref.code] ?? 0), unit: "g")
            }
        }
        return try await withTaskCancellationHandler(operation: { try await job.value }, onCancel: { job.cancel() })
    }

    static func portion(reference: Double, regions: Int) -> Double {
        // Coarse visual extent relative to the frame, not a measurement of volume.
        let scales = [1.0, 0.75, 1.0, 1.25, 1.5]
        return max(5, (reference * scales[min(4, max(0, regions))] / 5).rounded() * 5)
    }
}

struct PhotoEstimateView: View {
    let photo: Data
    let foods: [FoodItem]
    let apply: ([MealEntry]) -> Void
    @State private var entries: [MealEntry] = []
    @State private var message = ""
    @State private var loading = false
    @State private var added = false

    var body: some View {
        Group {
            if loading { ProgressView("Analisando a refeição…") }
            if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
            if !entries.isEmpty {
                let total = entries.reduce(Nutrients.zero) { $0 + $1.total }
                Text("Estimativa da foto").font(.headline)
                NutritionLine(total: total)
                ForEach(entries) { entry in
                    VStack(alignment: .leading) {
                        LabeledContent(entry.food.name, value: "\(entry.amount.display) g")
                        NutritionLine(total: entry.total)
                    }
                }
                Text("As porções são aproximadas pela presença do alimento nas regiões da foto. O enquadramento altera a estimativa. Confira gramas, preparo e óleo antes de salvar.").font(.footnote)
                Button(added ? "Estimativa adicionada" : "Adicionar estimativa ao diário") {
                    apply(entries)
                    added = true
                }.disabled(added)
            }
        }
        .task(id: photo) {
            added = false
            loading = true
            entries = []
            message = ""
            do {
                let result = try await MealPhotoAnalysis.analyze(photo, foods: foods)
                try Task.checkCancellation()
                entries = result
                if result.isEmpty { message = "Nenhum alimento reconhecido com segurança. Tente outra foto ou adicione os alimentos pela busca." }
            } catch {
                guard !Task.isCancelled else { return }
                message = "Falha na leitura da foto. Tente outra imagem ou use a busca."
            }
            loading = false
        }
    }
}
