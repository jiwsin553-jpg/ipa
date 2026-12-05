import SwiftUI
import UIKit
import Vision

struct LabelReading {
    var lines: [String]
    var suggestedPortion: Double?
    var suggestedBasis: FoodBasis?

    init(lines: [String]) {
        self.lines = lines
        if let row = lines.first(where: { $0.searchKey.contains("porcao") && !$0.searchKey.contains("porcoes") }),
           let match = row.firstMatch(of: #/([0-9]+(?:[.,][0-9]+)?)\s*(ml|g)\b/#.ignoresCase()) {
            suggestedPortion = String(match.output.1).decimalNumber
            suggestedBasis = match.output.2.lowercased() == "ml" ? .milliliters : .grams
        }
    }

    func nutrients(column: Int) -> Nutrients? {
        guard let energy = number(["valor energetico", "energia", "kcal"], column: column) else { return nil }
        return Nutrients(kcal: energy, protein: number(["proteina"], column: column),
                         carbs: number(["carboidrato"], column: column),
                         fat: number(["gorduras totais", "gordura total"], column: column),
                         fiber: number(["fibra alimentar", "fibras"], column: column),
                         sugars: number(["acucares totais", "acucar total"], column: column),
                         saturatedFat: number(["gorduras saturadas", "gordura saturada"], column: column),
                         sodium: number(["sodio"], column: column))
    }

    private func number(_ terms: [String], column: Int) -> Double? {
        guard column >= 0 else { return nil }
        for line in lines {
            let normalized = line.searchKey
            guard let term = terms.first(where: { normalized.hasPrefix($0) }) else { continue }
            let tail = normalized.dropFirst(term.count)
            let values = tail.matches(of: #/([0-9]+(?:[.,][0-9]+)?)\s*(%|kj)?/#)
                .filter { $0.output.2 == nil }.compactMap { String($0.output.1).decimalNumber }
            if values.indices.contains(column) { return values[column] }
        }
        return nil
    }
}

enum LabelScanner {
    static func read(_ bytes: Data) async throws -> LabelReading {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["pt-BR", "en-US"]
            request.usesLanguageCorrection = true
            try VNImageRequestHandler(data: bytes).perform([request])
            let observations = request.results ?? []
            var rows: [[VNRecognizedTextObservation]] = []
            for observation in observations.sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
                if let tail = rows.last, let first = tail.first,
                   abs(first.boundingBox.midY - observation.boundingBox.midY) < min(first.boundingBox.height, observation.boundingBox.height) * 0.6 {
                    rows[rows.count - 1].append(observation)
                } else { rows.append([observation]) }
            }
            let lines = rows.map {
                $0.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
                    .compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
            }
            return LabelReading(lines: lines)
        }.value
    }
}

struct LabelReview: View {
    @Environment(\.dismiss) private var dismiss
    var completion: (FoodItem) -> Void
    var barcode: String? = nil
    @State private var photo: Data?
    @State private var reading: LabelReading?
    @State private var error: String?
    @State private var processing = false
    @State private var column = 0
    @State private var basis = FoodBasis.grams
    @State private var perServing = false
    @State private var serving = ""

    var body: some View {
        Form {
            Section("Imagem do rótulo") { PhotoInput(photo: $photo) }
            if processing { ProgressView("Lendo rótulo") }
            if let error { Text(error).foregroundStyle(.secondary) }
            if let reading, !reading.lines.isEmpty {
                Section("Texto reconhecido") {
                    Text(reading.lines.joined(separator: "\n")).font(.caption.monospaced()).textSelection(.enabled)
                }
                Section("Coluna nutricional") {
                    Picker("Coluna a usar", selection: $column) {
                        Text("Primeira").tag(0)
                        Text("Segunda").tag(1)
                        Text("Terceira").tag(2)
                    }
                    Picker("Unidade", selection: $basis) { ForEach(FoodBasis.allCases) { Text($0.rawValue).tag($0) } }
                    Toggle("Valores por porção", isOn: $perServing)
                    if perServing { DecimalField(title: "Tamanho da porção (\(basis.rawValue))", text: $serving) }
                    if let nutrients = reading.nutrients(column: column), let photo, let image = UIImage(data: photo) {
                        HStack(alignment: .top) {
                            Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: 130)
                            VStack(alignment: .leading) {
                                Text(perServing ? "Por porção" : "Por 100 \(basis.rawValue)").font(.headline)
                                NutritionLine(total: nutrients)
                            }
                        }
                    }
                }
            }
            Button("Revisar e preencher") {
                var portions: [FoodPortion] = []
                var factor = 1.0
                if perServing {
                    guard let amount = serving.decimalNumber, (0.01...10_000).contains(amount) else {
                        error = "Informe o tamanho da porção antes de converter."
                        return
                    }
                    portions = [FoodPortion(name: "porção", amount: amount)]
                    factor = 100 / amount
                }
                let initial = reading?.nutrients(column: column)?.scaled(factor) ?? Nutrients()
                completion(FoodItem(name: "", barcode: barcode, basis: basis, nutrients: initial, portions: portions))
                dismiss()
            }.disabled(processing)
        }
        .navigationTitle("Ler tabela nutricional")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        .task(id: photo) {
            reading = nil
            error = nil
            processing = false
            guard let photo else { return }
            processing = true
            do {
                let result = try await LabelScanner.read(photo)
                guard !Task.isCancelled else { return }
                reading = result
                if let amount = result.suggestedPortion { serving = String(amount) }
                if let unit = result.suggestedBasis { basis = unit }
                if result.lines.isEmpty { error = "Nenhum texto reconhecido. Experimente uma foto mais próxima ou preencha manualmente." }
            } catch {
                guard !Task.isCancelled else { return }
                self.error = "Não foi possível interpretar esta imagem. Preencha os valores manualmente."
            }
            processing = false
        }
    }
}
