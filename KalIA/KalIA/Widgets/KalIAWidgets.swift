import SwiftUI
import UIKit
import WidgetKit

private struct WidgetEntry: TimelineEntry {
    let date: Date
    let summary: WidgetSnapshot?
}

private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> WidgetEntry { WidgetEntry(date: .now, summary: nil) }

    func getSnapshot(in context: Context, completion: @escaping (WidgetEntry) -> Void) {
        completion(WidgetEntry(date: .now, summary: WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetEntry>) -> Void) {
        let now = Date.now
        let data = WidgetSnapshot.load()
        let midnight = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime)
            ?? now.addingTimeInterval(3600)
        let entries = [WidgetEntry(date: now, summary: data), WidgetEntry(date: midnight, summary: data)]
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(1800))))
    }
}

private struct NutritionWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WidgetEntry

    var body: some View {
        let sameDay = entry.summary.map { Calendar.current.isDate($0.date, inSameDayAs: entry.date) } ?? false
        let remaining = sameDay ? entry.summary?.remaining : entry.summary?.goal
        let goal = entry.summary?.goal ?? 1
        Group {
            if family == .accessoryCircular {
                Gauge(value: remaining.map { min(max((goal - $0) / max(1, goal), 0), 1) } ?? 0) {
                    Image("MarkWidget").resizable().scaledToFit().accessibilityHidden(true)
                }.gaugeStyle(.accessoryCircular)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    Label { Text("Kal IA") } icon: { Image("MarkWidget").resizable().scaledToFit().frame(width: 20, height: 20) }.font(.caption.bold())
                    if let remaining {
                        Text(abs(remaining).formatted(.number.precision(.fractionLength(0))))
                            .font(.title.bold()).monospacedDigit().minimumScaleFactor(0.6)
                        Text(remaining < 0 ? "kcal acima" : "kcal restantes").font(.caption)
                        if family == .systemMedium && sameDay, let summary = entry.summary {
                            Text("P \(value(summary.protein)) · C \(value(summary.carbs)) · G \(value(summary.fat))")
                                .font(.caption.monospacedDigit())
                        }
                    } else { Text("Abra o Kal IA").font(.caption) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .modifier(WidgetBackdrop())
        .widgetURL(URL(string: "kalia://hoje"))
    }

    private func value(_ number: Double?) -> String {
        number.map { $0.formatted(.number.precision(.fractionLength(0))) + " g" } ?? "—"
    }
}

private struct NextMealWidgetView: View {
    let entry: WidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("Próxima refeição", systemImage: "clock").font(.caption.bold())
            if let meal = entry.summary?.next, let date = entry.summary?.nextDate, date >= entry.date {
                Text(meal).font(.headline).lineLimit(2)
                Text(date.formatted(date: .abbreviated, time: .shortened)).font(.caption)
            } else { Text("Nenhuma no plano").font(.caption) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .modifier(WidgetBackdrop())
        .widgetURL(URL(string: "kalia://plano"))
    }
}

private struct WidgetBackdrop: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOSApplicationExtension 17, *) {
            content.containerBackground(Color(uiColor: .secondarySystemBackground), for: .widget)
        } else {
            content.padding(12).background(Color(uiColor: .secondarySystemBackground))
        }
    }
}

private struct NutritionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KalIA.Nutrition", provider: Provider()) { NutritionWidgetView(entry: $0) }
            .configurationDisplayName("Energia e macros")
            .description("Acompanhe a meta de energia e os macronutrientes do dia.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

private struct NextMealWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KalIA.NextMeal", provider: Provider()) { NextMealWidgetView(entry: $0) }
            .configurationDisplayName("Próxima refeição")
            .description("Veja o próximo horário salvo no plano alimentar.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

@main
struct KalIAWidgetBundle: WidgetBundle {
    var body: some Widget {
        NutritionWidget()
        NextMealWidget()
    }
}
