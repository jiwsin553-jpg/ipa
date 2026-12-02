import Foundation
import ActivityKit

/// Compiled into both the app target and the widget extension.
/// ActivityKit itself is only available from iOS 16.1, so the whole type
/// is annotated and only referenced from guarded code.
@available(iOS 16.1, *)
@available(iOSApplicationExtension 16.1, *)
struct BznStepAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var consumedMl: Int
        var dueMl: Int
        var stepStart: Date
        var stepEnd: Date
        var nextStep: Date?
    }

    var targetMl: Int
    var bottleMl: Int
}
