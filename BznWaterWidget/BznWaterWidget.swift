import WidgetKit
import SwiftUI

// MARK: - Timeline

struct BznEntry: TimelineEntry {
    let date: Date
    let consumedMl: Int
    let targetMl: Int
    let nextStep: Date?
    let stepMl: Int
}

struct BznProvider: TimelineProvider {
    func placeholder(in context: Context) -> BznEntry {
        BznEntry(date: Date(), consumedMl: 1500, targetMl: 4000, nextStep: Date().addingTimeInterval(1800), stepMl: 500)
    }

    func getSnapshot(in context: Context, completion: @escaping (BznEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BznEntry>) -> Void) {
        let now = Date()
        let current = entry()
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: [current], policy: .after(next)))
    }

    private func entry() -> BznEntry {
        let snapshot = WidgetBridge.read()
        return BznEntry(
            date: Date(),
            consumedMl: snapshot.consumedMl,
            targetMl: snapshot.targetMl,
            nextStep: snapshot.nextStep,
            stepMl: snapshot.stepMl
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

    private var small: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.12), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: max(0.02, progress))
                    .stroke(
                        AngularGradient(colors: [Brand.blue, Brand.cyan, Brand.blue], center: .center),
                        style: StrokeStyle(lineWidth: 9, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("\(entry.consumedMl) mL")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Brand.textDim)
                }
            }
            .frame(width: 82, height: 82)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var medium: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.12), lineWidth: 11)
                Circle()
                    .trim(from: 0, to: max(0.02, progress))
                    .stroke(
                        AngularGradient(colors: [Brand.blue, Brand.cyan, Brand.blue], center: .center),
                        style: StrokeStyle(lineWidth: 11, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Text("\(Int(progress * 100))%")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 92, height: 92)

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
                GeometryReader { geo in
                    Capsule().fill(Color.white.opacity(0.12))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Brand.gradient).frame(width: geo.size.width * progress)
                        }
                }
                .frame(height: 5)
            }
        }
        .padding(.horizontal, 4)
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
