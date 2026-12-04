import Foundation

enum BarcodeError: LocalizedError {
    case invalid, notFound, rateLimited, unavailable, incomplete
    var errorDescription: String? {
        switch self {
        case .invalid: return "Informe um código EAN ou UPC válido."
        case .notFound: return "Produto não encontrado. Você pode cadastrar os dados do rótulo."
        case .rateLimited: return "Limite de consultas atingido. Aguarde antes de tentar novamente."
        case .unavailable: return "Open Food Facts indisponível. Use o catálogo local ou o cadastro manual."
        case .incomplete: return "O produto foi encontrado sem dados suficientes. Cadastre o rótulo manualmente."
        }
    }
}

enum Barcode {
    static func normalized(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard [8, 12, 13, 14].contains(value.count),
              value.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        let digits = value.utf8.map { Int($0) - 48 }
        let sum = digits.dropLast().reversed().enumerated().reduce(0) {
            $0 + $1.element * ($1.offset.isMultiple(of: 2) ? 3 : 1)
        }
        return digits.last == (10 - sum % 10) % 10 ? value : nil
    }

    static func matches(_ code: String, _ other: String?) -> Bool {
        guard let other else { return false }
        return code.drop(while: { $0 == "0" }) == other.drop(while: { $0 == "0" })
    }
}

actor OpenFoodFacts {
    static let shared = OpenFoodFacts()
    private var requests: [Date] = []
    private let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    func product(_ text: String) async throws -> FoodItem {
        guard let code = Barcode.normalized(text) else { throw BarcodeError.invalid }
        requests.removeAll { $0.timeIntervalSinceNow < -60 }
        guard requests.count < 12 else { throw BarcodeError.rateLimited }
        requests.append(.now)
        var components = URLComponents()
        components.scheme = "https"
        components.host = "world.openfoodfacts.org"
        components.path = "/api/v2/product/\(code).json"
        components.queryItems = [URLQueryItem(name: "fields", value: "product_name,brands,nutriments,nutrition_data_per,product_quantity_unit")]
        guard let url = components.url else { throw BarcodeError.invalid }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("KalIA/1.0 (com.kal.ia; iOS)", forHTTPHeaderField: "User-Agent")
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch is CancellationError { throw CancellationError() }
        catch { throw BarcodeError.unavailable }
        guard let http = response as? HTTPURLResponse else { throw BarcodeError.unavailable }
        if http.statusCode == 404 { throw BarcodeError.notFound }
        if http.statusCode == 429 { throw BarcodeError.rateLimited }
        guard (200..<300).contains(http.statusCode) else { throw BarcodeError.unavailable }
        let result = try JSONDecoder().decode(ProductResponse.self, from: data)
        guard result.status == 1, let product = result.product else { throw BarcodeError.notFound }
        guard let name = product.product_name, let kcal = product.nutriments?["energy-kcal_100g"]?.number else {
            throw BarcodeError.incomplete
        }
        let values = product.nutriments ?? [:]
        let basis: FoodBasis = ["l", "cl", "dl", "ml"].contains(product.product_quantity_unit?.lowercased() ?? "") ? .milliliters : .grams
        let nutrients = Nutrients(kcal: kcal, protein: values["proteins_100g"]?.number,
                                  carbs: values["carbohydrates_100g"]?.number, fat: values["fat_100g"]?.number,
                                  fiber: values["fiber_100g"]?.number, sugars: values["sugars_100g"]?.number,
                                  saturatedFat: values["saturated-fat_100g"]?.number,
                                  sodium: values["sodium_100g"]?.number.map { $0 * 1000 })
        let item = FoodItem(id: "off-\(code.drop(while: { $0 == "0" }))", name: name, brand: product.brands,
                            category: "Industrializados", barcode: code, basis: basis, nutrients: nutrients,
                            source: .openFoodFacts, updated: Date.now.ISO8601Format())
        guard item.valid else { throw BarcodeError.incomplete }
        return item
    }
}

private struct ProductResponse: Decodable {
    var status: Int?
    var product: Product?

    struct Product: Decodable {
        var product_name: String?
        var brands: String?
        var product_quantity_unit: String?
        var nutriments: [String: Scalar]?
    }

    struct Scalar: Decodable {
        var number: Double?
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            number = (try? container.decode(Double.self)) ?? (try? container.decode(String.self))?.decimalNumber
        }
    }
}
