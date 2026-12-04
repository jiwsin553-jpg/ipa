import Charts
import SwiftUI
import UIKit

struct ProgressViewScreen: View {
    @EnvironmentObject private var model: AppModel
    @State private var days = 14
    @State private var edit: BodyRecord?
    @State private var delete: BodyRecord?

    var body: some View {
        List {
            Section {
                Picker("Período", selection: $days) {
                    ForEach([7, 14, 30, 90, 365], id: \.self) { Text("\($0) dias").tag($0) }
                }.pickerStyle(.segmented)
                Button { edit = BodyRecord(date: .now) } label: { Label("Registrar evolução", systemImage: "plus.circle") }
            }
            weightChart
            comparison
            Section("Histórico de evolução") {
                if records.isEmpty {
                    EmptyPanel(title: "Sem registros neste período", detail: "Adicione pesagens, medidas ou fotos para acompanhar sua evolução.", symbol: "chart.xyaxis.line")
                }
                ForEach(records) { item in
                    Button { edit = item } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.date.formatted(date: .abbreviated, time: .omitted)).font(.headline)
                            if let weight = item.weight { Text("\(weight.display) kg") }
                            if let waist = item.waist { Text("Abdômen: \(waist.display) cm") }
                            if let fat = item.bodyFat { Text("Gordura informada: \(fat.display)%") }
                            if !item.measurements.isEmpty { Text(item.measurements) }
                            if !item.training.isEmpty { Text(item.training) }
                            if let photo = item.photo, let image = UIImage(data: photo) {
                                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 140)
                                    .accessibilityLabel("Foto de evolução")
                            }
                        }.foregroundStyle(.primary)
                    }.swipeActions { Button("Excluir", role: .destructive) { delete = item } }
                }
            }
        }
        .navigationTitle("Evolução")
        .sheet(item: $edit) { record in NavigationStack { BodyRecordEditor(record: record) } }
        .confirmationDialog("Excluir registro?", isPresented: Binding(get: { delete != nil }, set: { if !$0 { delete = nil } }), presenting: delete) { record in
            Button("Excluir", role: .destructive) { model.update { $0.progress.removeAll { $0.id == record.id } } }
        }
    }

    private var records: [BodyRecord] {
        let start = Calendar.current.date(byAdding: .day, value: 1 - days, to: Calendar.current.startOfDay(for: .now)) ?? .now
        return model.data.progress.filter { $0.date >= start }.sorted { $0.date > $1.date }
    }

    private var weightChart: some View {
        Section("Histórico de peso") {
            let cutoff = Calendar.current.date(byAdding: .day, value: 1 - days, to: Calendar.current.startOfDay(for: .now)) ?? .now
            let points = ProgressMetrics.weightPoints(model.data.progress).filter { $0.date >= cutoff }
            if !points.isEmpty {
                let low = points.map { min($0.weight, $0.average) }.min() ?? 0
                let high = points.map { max($0.weight, $0.average) }.max() ?? low
                Chart(points) { point in
                    PointMark(x: .value("Data", point.date), y: .value("Peso (kg)", point.weight))
                        .foregroundStyle(Palette.interactive)
                    LineMark(x: .value("Data", point.date), y: .value("Média (kg)", point.average))
                        .foregroundStyle(Palette.fat)
                }.chartYScale(domain: (low - 1)...(high + 1))
                    .frame(height: 185)
                    .accessibilityLabel("Peso registrado por dia e média móvel de sete dias")
                Text("Pontos: pesagens. Linha: média móvel de 7 dias.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Nenhuma pesagem no período.").foregroundStyle(.secondary)
            }
            if let delta = ProgressMetrics.weightChange(model.data.progress, ending: .now) {
                Text("Diferença entre as duas médias semanais: \(delta > 0 ? "+" : "")\(delta.display) kg. Confira a tendência antes de revisar suas metas.").font(.footnote)
            } else {
                Text("A comparação de médias usa uma janela de 14 dias e pelo menos três dias com pesagem em cada semana.").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var comparison: some View {
        let priorEnd = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
        let current = ProgressMetrics.period(model.data, days: days, ending: .now)
        let prior = ProgressMetrics.period(model.data, days: days, ending: priorEnd)
        return Section("Nutrição e comparação") {
            period("Últimos \(days) dias", current)
            period("Período anterior", prior)
            let week = ProgressMetrics.period(model.data, days: 7, ending: .now)
            if days != 7 { period("Resumo semanal", week) }
        }
    }

    private func period(_ title: String, _ period: NutritionPeriod) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline)
            Text("\(period.logDays) dias com registros").font(.subheadline)
            if let average = period.average { NutritionLine(total: average) }
            if let weight = period.averageWeight { Text("\(weight.display) kg de média").font(.footnote) }
        }.padding(.vertical, 4)
    }
}

private struct BodyRecordEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var record: BodyRecord

    var body: some View {
        Form {
            Section("Medidas") {
                DatePicker("Data", selection: $record.date, in: ...Date.now, displayedComponents: .date)
                OptionalNumberField(title: "Peso (kg)", value: $record.weight)
                OptionalNumberField(title: "Abdômen (cm)", value: $record.waist)
                OptionalNumberField(title: "Gordura informada (%)", value: $record.bodyFat)
                TextField("Outras medidas", text: $record.measurements, axis: .vertical)
                TextField("Desempenho no treino", text: $record.training, axis: .vertical)
            }
            Section("Foto de evolução") { PhotoInput(photo: $record.photo) }
            Button("Salvar registro") {
                if model.update({ $0.progress.upserting(record) }) { confirmationFeedback(); dismiss() }
            }.buttonStyle(KalAction()).disabled(!record.valid)
        }
        .navigationTitle("Registro físico")
        .toolbar { Button("Cancelar") { dismiss() } }
    }
}
