import Foundation

struct WidgetSnapshot: Codable {
    let date: Date
    let remaining: Double
    let goal: Double
    let protein: Double?
    let carbs: Double?
    let fat: Double?
    let next: String?
    let nextDate: Date?

    private static let key = "nutrition-snapshot"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: "group.com.kal.ia") }

    static func load() -> Self? {
        guard let bytes = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: bytes)
    }

    static func save(_ value: Self?) {
        if let value, let bytes = try? JSONEncoder().encode(value) { defaults?.set(bytes, forKey: key) }
        else { defaults?.removeObject(forKey: key) }
    }
}
