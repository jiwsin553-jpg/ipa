import Foundation
import HealthKit

/// Optional. Writes dietary water samples only after explicit permission.
final class HealthKitService {
    static let shared = HealthKitService()
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async -> Bool {
        guard isAvailable, let water = HKObjectType.quantityType(forIdentifier: .dietaryWater) else { return false }
        do {
            try await store.requestAuthorization(toShare: [water], read: [water])
            return true
        } catch {
            return false
        }
    }

    func save(amountMl: Int, at date: Date) async {
        guard isAvailable, let type = HKObjectType.quantityType(forIdentifier: .dietaryWater) else { return }
        let quantity = HKQuantity(unit: .literUnit(with: .milli), doubleValue: Double(amountMl))
        let sample = HKQuantitySample(type: type, quantity: quantity, start: date, end: date)
        try? await store.save(sample)
    }

    func todayTotal() async -> Int? {
        guard isAvailable, let type = HKObjectType.quantityType(forIdentifier: .dietaryWater) else { return nil }
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date())
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, stats, _ in
                let value = stats?.sumQuantity()?.doubleValue(for: .literUnit(with: .milli))
                continuation.resume(returning: value.map { Int($0) })
            }
            store.execute(query)
        }
    }
}
