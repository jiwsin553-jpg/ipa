import Foundation
import ActivityKit

/// Live Activity + Dynamic Island bridge.
/// Uses the iOS 16.1 ActivityKit surface, so it works on 16.1 and later.
/// Silently no-ops when the user disabled Live Activities for the app.
@available(iOS 16.1, *)
final class LiveActivityService {
    static let shared = LiveActivityService()
    private var activity: Activity<BznStepAttributes>?

    var isEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func start(plan: HydrationPlan, settings: AppSettings, consumedMl: Int) {
        guard isEnabled, let slot = plan.activeSlot ?? plan.nextSlot else { return }
        if activity != nil {
            update(plan: plan, consumedMl: consumedMl)
            return
        }
        let attributes = BznStepAttributes(targetMl: plan.targetMl, bottleMl: settings.bottleMl)
        let state = contentState(for: slot, plan: plan)
        activity = try? Activity.request(attributes: attributes, contentState: state, pushType: nil)
    }

    func update(plan: HydrationPlan, consumedMl: Int) {
        guard let activity else { return }
        // Nothing left to show (goal reached or deadline passed): dismiss it.
        guard let slot = plan.activeSlot ?? plan.nextSlot else {
            end()
            return
        }
        let state = contentState(for: slot, plan: plan)
        Task { await activity.update(using: state) }
    }

    func end() {
        guard let activity else { return }
        Task { await activity.end(using: nil, dismissalPolicy: .immediate) }
        self.activity = nil
    }

    private func contentState(for slot: PlanSlot, plan: HydrationPlan) -> BznStepAttributes.ContentState {
        BznStepAttributes.ContentState(
            consumedMl: slot.consumedMl,
            dueMl: slot.dueMl,
            stepStart: slot.start,
            stepEnd: slot.drinkEnd,
            nextStep: plan.nextSlot?.start
        )
    }
}
