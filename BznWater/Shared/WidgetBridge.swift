import Foundation

/// Shared storage between the app and the widget/Live Activity extension.
/// Written by the app, read by WidgetKit. Safe when the App Group is missing (simulator).
enum WidgetBridge {
    static let appGroup = "group.com.bzn.water"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroup)
    }

    struct Snapshot {
        var consumedMl: Int
        var targetMl: Int
        var nextStep: Date?
        var stepMl: Int
        var style: String
    }

    static func push(consumedMl: Int, targetMl: Int, nextStep: Date?, stepMl: Int, style: String) {
        guard let d = defaults else { return }
        d.set(consumedMl, forKey: "consumedMl")
        d.set(targetMl, forKey: "targetMl")
        d.set(stepMl, forKey: "stepMl")
        d.set(style, forKey: "widgetStyle")
        if let nextStep {
            d.set(nextStep.timeIntervalSince1970, forKey: "nextStepAt")
        } else {
            d.removeObject(forKey: "nextStepAt")
        }
    }

    static func read() -> Snapshot {
        guard let d = defaults else {
            return Snapshot(consumedMl: 0, targetMl: 4000, nextStep: nil, stepMl: 500, style: "progress")
        }
        let next = d.object(forKey: "nextStepAt") as? Double
        return Snapshot(
            consumedMl: d.integer(forKey: "consumedMl"),
            targetMl: max(1000, d.integer(forKey: "targetMl")),
            nextStep: next.map(Date.init(timeIntervalSince1970:)),
            stepMl: max(100, d.integer(forKey: "stepMl")),
            style: d.string(forKey: "widgetStyle") ?? "progress"
        )
    }
}
