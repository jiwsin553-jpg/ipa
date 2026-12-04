import SwiftUI

// MARK: - Water wave

struct WaveShape: Shape {
    var phase: Double
    var amplitude: CGFloat
    var baseline: CGFloat

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let y = rect.height * baseline
        path.move(to: CGPoint(x: 0, y: y))
        let width = rect.width
        let step: CGFloat = 4
        var x: CGFloat = 0
        while x <= width {
            let angle = Double(x / max(width, 1)) * .pi * 2 + phase
            let offset = CGFloat(sin(angle)) * amplitude
            path.addLine(to: CGPoint(x: x, y: y + offset))
            x += step
        }
        path.addLine(to: CGPoint(x: width, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.closeSubpath()
        return path
    }
}

@MainActor
struct WaterFill: View {
    var progress: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: progress <= 0)) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate * 0.9
            GeometryReader { geo in
                let clamped = min(max(progress, 0), 1)
                let baseline = max(0, 1 - clamped)
                ZStack {
                    WaveShape(phase: phase, amplitude: 5, baseline: baseline)
                        .fill(Brand.waterGradient.opacity(0.55))
                    WaveShape(phase: phase + 1.4, amplitude: 4, baseline: min(1, baseline + 0.015))
                        .fill(Brand.waterGradient)
                        .opacity(0.9)
                    LinearGradient(
                        colors: [.white.opacity(0.25), .clear],
                        startPoint: .top,
                        endPoint: .center
                    )
                    .mask(WaveShape(phase: phase, amplitude: 5, baseline: baseline))
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }
}

// MARK: - Progress ring

struct ProgressRing<Label: View>: View {
    @Environment(\.colorScheme) private var scheme
    var progress: Double
    var size: CGFloat
    var lineWidth: CGFloat
    var showsWave: Bool
    private let label: () -> Label

    init(
        progress: Double,
        size: CGFloat,
        lineWidth: CGFloat = 16,
        showsWave: Bool = true,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.progress = progress
        self.size = size
        self.lineWidth = lineWidth
        self.showsWave = showsWave
        self.label = label
    }

    var body: some View {
        let t = Theme(scheme: scheme)
        ZStack {
            Circle()
                .stroke(t.ringTrack, lineWidth: lineWidth)

            if showsWave {
                ZStack {
                    Circle().fill(t.card)
                    WaterFill(progress: progress)
                    Circle().strokeBorder(t.separator, lineWidth: 1)
                }
                .clipShape(Circle())
                .padding(lineWidth + 4)
            }

            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(
                    AngularGradient(colors: [Brand.blue, Brand.cyan, Brand.blue], center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: Brand.blue.opacity(0.35), radius: 8)

            label()
        }
        .frame(width: size, height: size)
        .animation(.spring(response: 0.8, dampingFraction: 0.85), value: progress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progresso de hidratação")
        .accessibilityValue("\(Int(progress * 100)) por cento")
    }
}

// MARK: - Brand

/// Official mark. The white-surface variant is only used where the container
/// is genuinely white; everywhere else the transparent master adapts.
@MainActor
struct BrandLogoView: View {
    @Environment(\.colorScheme) private var scheme
    var size: CGFloat
    var whiteSurface: Bool = false

    var body: some View {
        Image(whiteSurface && scheme == .light ? "BrandLogoLight" : "BrandLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

// MARK: - Small pieces

@MainActor
struct SectionHeader: View {
    @Environment(\.colorScheme) private var scheme
    var title: String
    var subtitle: String? = nil

    var body: some View {
        let t = Theme(scheme: scheme)
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(t.primaryText)
            if let subtitle {
                Text(subtitle)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
struct StatTile: View {
    @Environment(\.colorScheme) private var scheme
    var icon: String
    var value: String
    var caption: String
    var tint: Color = Brand.blue

    var body: some View {
        let t = Theme(scheme: scheme)
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .padding(8)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(t.primaryText)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(caption)
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(t.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 16)
        .accessibilityElement(children: .combine)
    }
}

@MainActor
struct QuickAmountButton: View {
    @Environment(\.colorScheme) private var scheme
    var amount: Int
    var action: () -> Void

    var body: some View {
        let t = Theme(scheme: scheme)
        Button(action: action) {
            VStack(spacing: 4) {
                Text("+\(amount)")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(t.primaryText)
                Text("mL")
                    .font(.system(.caption2, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(t.cardElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Brand.blue.opacity(0.25), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Registrar \(amount) mililitros")
    }
}

@MainActor
struct PillBadge: View {
    var text: String
    var tint: Color = Brand.cyan

    var body: some View {
        Text(text)
            .font(.system(.caption, design: .rounded).weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(tint.opacity(0.12), in: Capsule())
    }
}

@MainActor
struct ToastView: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(.subheadline, design: .rounded).weight(.medium))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Brand.blue.opacity(0.94), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Brand.blue.opacity(0.4), radius: 16, y: 8)
            .padding(.horizontal, 24)
    }
}

// MARK: - Countdown

@MainActor
struct CountdownText: View {
    var until: Date
    var font: Font = .system(.title3, design: .rounded).weight(.semibold)
    var color: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(Fmt.duration(until.timeIntervalSince(context.date)))
                .font(font)
                .monospacedDigit()
                .foregroundStyle(color)
        }
    }
}

// MARK: - Empty state

@MainActor
struct EmptyStateView: View {
    @Environment(\.colorScheme) private var scheme
    var icon: String
    var title: String
    var message: String

    var body: some View {
        let t = Theme(scheme: scheme)
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(t.secondaryText)
            Text(title)
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(t.primaryText)
            Text(message)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(t.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 46)
    }
}
