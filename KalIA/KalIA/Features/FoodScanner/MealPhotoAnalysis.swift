import CoreML
import SwiftUI
import Vision

enum MealPhotoAnalysis {
    // Detector class -> representative TACO food and editable reference serving (g).
    static let references: [Int: (code: Int, grams: Double)] = [
        4: (495, 25), 5: (8, 30), 6: (61, 25), 17: (587, 25), 19: (588, 25),
        22: (597, 25), 23: (558, 25), 35: (521, 20), 36: (244, 100), 37: (220, 45),
        38: (243, 130), 39: (194, 55), 47: (432, 120), 49: (423, 70),
        53: (287, 75), 54: (301, 120), 68: (584, 90), 76: (108, 5),
        79: (147, 70), 81: (64, 100), 83: (148, 45), 88: (76, 40),
        92: (125, 40), 94: (144, 55), 95: (162, 70), 96: (162, 70),
        3: (93, 85), 18: (573, 100), 24: (488, 50), 25: (222, 130),
        28: (163, 75), 29: (182, 90), 30: (239, 80), 34: (231, 100),
        40: (164, 100), 41: (256, 80), 42: (207, 75), 43: (236, 150),
        44: (214, 130), 45: (235, 150), 46: (346, 120), 48: (410, 120),
        56: (284, 90), 58: (53, 50), 59: (45, 70), 66: (3, 130),
        69: (95, 80), 70: (91, 110), 71: (82, 5), 72: (118, 75),
        73: (157, 70), 80: (78, 35), 82: (142, 60), 84: (109, 60),
        87: (100, 75), 91: (149, 60), 93: (107, 40)
    ]

    private static let detector = loadModel("IngredientDetector")
    private static let regionalClassifier = loadModel("BrazilianRegions")
    private static let plateEstimator = loadModel("PlateEstimator")

    private static func loadModel(_ name: String) -> Result<VNCoreMLModel, Error> {
        Result {
            guard let url = Bundle.main.url(forResource: name, withExtension: "mlmodelc")
            else { throw StoreError.missingDatabase }
            let config = MLModelConfiguration()
            #if targetEnvironment(simulator)
            config.computeUnits = .cpuOnly
            #else
            config.computeUnits = .all
            #endif
            return try VNCoreMLModel(for: MLModel(contentsOf: url, configuration: config))
        }
    }
    static func analyze(_ photo: Data, foods: [FoodItem], useRegionalAnalysis: Bool = true) async throws -> [MealEntry] {
        let job = Task.detached(priority: .userInitiated) { () throws -> [MealEntry] in
            let model = try detector.get()
            let request = VNCoreMLRequest(model: model)
            request.imageCropAndScaleOption = .scaleFit
            try VNImageRequestHandler(data: photo).perform([request])
            try Task.checkCancellation()
            let outputs = (request.results as? [VNCoreMLFeatureValueObservation]) ?? []
            let maps = Dictionary(uniqueKeysWithValues: outputs.compactMap { item -> (String, Map)? in
                guard let values = item.featureValue.multiArrayValue, let map = Map(values) else { return nil }
                return (item.featureName, map)
            })
            guard let prototypes = maps["prototypes"], prototypes.channels == 32 else { throw ScanError.invalidModel }
            var candidates: [Candidate] = []
            var foodEvidence = false
            var otherNames = Set<String>()
            for level in 0..<3 {
                guard let classes = maps["classes\(level)"], let boxes = maps["boxes\(level)"],
                      let coefficients = maps["coefficients\(level)"] else { throw ScanError.invalidModel }
                candidates += detections(classes: classes, boxes: boxes, coefficients: coefficients, foodEvidence: &foodEvidence, otherNames: &otherNames)
            }
            let servings = try portions(candidates: candidates, prototypes: prototypes)
            let entries: [MealEntry] = servings.compactMap { code, grams in
                guard let food = foods.first(where: { $0.id == "taco-\(code)" }) else { return nil }
                return MealEntry(food: food, amount: grams, unit: "g")
            }
            guard foodEvidence else { return [] }
            let regions = useRegionalAnalysis ? try classifyRegions(photo) : []
            let ids = Set(regions)
            let hasRice = ids.contains(1) || entries.contains { $0.food.id == "taco-3" }
            let hasBeans = ids.contains(8) || entries.contains { $0.food.id == "taco-573" }
            let regionalPlate = hasRice && hasBeans
            var names = Set(entries.map(\.food.name)).union(otherNames)
            if regionalPlate {
                for index in ids {
                    let reference = regionalFoods[index]
                    if let code = reference.code, let food = foods.first(where: { $0.id == "taco-\(code)" }) {
                        names.remove(food.name)
                    }
                    names.insert(reference.name)
                }
            }
            if var plate = try? wholePlate(photo, names: names.sorted()) {
                if regionalPlate {
                    // Each distinct food contributes a reference serving once, even across adjacent crops.
                    var anchor = ids.reduce(0.0) { $0 + regionalFoods[$1].grams }
                    if !ids.contains(1) { anchor += regionalFoods[1].grams }
                    if !ids.contains(8) { anchor += regionalFoods[8].grams }
                    let grams = min(plate.amount, sqrt(anchor * plate.amount).rounded())
                    if let adjusted = MealEntry(food: plate.food, amount: grams, unit: "g") {
                        let identified = plate.recognizedFoodNames
                        plate = adjusted
                        plate.recognizedFoodNames = identified
                    }
                }
                return [plate]
            }
            return entries
        }
        return try await withTaskCancellationHandler(operation: { try await job.value }, onCancel: { job.cancel() })
    }

    // In classifier output order. These are serving priors, not measured component weights.
    private static let regionalFoods: [(name: String, code: Int?, grams: Double)] = [
        ("Abóbora", 64, 80), ("Arroz", 3, 130), ("Batata frita", 93, 85), ("Beterraba", 98, 40),
        ("Bife à milanesa", 340, 100), ("Carne bovina", 346, 100), ("Cenoura", 109, 50),
        ("Farofa", 131, 25), ("Feijão", 573, 80), ("Frango", 410, 100), ("Macarrão", nil, 120),
        ("Macarrão ao molho", nil, 140), ("Maionese de batata", nil, 70), ("Mandioca", 129, 80),
        ("Milho", 45, 60), ("Ovo", 488, 50), ("Purê", nil, 80), ("Repolho roxo", 150, 35),
        ("Salada", nil, 40), ("Tomate", 157, 60)
    ]

    private static func classifyRegions(_ photo: Data) throws -> Set<Int> {
        guard let model = try? regionalClassifier.get() else { return [] }
        let handler = VNImageRequestHandler(data: photo)
        var ids = Set<Int>()
        for y in [0.05, 0.50] {
            for x in [0.05, 0.50] {
                try Task.checkCancellation()
                let request = VNCoreMLRequest(model: model)
                request.regionOfInterest = CGRect(x: x, y: y, width: 0.45, height: 0.45)
                request.imageCropAndScaleOption = .scaleFill
                guard (try? handler.perform([request])) != nil,
                      let outputs = request.results as? [VNCoreMLFeatureValueObservation],
                      let values = outputs.first?.featureValue.multiArrayValue,
                      values.count == regionalFoods.count else { continue }
                if let best = (0..<values.count).max(by: { values[$0].doubleValue < values[$1].doubleValue }) {
                    // The published threshold for the paired staples. Other labels need stronger evidence.
                    let threshold = best == 1 || best == 8 ? 0.265 : 0.55
                    guard values[best].doubleValue >= threshold else { continue }
                    ids.insert(best)
                }
            }
        }
        return ids
    }
    private static func wholePlate(_ photo: Data, names: [String]) throws -> MealEntry? {
        let request = VNCoreMLRequest(model: try plateEstimator.get())
        request.imageCropAndScaleOption = .scaleFill
        try VNImageRequestHandler(data: photo).perform([request])
        let outputs = request.results as? [VNCoreMLFeatureValueObservation] ?? []
        func head(_ name: String) -> MLMultiArray? {
            outputs.first { $0.featureName == name }?.featureValue.multiArrayValue
        }
        guard let mass = head("mass_head"), mass.count == 1,
              let density = head("density_head"), density.count == 4 else { return nil }
        func softplus(_ x: Double) -> Double { max(0, x) + log1p(exp(-abs(x))) }
        let grams = softplus(mass[0].doubleValue).rounded()
        let values = (0..<4).map { softplus(density[$0].doubleValue) * 100 }
        let per100 = Nutrients(kcal: values[0], protein: values[3], carbs: values[2], fat: values[1])
        let food = FoodItem(name: "Prato completo", nutrients: per100, source: .photo)
        guard grams.isFinite, grams >= 1, food.valid,
              var entry = MealEntry(food: food, amount: grams, unit: "g") else { return nil }
        entry.recognizedFoodNames = names
        return entry
    }
    private enum ScanError: Error { case invalidModel }

    // The compiled model returns channel-first feature maps, including batch axes of size one.
    private struct Map {
        let storage: MLMultiArray
        let data: UnsafePointer<Float>
        let channels, rows, cols, sc, sy, sx: Int

        init?(_ array: MLMultiArray) {
            let shape = array.shape.suffix(3).map(\.intValue)
            let strides = Array(array.strides.suffix(3))
            guard shape.count == 3, array.dataType == .float32 else { return nil }
            storage = array
            data = UnsafePointer(array.dataPointer.assumingMemoryBound(to: Float.self))
            (channels, rows, cols) = (shape[0], shape[1], shape[2])
            (sc, sy, sx) = (strides[0].intValue, strides[1].intValue, strides[2].intValue)
        }

        subscript(_ c: Int, _ y: Int, _ x: Int) -> Float { data[c * sc + y * sy + x * sx] }
    }

    private struct Candidate {
        let label: Int
        let score: Float
        let box: CGRect
        let weights: [Float]
    }

    private static let extraLabels = [8: "Sorvete", 10: "Bolo", 13: "Café", 15: "Leite",
                                      50: "Carne frita", 57: "Sopa", 60: "Hambúrguer", 61: "Pizza",
                                      64: "Macarrão", 65: "Macarrão", 67: "Torta", 102: "Salada"]

    private static func detections(classes: Map, boxes: Map, coefficients: Map,
                                   foodEvidence: inout Bool, otherNames: inout Set<String>) -> [Candidate] {
        var result: [Candidate] = []
        for y in 0..<classes.rows {
            for x in 0..<classes.cols {
                // Require a supported class to win against all labels, including background.
                var best = 0
                var score = -Float.infinity
                for c in 0..<classes.channels where classes[c, y, x] > score {
                    best = c
                    score = classes[c, y, x]
                }
                if best > 0, best < 103, score > -0.84729786 { foodEvidence = true } // sigmoid > 0.30
                if score > 0, let name = extraLabels[best] { otherNames.insert(name) }
                guard score > 0, references[best] != nil else { continue }
                let edges = (0..<4).map { side -> Double in
                    let bins = (0..<16).map { Double(boxes[side * 16 + $0, y, x]) }
                    let peak = bins.max() ?? 0
                    let weights = bins.map { exp($0 - peak) }
                    return weights.enumerated().reduce(0.0) { $0 + Double($1.offset) * $1.element } / weights.reduce(0, +)
                }
                let rect = CGRect(x: (Double(x) + 0.5 - edges[0]) / Double(classes.cols),
                                  y: (Double(y) + 0.5 - edges[1]) / Double(classes.rows),
                                  width: (edges[0] + edges[2]) / Double(classes.cols),
                                  height: (edges[1] + edges[3]) / Double(classes.rows))
                result.append(Candidate(label: best, score: score, box: rect,
                                        weights: (0..<32).map { coefficients[$0, y, x] }))
            }
        }
        return result
    }

    private static func portions(candidates: [Candidate], prototypes: Map) throws -> [(Int, Double)] {
        var accepted: [Candidate] = []
        var claimed = Set<Int>()
        var areas: [Int: Int] = [:]
        var frame = CGRect.null
        // Sample the native mask at half resolution. Each foreground cell contributes once.
        let width = prototypes.cols / 2, height = prototypes.rows / 2
        for candidate in candidates.sorted(by: { $0.score > $1.score }) {
            try Task.checkCancellation()
            let rect = candidate.box.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard !rect.isNull, !rect.isEmpty else { continue }
            if accepted.contains(where: { previous in
                let intersection = previous.box.intersection(candidate.box)
                let overlap = intersection.isNull ? 0 : intersection.width * intersection.height
                let union = previous.box.width * previous.box.height + candidate.box.width * candidate.box.height - overlap
                return previous.label == candidate.label && overlap > 0.55 * union
            }) { continue }
            var pixels: [Int] = []
            for y in Int(floor(rect.minY * CGFloat(height)))..<min(height, Int(ceil(rect.maxY * CGFloat(height)))) {
                for x in Int(floor(rect.minX * CGFloat(width)))..<min(width, Int(ceil(rect.maxX * CGFloat(width)))) {
                    var logit: Float = 0
                    for c in 0..<32 { logit += candidate.weights[c] * prototypes[c, 2*y+1, 2*x+1] }
                    if logit > 0 { pixels.append(y * width + x) }
                }
            }
            let fresh = pixels.filter { !claimed.contains($0) }
            guard fresh.count >= 4, fresh.count * 2 > pixels.count else { continue }
            accepted.append(candidate)
            claimed.formUnion(fresh)
            areas[candidate.label, default: 0] += fresh.count
            for pixel in fresh {
                frame = frame.union(CGRect(x: pixel % width, y: pixel / width, width: 1, height: 1))
            }
        }
        guard !frame.isNull else { return [] }
        var totals: [Int: Double] = [:]
        for (label, area) in areas {
            guard let reference = references[label] else { continue }
            let fraction = Double(area) / Double(frame.width * frame.height)
            // A single component has no other food as a size cue. Use its reference serving.
            let grams = areas.count == 1 ? reference.grams : portion(reference: reference.grams, fraction: fraction)
            totals[reference.code, default: 0] += grams
        }
        return totals.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    static func portion(reference: Double, fraction: Double) -> Double {
        // Relative projected area modulates a typical serving. Depth is unknown.
        let scale = min(2.5, max(0.12, sqrt(max(0, fraction) / 0.25)))
        return max(1, (reference * scale).rounded())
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
