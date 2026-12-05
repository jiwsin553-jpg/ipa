import CoreData
import Foundation

enum StoreError: LocalizedError {
    case invalidData, missingDatabase
    var errorDescription: String? {
        switch self {
        case .invalidData: return "Os dados estão incompletos, inválidos ou pertencem a uma versão incompatível."
        case .missingDatabase: return "A tabela TACO não foi encontrada nos recursos do aplicativo."
        }
    }
}

@MainActor
final class LocalStore {
    private let container: NSPersistentContainer

    init(inMemory: Bool = false, url: URL? = nil) throws {
        let model = NSManagedObjectModel()
        let entity = NSEntityDescription()
        entity.name = "AppSnapshot"
        entity.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
        let payload = NSAttributeDescription()
        payload.name = "payload"
        payload.attributeType = .binaryDataAttributeType
        entity.properties = [payload]
        model.entities = [entity]
        container = NSPersistentContainer(name: "KalIA", managedObjectModel: model)
        let storeURL = url ?? NSPersistentContainer.defaultDirectoryURL().appendingPathComponent("KalIA.sqlite")
        if !inMemory {
            try FileManager.default.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        let options: [AnyHashable: Any] = [
            NSMigratePersistentStoresAutomaticallyOption: true,
            NSInferMappingModelAutomaticallyOption: true,
            NSPersistentStoreFileProtectionKey: FileProtectionType.complete
        ]
        try container.persistentStoreCoordinator.addPersistentStore(
            ofType: inMemory ? NSInMemoryStoreType : NSSQLiteStoreType,
            configurationName: nil, at: inMemory ? nil : storeURL, options: inMemory ? nil : options)
    }

    private func snapshot() throws -> NSManagedObject? {
        let request = NSFetchRequest<NSManagedObject>(entityName: "AppSnapshot")
        request.fetchLimit = 1
        return try container.viewContext.fetch(request).first
    }

    func load() throws -> AppData {
        guard let bytes = try snapshot()?.value(forKey: "payload") as? Data else { return AppData() }
        return try Self.decode(bytes)
    }

    func save(_ data: AppData) throws {
        guard data.valid else { throw StoreError.invalidData }
        let encoded = try JSONEncoder().encode(data)
        let context = container.viewContext
        let row = try snapshot() ?? NSEntityDescription.insertNewObject(forEntityName: "AppSnapshot", into: context)
        row.setValue(encoded, forKey: "payload")
        do { try context.save() }
        catch { context.rollback(); throw error }
    }

    static func decode(_ bytes: Data) throws -> AppData {
        let decoded = try JSONDecoder().decode(AppData.self, from: bytes)
        guard decoded.valid else { throw StoreError.invalidData }
        return decoded
    }
}

struct FoodCatalog {
    let bundled: [FoodItem]

    init(bundle: Bundle = .main) throws {
        let url = bundle.url(forResource: "taco", withExtension: "json")
            ?? bundle.url(forResource: "taco", withExtension: "json", subdirectory: "FoodDatabase")
        guard let url else { throw StoreError.missingDatabase }
        bundled = try JSONDecoder().decode([FoodItem].self, from: Data(contentsOf: url))
        guard !bundled.isEmpty, bundled.allSatisfy(\.valid) else { throw StoreError.invalidData }
    }

    static func search(_ query: String, in foods: [FoodItem], limit: Int = 80) -> [FoodItem] {
        let synonyms = ["macaxeira": "mandioca", "aipim": "mandioca", "carioca": "carioca",
                        "carioquinha": "carioca", "inglesa": "batata", "macarrao": "macarrao",
                        "branco": "tipo 1", "jerimum": "abobora"]
        let terms = query.terms.filter { !["de", "da", "do", "das", "dos"].contains($0) }
        guard !terms.isEmpty else { return Array(foods.prefix(limit)) }
        return foods.compactMap { food -> (FoodItem, Int)? in
            let name = food.name.searchKey
            let commonNames = ["taco-3": "arroz branco cozido", "taco-561": "feijao carioca cozido",
                               "taco-410": "file de frango grelhado", "taco-53": "pao frances pao de sal cacetinho"]
            if let common = commonNames[food.id], terms.allSatisfy({ common.terms.contains($0) }) { return (food, -2) }
            if name.contains(query.searchKey) || food.barcode == query { return (food, -1) }
            let words = (food.name + " " + (food.brand ?? "")).terms
            var score = 0
            for term in terms {
                let aliases = synonyms[term]?.terms ?? []
                if words.contains(term) || (!aliases.isEmpty && aliases.allSatisfy(words.contains)) { continue }
                if words.contains(where: { $0.hasPrefix(term) }) { score += 1; continue }
                if term.count >= 4, words.contains(where: { near(term, $0) }) { score += 2; continue }
                return nil
            }
            return (food, score)
        }.sorted { ($0.1, $0.0.name) < ($1.1, $1.0.name) }.prefix(limit).map { $0.0 }
    }

    private static func near(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs), b = Array(rhs)
        guard abs(a.count - b.count) <= 1 else { return false }
        if a.count == b.count {
            let differences = a.indices.filter { a[$0] != b[$0] }
            return differences.count <= 1 || (differences.count == 2 &&
                differences[1] == differences[0] + 1 && a[differences[0]] == b[differences[1]] &&
                a[differences[1]] == b[differences[0]])
        }
        let longer = a.count > b.count ? a : b
        let shorter = a.count > b.count ? b : a
        let index = shorter.indices.first { shorter[$0] != longer[$0] } ?? shorter.count
        return Array(longer.dropFirst(index + 1)) == Array(shorter.dropFirst(index))
    }
}
