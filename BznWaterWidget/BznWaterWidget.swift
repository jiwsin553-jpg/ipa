import WidgetKit
import SwiftUI

// MARK: - Timeline

struct BznEntry: TimelineEntry {
    let date: Date
    let consumedMl: Int
    let targetMl: Int
    let nextStep: Date?
    let stepMl: Int
    let style: String
}

struct BznProvider: TimelineProvider {
    func placeholder(in context: Context) -> BznEntry {
        BznEntry(
            date: Date(),
            consumedMl: 1500,
            targetMl: 4000,
            nextStep: Date().addingTimeInterval(1800),
            stepMl: 500,
            style: "progress"
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (BznEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BznEntry>) -> Void) {
        let now = Date()
        let current = entry()
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        )

        var dates: [Date] = [now]
        if let next = current.nextStep, next > now, next < midnight {
            dates.append(next)
        }
        dates.append(midnight)

        let entries = dates.map { date in
            BznEntry(
                date: date,
                consumedMl: date >= midnight ? 0 : current.consumedMl,
                targetMl: current.targetMl,
                nextStep: date >= midnight ? nil : current.nextStep,
                stepMl: current.stepMl,
                style: current.style
            )
        }
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }

    private func entry() -> BznEntry {
        let snapshot = WidgetBridge.read()
        return BznEntry(
            date: Date(),
            consumedMl: snapshot.consumedMl,
            targetMl: snapshot.targetMl,
            nextStep: snapshot.nextStep,
            stepMl: snapshot.stepMl,
            style: snapshot.style
        )
    }
}

// MARK: - Views

struct BznWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: BznEntry

    private var progress: Double {
        min(1, Double(entry.consumedMl) / Double(max(entry.targetMl, 1)))
    }

    private var isLocked: Bool {
        family == .accessoryCircular || family == .accessoryInline || family == .accessoryRectangular
    }

    var body: some View {
        background(
            Group {
                if family == .accessoryInline {
                    Text("\(entry.consumedMl)/\(entry.targetMl) mL")
                } else if family == .accessoryRectangular {
                    rectangular
                } else if isLocked {
                    lockScreen
                } else if family == .systemSmall {
                    small
                } else {
                    medium
                }
            }
        )
    }

    @ViewBuilder
    private func background<V: View>(_ content: V) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(for: .widget) {
                BackgroundView(isLocked: isLocked)
            }
        } else {
            content.background(BackgroundView(isLocked: isLocked))
        }
    }

    private var nextSipStyle: Bool { entry.style == "nextSip" }

    private var small: some View {
        Group {
            if nextSipStyle {
                VStack(alignment: .leading, spacing: 5) {
                    Text("PRÓXIMO GOLE")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(Brand.cyan)
                    if let next = entry.nextStep {
                        Text(next, style: .time)
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text("\(entry.stepMl) mL")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(Brand.textDim)
                    } else {
                        Text("Em dia")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Sem etapa pendente")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(Brand.textDim)
                    }
                    Spacer(minLength: 0)
                    progressBar
                    if #available(iOSApplicationExtension 17.0, *) {
                        quickLogButton(compact: true)
                    }
                    Text("\(entry.consumedMl) de \(entry.targetMl) mL")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Brand.textDim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 8) {
                    progressRing(size: 82, lineWidth: 9, fontSize: 22)
                    Group {
                        if let next = entry.nextStep {
                            Text("Próxima \(next, style: .time)")
                        } else {
                            Text("Plano do dia")
                        }
                    }
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Brand.cyan)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var medium: some View {
        Group {
            if nextSipStyle {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("PRÓXIMO GOLE")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .tracking(1.6)
                            .foregroundStyle(Brand.cyan)
                        if let next = entry.nextStep {
                            Text(next, style: .time)
                                .font(.system(size: 34, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("\(entry.stepMl) mL nesta etapa")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Brand.textDim)
                        } else {
                            Text("Em dia")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Nenhuma etapa pendente")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Brand.textDim)
                        }
                        Spacer(minLength: 0)
                        progressBar
                        Text("\(entry.consumedMl) de \(entry.targetMl) mL")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(Brand.textDim)
                    }
                    progressRing(size: 88, lineWidth: 10, fontSize: 22)
                }
            } else {
                HStack(spacing: 18) {
                    progressRing(size: 92, lineWidth: 11, fontSize: 24)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("BZN WATER")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .tracking(1.6)
                            .foregroundStyle(Brand.cyan)
                        Text("\(entry.consumedMl) de \(entry.targetMl) mL")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        if let next = entry.nextStep {
                            HStack(spacing: 4) {
                                Text("Próxima etapa")
                                Text(next, style: .time)
                                Text("· \(entry.stepMl) mL")
                            }
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Brand.textDim)
                        } else {
                            Text("Meta concluída ou em pausa")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(Brand.textDim)
                        }
                        progressBar
                        if #available(iOSApplicationExtension 17.0, *) {
                            quickLogButton(compact: false)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 4)
    }

    /// Interactive widget action (iOS 17+). The log is queued in the App Group
    /// without opening the app, so the widget updates immediately.
    @available(iOSApplicationExtension 17.0, *)
    @ViewBuilder
    private func quickLogButton(compact: Bool) -> some View {
        let volume = max(100, min(1000, entry.stepMl))
        Button(intent: WidgetQuickLogIntent(amountMl: volume)) {
            HStack(spacing: 5) {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                Text("\(volume) mL")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, compact ? 4 : 5)
            .background(Brand.blue.opacity(0.9), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Registrar \(volume) mililitros")
    }

    private func progressRing(size: CGFloat, lineWidth: CGFloat, fontSize: CGFloat) -> some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.02, progress))
                .stroke(
                    AngularGradient(colors: [Brand.blue, Brand.cyan, Brand.blue], center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Text("\(Int(progress * 100))%")
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }

    private var progressBar: some View {
        GeometryReader { geo in
            Capsule()
                .fill(Color.white.opacity(0.14))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Brand.gradient)
                        .frame(width: max(4, geo.size.width * progress))
                }
        }
        .frame(height: 5)
    }

    private var lockScreen: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 11))
                Text("\(Int(progress * 100))%")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 10))
                Text("\(entry.consumedMl) de \(entry.targetMl) mL")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            Capsule()
                .fill(Color.white.opacity(0.25))
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Color.white)
                            .frame(width: max(2, geo.size.width * progress))
                    }
                }
            if let next = entry.nextStep {
                Text("Próxima \(next, style: .time) · \(entry.stepMl) mL")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .opacity(0.8)
            }
        }
    }
}

struct BackgroundView: View {
    var isLocked: Bool

    var body: some View {
        if isLocked {
            Color.clear
        } else {
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x0A1320), Color(hex: 0x080C12)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(Brand.blue.opacity(0.18))
                    .frame(width: 160)
                    .blur(radius: 40)
                    .offset(x: 70, y: -60)
            }
        }
    }
}

// MARK: - Widget configuration

struct BznWaterWidget: Widget {
    let kind = "BznWaterWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BznProvider()) { entry in
            BznWidgetView(entry: entry)
        }
        .configurationDisplayName("Bzn Water")
        .description("Sua meta, progresso e próxima etapa de hidratação.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
