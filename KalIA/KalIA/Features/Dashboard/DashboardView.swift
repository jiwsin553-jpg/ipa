import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @State private var settings = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { clock in
            List {
                Section("Registrar por foto") {
                    PhotoInput(photo: Binding(get: { nil }, set: { photo in
                        if let photo { Task { await model.registerPhoto(photo) } }
                    }))
                    .disabled(model.analyzingPhoto)
                    if model.analyzingPhoto { ProgressView("Analisando a refeição…") }
                    if let message = model.photoMessage { Text(message).font(.subheadline) }
                }
                Section("Total estimado de hoje") {
                    let total = model.data.total(on: clock.date)
                    Text("\(total.kcal.display) kcal").font(.largeTitle.bold()).monospacedDigit()
                    LabeledContent("Proteínas", value: grams(total.protein))
                    LabeledContent("Carboidratos", value: grams(total.carbs))
                    LabeledContent("Gorduras", value: grams(total.fat))
                    LabeledContent("Fibras", value: grams(total.fiber))
                }
                if let last = model.data.meals(on: clock.date).last {
                    Section("Última refeição · " + last.date.formatted(date: .omitted, time: .shortened)) {
                        Text("\(last.total.kcal.display) kcal").font(.headline)
                        ForEach(last.entries) { entry in
                            LabeledContent(entry.food.name, value: "\(entry.amount.display) \(entry.unit)")
                            if let names = entry.recognizedFoodNames, !names.isEmpty {
                                Text(names.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Kal IA")
        .toolbar {
            Button { settings = true } label: { Label("Ajustes", systemImage: "gearshape") }
        }
        .sheet(isPresented: $settings) {
            NavigationStack {
                SettingsView().toolbar { Button("Fechar") { settings = false } }
            }
        }
    }

    private func grams(_ value: Double?) -> String {
        value.map { "\($0.display) g" } ?? "—"
    }
}
func mealDate(_ day: Date, now: Date = .now) -> Date {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
    return Calendar.current.date(bySettingHour: parts.hour ?? 12, minute: parts.minute ?? 0, second: 0, of: day) ?? day
}
