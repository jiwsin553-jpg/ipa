import Foundation

struct NutritionPeriod {
    var logDays: Int
    var average: Nutrients?
    var averageWeight: Double?
}

struct WeightPoint: Identifiable {
    var date: Date
    var weight: Double
    var average: Double
    var id: Date { date }
}

enum ProgressMetrics {
    static func period(_ data: AppData, days: Int, ending: Date, calendar: Calendar = .current) -> NutritionPeriod {
        let end = calendar.startOfDay(for: ending)
        let start = calendar.date(byAdding: .day, value: 1 - days, to: end) ?? end
        let last = calendar.date(byAdding: .day, value: 1, to: end) ?? ending
        let totals = Dictionary(grouping: data.meals.filter { $0.date >= start && $0.date < last }) {
            calendar.startOfDay(for: $0.date)
        }
        let average = totals.isEmpty ? nil : totals.values.flatMap { $0 }.reduce(Nutrients.zero) { $0 + $1.total }
            .scaled(1 / Double(totals.count))
        let weights = weightPoints(data.progress, calendar: calendar).filter { $0.date >= start && $0.date < last }
        return NutritionPeriod(logDays: totals.count, average: average,
                               averageWeight: weights.isEmpty ? nil : weights.map(\.weight).reduce(0, +) / Double(weights.count))
    }

    static func weightPoints(_ records: [BodyRecord], calendar: Calendar = .current) -> [WeightPoint] {
        let recordsByDay = Dictionary(grouping: records.compactMap { record in
            record.weight.map { (calendar.startOfDay(for: record.date), $0) }
        }, by: { $0.0 })
        let weights = recordsByDay.mapValues { $0.map { $0.1 }.reduce(0, +) / Double($0.count) }
        return weights.keys.sorted().compactMap { date in
            guard let value = weights[date], let cutoff = calendar.date(byAdding: .day, value: -6, to: date) else { return nil }
            let range = weights.filter { $0.key >= cutoff && $0.key <= date }.values
            return WeightPoint(date: date, weight: value, average: range.reduce(0, +) / Double(range.count))
        }
    }

    static func weightChange(_ records: [BodyRecord], ending: Date, calendar: Calendar = .current) -> Double? {
        let end = calendar.startOfDay(for: ending)
        guard let comparison = calendar.date(byAdding: .day, value: -7, to: end),
              let start = calendar.date(byAdding: .day, value: -13, to: end) else { return nil }
        let points = weightPoints(records, calendar: calendar).filter { $0.date >= start && $0.date <= end }
        let prior = points.filter { $0.date <= comparison }
        let recent = points.filter { $0.date > comparison }
        guard prior.count >= 3, recent.count >= 3 else { return nil }
        let recentTotal = recent.reduce(0.0) { $0 + $1.weight }
        let priorTotal = prior.reduce(0.0) { $0 + $1.weight }
        let recentAverage = recentTotal / Double(recent.count)
        let priorAverage = priorTotal / Double(prior.count)
        return recentAverage - priorAverage
    }
}
