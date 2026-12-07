import CoreML
import SwiftUI
import Vision

enum MealPhotoAnalysis {
    // Detector class -> representative TACO food and editable reference serving (g).
    static let references: [Int: (code: Int, grams: Double)] = [
        3: (93, 85), 18: (561, 100), 24: (488, 50), 25: (222, 130),
        28: (163, 75), 29: (182, 90), 30: (239, 80), 34: (231, 100),
        40: (164, 100), 41: (256, 80), 42: (207, 75), 43: (236, 150),
        44: (214, 130), 45: (235, 150), 46: (346, 120), 48: (410, 120),
        56: (284, 90), 58: (53, 50), 59: (45, 70), 66: (3, 130),
        69: (95, 80), 70: (91, 110), 71: (82, 5), 72: (118, 75),
        73: (157, 70), 80: (78, 35), 82: (142, 60), 84: (109, 60),
        87: (100, 75), 91: (149, 60), 93: (107, 40)
    ]

    private static let detector = Result<VNCoreMLModel, Error> {
        guard let url = Bundle.main.url(forResource: "IngredientDetector", withExtension: "mlmodelc")
        else { throw StoreError.missingDatabase }
        let config = MLModelConfiguration()
        #if targetEnvironment(simulator)
        config.computeUnits = .cpuOnly
        #else
        config.computeUnits = .all
        #endif
        return try VNCoreMLModel(for: MLModel(contentsOf: url, configuration: config))
    }
    static func analyze(_ photo: Data, foods: [FoodItem]) async throws -> [MealEntry] {
        let job = Task.detached(priority: .userInitiated) { () throws -> [MealEntry] in
            let model = try detector.get()
            let request = VNCoreMLRequest(model: model)
            request.imageCropAndScaleOption = .scaleFill
            try VNImageRequestHandler(data: photo).perform([request])
            try Task.checkCancellation()
            let outputs = (request.results as? [VNCoreMLFeatureValueObservation]) ?? []
            var hits: [Int: (score: Double, fraction: Double)] = [:]
            for level in 0..<3 {
                guard let scores = outputs.first(where: { $0.featureName == "classes\(level)" })?.featureValue.multiArrayValue,
                      let boxes = outputs.first(where: { $0.featureName == "boxes\(level)" })?.featureValue.multiArrayValue,
                      scores.shape.count >= 3 else { continue }
                let size = scores.shape.last!.intValue
                let strides = scores.strides.suffix(3).map(\.intValue)
                // Core ML model declares FLOAT32 detector output maps.
                guard scores.dataType == .float32 && boxes.dataType == .float32 else { continue }
                let logits = scores.dataPointer.assumingMemoryBound(to: Float.self)
                for label in references.keys {
                    var highest: Float = 0  // sigmoid(0) = 0.5
                    var location = (x: 0, y: 0)
                    for y in 0..<size {
                        let row = label * strides[0] + y * strides[1]
                        for x in 0..<size {
                            let logit = logits[row + x * strides[2]]
                            if logit > highest { highest = logit; location = (x, y) }
                        }
                    }
                    guard highest > 0, Double(highest) > (hits[label]?.score ?? 0) else { continue }
                    let bs = boxes.strides.suffix(3).map(\.intValue)
                    let values = boxes.dataPointer.assumingMemoryBound(to: Float.self)
                    let offset = location.y * bs[1] + location.x * bs[2]
                    let edges = (0..<4).map { side -> Double in
                        let bins = (0..<16).map { Double(values[offset + (side * 16 + $0) * bs[0]]) }
                        let peak = bins.max() ?? 0
                        let weights = bins.map { exp($0 - peak) }
                        return weights.enumerated().reduce(0.0) { $0 + Double($1.offset) * $1.element } / weights.reduce(0, +)
                    }
                    let width = (edges[0] + edges[2]) / Double(size)
                    let height = (edges[1] + edges[3]) / Double(size)
                    hits[label] = (Double(highest), min(1, width * height))
                }
            }
            return hits.sorted { $0.value.score > $1.value.score }.compactMap { label, hit in
                guard let ref = references[label], let food = foods.first(where: { $0.id == "taco-\(ref.code)" }) else { return nil }
                let bucket = max(1, min(4, Int(ceil(hit.fraction * 8))))
                return MealEntry(food: food, amount: portion(reference: ref.grams, regions: bucket), unit: "g")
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
