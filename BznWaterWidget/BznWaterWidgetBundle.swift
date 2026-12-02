import WidgetKit
import SwiftUI
import ActivityKit

@main
struct BznWaterWidgetBundle: WidgetBundle {
    @WidgetBundleBuilder
    var body: some Widget {
        BznWaterWidget()
        if #available(iOSApplicationExtension 16.1, *) {
            BznStepLiveActivity()
        }
    }
}

// MARK: - Live Activity

@available(iOS 16.1, *)
@available(iOSApplicationExtension 16.1, *)
struct BznStepLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BznStepAttributes.self) { context in
            lockScreen(context)
                .activityBackgroundTint(Color(hex: 0x0A1320))
                .activitySystemActionForegroundColor(Brand.cyan)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: "drop.fill").foregroundStyle(Brand.cyan)
                        Text("\(context.state.consumedMl)/\(context.state.dueMl)")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: timerRange(endingAt: context.state.stepEnd), countsDown: true)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Brand.cyan)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text("Hora de hidratar")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ProgressView(value: min(1, Double(context.state.consumedMl) / Double(max(context.state.dueMl, 1))))
                        .tint(Brand.cyan)
                }
            } compactLeading: {
                Image(systemName: "drop.fill").foregroundStyle(Brand.cyan)
            } compactTrailing: {
                Text(timerInterval: timerRange(endingAt: context.state.stepEnd), countsDown: true)
                    .monospacedDigit()
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Brand.cyan)
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "drop.fill").foregroundStyle(Brand.cyan)
            }
            .keylineTint(Brand.cyan)
        }
    }

    private func lockScreen(_ context: ActivityViewContext<BznStepAttributes>) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.15), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: min(1, Double(context.state.consumedMl) / Double(max(context.state.dueMl, 1))))
                    .stroke(Brand.gradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "drop.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Brand.cyan)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text("HORA DE HIDRATAR")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(Brand.cyan)
                Text("\(context.state.consumedMl) de \(context.state.dueMl) mL")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Até \(context.state.stepEnd, style: .time)")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Color(hex: 0x8B98A8))
            }
            Spacer()
            Text(timerInterval: timerRange(endingAt: context.state.stepEnd), countsDown: true)
                .monospacedDigit()
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(16)
    }

    /// `Text(timerInterval:)` requires a valid range; a finished step would
    /// otherwise build `now...pastDate` and crash at runtime.
    private func timerRange(endingAt end: Date) -> ClosedRange<Date> {
        let start = Date()
        return start...max(end, start.addingTimeInterval(1))
    }
}
