import SwiftUI
import Charts

@MainActor
struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var range: ChartRange = .week
    @State private var allEntries: [WaterEntry] = []
    @State private var selectedDay: DayRecord?

    enum ChartRange: String, CaseIterable, Identifiable {
        case week, month
        var id: String { rawValue }
        var label: String { self == .week ? "7 dias" : "30 dias" }
        var days: Int { self == .week ? 7 : 30 }
    }

    var body: some View {
        let t = Theme(scheme: scheme)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    summary(t)
                    weekReviewCard(t)
                    chartCard(t)
                    calendarCard(t)
                    comparisonCard(t)
                    hourCard(t)
                    recentList(t)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 110)
                .padding(.top, 6)
            }
            .screenBackground(t)
            .navigationTitle("Histórico")
            .onAppear { allEntries = model.allEntries() }
            .sheet(item: $selectedDay) { record in
                DayDetailSheet(record: record)
                    .environmentObject(model)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: Data

    private var lastDays: [DayRecord] {
        Array(Array(model.history.prefix(range.days)).reversed())
    }

    private var average: Int {
        guard !lastDays.isEmpty else { return 0 }
        return lastDays.reduce(0) { $0 + Int($1.consumedMl) } / lastDays.count
    }

    private var totalLiters: Double {
        Double(model.history.reduce(0) { $0 + Int($1.consumedMl) }) / 1000
    }

    private var completionRate: Int {
        let records = model.history.filter { $0.targetMl > 0 }
        guard !records.isEmpty else { return 0 }
        let done = records.filter { $0.completed }.count
        return Int(Double(done) / Double(records.count) * 100)
    }

    private var trainingAverage: Int {
        let items = model.history.filter { $0.wasTrainingDay }
        guard !items.isEmpty else { return 0 }
        return items.reduce(0) { $0 + Int($1.consumedMl) } / items.count
    }

    private var restAverage: Int {
        let items = model.history.filter { !$0.wasTrainingDay }
        guard !items.isEmpty else { return 0 }
        return items.reduce(0) { $0 + Int($1.consumedMl) } / items.count
    }

    // MARK: Summary

    private func summary(_ t: Theme) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                StatTile(icon: "drop.fill", value: String(format: "%.1f L", totalLiters), caption: "Total registrado")
                StatTile(icon: "chart.line.uptrend.xyaxis", value: Fmt.volume(average), caption: "Média diária", tint: Brand.cyan)
            }
            HStack(spacing: 12) {
                StatTile(icon: "target", value: "\(completionRate)%", caption: "Metas concluídas", tint: Brand.cyan)
                StatTile(icon: "flame.fill", value: "\(model.currentStreak) dias", caption: "Sequência atual", tint: .orange)
            }
        }
    }

    // MARK: Week in review

    private func weekReviewCard(_ t: Theme) -> some View {
        let review = model.weekReview
        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Semana em revista", subtitle: "Últimos 7 dias")
            if !review.hasData {
                Text("Ainda não há registros suficientes. Sua semana aparece aqui conforme você registra.")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            } else {
                HStack(spacing: 12) {
                    reviewTile(t, title: "Média", value: Fmt.volume(review.averageMl), tint: Brand.cyan)
                    reviewTile(t, title: "Metas", value: "\(review.completedDays)/7", tint: Brand.blue)
                    reviewTile(t, title: "Total", value: Fmt.volume(review.totalMl), tint: Brand.violet)
                }
                HStack(spacing: 8) {
                    Image(systemName: review.trendMl >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(review.trendMl >= 0 ? Brand.cyan : .orange)
                    Text(review.trendMl == 0
                         ? "Mesmo ritmo da semana anterior."
                         : "\(review.trendMl > 0 ? "Mais" : "Menos") \(Fmt.volume(abs(review.trendMl))) por dia que na semana anterior.")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                }
                if let best = review.bestDay {
                    Text("Melhor dia: \(Fmt.longDate.string(from: best.day).capitalized(with: Locale(identifier: "pt_BR"))) · \(Fmt.volume(Int(best.consumedMl)))")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                }
            }
        }
        .cardStyle()
    }

    private func reviewTile(_ t: Theme, title: String, value: String, tint: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundStyle(t.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(t.cardElevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Chart

    private func chartCard(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionHeader(title: "Consumo", subtitle: "Volume diário e meta")
                Picker("", selection: $range) {
                    ForEach(ChartRange.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
            }

            if lastDays.isEmpty {
                EmptyStateView(icon: "chart.bar", title: "Sem dados ainda",
                               message: "Seus registros aparecem aqui depois do primeiro dia de uso.")
            } else {
                Chart {
                    ForEach(lastDays, id: \.objectID) { record in
                        BarMark(
                            x: .value("Dia", record.day, unit: .day),
                            y: .value("mL", Int(record.consumedMl))
                        )
                        .foregroundStyle(Brand.blue.gradient)
                        .cornerRadius(5)

                        LineMark(
                            x: .value("Dia", record.day, unit: .day),
                            y: .value("Meta", Int(record.targetMl))
                        )
                        .foregroundStyle(Brand.cyan)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(t.separator)
                        AxisValueLabel {
                            if let ml = value.as(Int.self) {
                                Text(Fmt.shortVolume(ml))
                                    .font(.system(.caption2, design: .rounded))
                                    .foregroundStyle(t.secondaryText)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: range == .week ? 1 : 5)) { value in
                        AxisValueLabel {
                            if let date = value.as(Date.self) {
                                Text(date.formatted(.dateTime.day().month(.twoDigits)))
                                    .font(.system(.caption2, design: .rounded))
                                    .foregroundStyle(t.secondaryText)
                            }
                        }
                    }
                }
                .frame(height: 200)
            }
        }
        .cardStyle()
    }

    // MARK: Calendar heatmap

    private func calendarCard(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Calendário de hidratação", subtitle: "Intensidade por conclusão da meta")

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(Array(["D", "S", "T", "Q", "Q", "S", "S"].enumerated()), id: \.offset) { _, day in
                    Text(day)
                        .font(.system(.caption2, design: .rounded).weight(.bold))
                        .foregroundStyle(t.secondaryText)
                }
                ForEach(Array(calendarDays().indices), id: \.self) { index in
                    let item = calendarDays()[index]
                    if let date = item {
                        let record = record(for: date)
                        let ratio = record.map { Double($0.consumedMl) / Double(max($0.targetMl, 1)) } ?? 0
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(color(for: ratio, hasRecord: record != nil))
                            .frame(height: 34)
                            .overlay(
                                Text("\(Calendar.current.component(.day, from: date))")
                                    .font(.system(.caption2, design: .rounded).weight(.medium))
                                    .foregroundStyle(ratio > 0.6 ? .white : t.secondaryText)
                            )
                            .onTapGesture {
                                if let record { selectedDay = record }
                            }
                    } else {
                        Color.clear.frame(height: 34)
                    }
                }
            }

            HStack(spacing: 6) {
                Text("Menos").font(.system(.caption2, design: .rounded)).foregroundStyle(t.secondaryText)
                ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { ratio in
                    RoundedRectangle(cornerRadius: 3).fill(color(for: ratio, hasRecord: true)).frame(width: 18, height: 10)
                }
                Text("Meta").font(.system(.caption2, design: .rounded)).foregroundStyle(t.secondaryText)
                Spacer()
            }
        }
        .cardStyle()
    }

    private func color(for ratio: Double, hasRecord: Bool) -> Color {
        guard hasRecord else { return Brand.blue.opacity(0.07) }
        if ratio >= 0.99 { return Brand.cyan }
        if ratio >= 0.8 { return Brand.blue }
        if ratio >= 0.5 { return Brand.blue.opacity(0.65) }
        if ratio > 0 { return Brand.blue.opacity(0.35) }
        return Brand.blue.opacity(0.15)
    }

    private func record(for date: Date) -> DayRecord? {
        model.history.first { Calendar.current.isDate($0.day, inSameDayAs: date) }
    }

    /// Leading nils + every day of the current month.
    private func calendarDays() -> [Date?] {
        let calendar = Calendar.current
        let now = Date()
        guard let interval = calendar.dateInterval(of: .month, for: now),
              let days = calendar.range(of: .day, in: .month, for: now) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: interval.start) - 1
        var result: [Date?] = Array(repeating: nil, count: firstWeekday)
        for day in days {
            result.append(calendar.date(byAdding: .day, value: day - 1, to: interval.start))
        }
        return result
    }

    // MARK: Comparison

    private func comparisonCard(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Treino × descanso", subtitle: "Média de consumo por tipo de dia")
            HStack(spacing: 12) {
                comparisonTile(t, title: "Treino", value: trainingAverage, tint: Brand.blue, icon: "dumbbell.fill")
                comparisonTile(t, title: "Descanso", value: restAverage, tint: Brand.cyan, icon: "bed.double.fill")
            }
        }
        .cardStyle()
    }

    private func comparisonTile(_ t: Theme, title: String, value: Int, tint: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon).foregroundStyle(tint)
                Text(title)
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.secondaryText)
            }
            Text(Fmt.volume(value))
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(t.primaryText)
            GeometryReader { geo in
                Capsule().fill(tint.opacity(0.18))
                    .overlay(alignment: .leading) {
                        Capsule().fill(tint)
                            .frame(width: geo.size.width * min(1, Double(value) / 6000))
                    }
            }
            .frame(height: 6)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(t.cardElevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Hours

    private func hourCard(_ t: Theme) -> some View {
        let histogram = hourHistogram()
        let maxValue = histogram.values.max() ?? 0
        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Horários de maior consumo", subtitle: "Distribuição por hora do dia")
            if maxValue == 0 {
                Text("Registros insuficientes para identificar padrões.")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            } else {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<24, id: \.self) { hour in
                        let value = histogram[hour] ?? 0
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(value == maxValue ? Brand.cyan : Brand.blue.opacity(0.55))
                                .frame(height: max(4, 80 * Double(value) / Double(maxValue)))
                            if hour % 6 == 0 {
                                Text("\(hour)")
                                    .font(.system(size: 8, design: .rounded))
                                    .foregroundStyle(t.secondaryText)
                            } else {
                                Text(" ").font(.system(size: 8))
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 100, alignment: .bottom)
            }
        }
        .cardStyle()
    }

    private func hourHistogram() -> [Int: Int] {
        var result: [Int: Int] = [:]
        for entry in allEntries {
            let hour = Calendar.current.component(.hour, from: entry.date)
            result[hour, default: 0] += Int(entry.amountMl)
        }
        return result
    }

    // MARK: Recent

    private func recentList(_ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Histórico diário")
            if model.history.isEmpty {
                Text("Nenhum dia registrado ainda.")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(t.secondaryText)
            } else {
                ForEach(model.history.prefix(14), id: \.objectID) { record in
                    Button {
                        selectedDay = record
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(record.completed ? Brand.cyan.opacity(0.18) : t.cardElevated)
                                    .frame(width: 36, height: 36)
                                Image(systemName: record.completed ? "checkmark" : "drop")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(record.completed ? Brand.cyan : t.secondaryText)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Fmt.longDate.string(from: record.day).capitalized(with: Locale(identifier: "pt_BR")))
                                    .font(.system(.subheadline, design: .rounded).weight(.medium))
                                    .foregroundStyle(t.primaryText)
                                Text("\(Fmt.volume(Int(record.consumedMl))) de \(Fmt.volume(Int(record.targetMl)))")
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundStyle(t.secondaryText)
                            }
                            Spacer()
                            Text("\(Int(Double(record.consumedMl) / Double(max(record.targetMl, 1)) * 100))%")
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .foregroundStyle(record.completed ? Brand.cyan : t.secondaryText)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(PressableStyle())
                    if record.objectID != model.history.prefix(14).last?.objectID {
                        Divider().background(t.separator)
                    }
                }
            }
        }
        .cardStyle()
    }
}

// MARK: - Day detail

@MainActor
struct DayDetailSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    var record: DayRecord

    var body: some View {
        let t = Theme(scheme: scheme)
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ProgressRing(
                        progress: Double(record.consumedMl) / Double(max(record.targetMl, 1)),
                        size: 180, lineWidth: 14
                    ) {
                        AnyView(
                            VStack(spacing: 2) {
                                Text("\(Int(Double(record.consumedMl) / Double(max(record.targetMl, 1)) * 100))%")
                                    .font(.system(size: 34, weight: .bold, design: .rounded))
                                    .foregroundStyle(t.primaryText)
                                Text(Fmt.volume(Int(record.consumedMl)))
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundStyle(t.secondaryText)
                            }
                        )
                    }
                    .padding(.top, 8)

                    VStack(spacing: 12) {
                        detailRow(t, title: "Data", value: Fmt.longDate.string(from: record.day).capitalized(with: Locale(identifier: "pt_BR")))
                        detailRow(t, title: "Meta", value: Fmt.volume(Int(record.targetMl)))
                        detailRow(t, title: "Consumido", value: Fmt.volume(Int(record.consumedMl)))
                        detailRow(t, title: "Tipo de dia", value: record.wasTrainingDay ? "Treino" : "Descanso")
                        if let wake = record.wakeDate {
                            detailRow(t, title: "Acordou", value: Fmt.time(wake))
                        }
                        detailRow(t, title: "Meta concluída", value: record.completed ? "Sim" : "Parcial")
                    }
                    .cardStyle()

                    Text("Metas não concluídas não geram penalidades. O acompanhamento serve para ajustar o ritmo, não para cobrar.")
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
            }
            .screenBackground(t)
            .navigationTitle("Resumo do dia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fechar") { dismiss() }
                }
            }
        }
    }

    private func detailRow(_ t: Theme, title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(t.secondaryText)
            Spacer()
            Text(value)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(t.primaryText)
        }
    }
}
