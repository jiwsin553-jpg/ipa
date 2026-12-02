import SwiftUI

@MainActor
struct CustomAmountSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""
    @State private var date: Date = Date()
    @State private var showsDateEditor = false
    @FocusState private var focused: Bool

    private var amount: Int { Int(text) ?? 0 }

    var body: some View {
        let t = Theme(scheme: scheme)
        VStack(spacing: 18) {
            Capsule().fill(t.separator).frame(width: 40, height: 4).padding(.top, 8)

            Text("Quantidade personalizada")
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(t.primaryText)

            HStack(spacing: 6) {
                TextField("0", text: $text)
                    .keyboardType(.numberPad)
                    .focused($focused)
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(t.primaryText)
                    .frame(maxWidth: 180)
                Text("mL")
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .foregroundStyle(t.secondaryText)
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(t.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            HStack(spacing: 8) {
                ForEach([150, 300, 400, 750], id: \.self) { value in
                    Button {
                        Haptics.selection(model.settings.hapticsEnabled)
                        text = "\(value)"
                    } label: {
                        Text("\(value)")
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundStyle(t.primaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(t.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                }
            }

            Button {
                withAnimation { showsDateEditor.toggle() }
            } label: {
                HStack {
                    Image(systemName: "clock")
                    Text("Registrar às \(Fmt.time(date))")
                    Spacer()
                    Image(systemName: showsDateEditor ? "chevron.up" : "chevron.down")
                }
                .font(.system(.footnote, design: .rounded).weight(.medium))
                .foregroundStyle(t.secondaryText)
            }

            if showsDateEditor {
                DatePicker("Horário", selection: $date, displayedComponents: [.hourAndMinute])
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxHeight: 110)
            }

            Spacer(minLength: 0)

            Button {
                guard amount > 0 else { return }
                withAnimation {
                    model.log(amountMl: amount, source: "custom", date: date)
                }
                dismiss()
            } label: {
                Text("Registrar \(amount > 0 ? "\(amount) mL" : "")")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(amount <= 0)
            .opacity(amount > 0 ? 1 : 0.5)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 24)
        .background(Theme(scheme: scheme).background.ignoresSafeArea())
        .onAppear { focused = true }
    }
}

// MARK: - Entries list

@MainActor
struct EntryListView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var editing: WaterEntry?

    var body: some View {
        let t = Theme(scheme: scheme)
        NavigationStack {
            ZStack {
                t.background.ignoresSafeArea()
                if model.entries.isEmpty {
                    EmptyStateView(icon: "drop", title: "Nenhum registro hoje",
                                   message: "Use os atalhos do painel para registrar sua hidratação.")
                } else {
                    List {
                        Section {
                            ForEach(model.entries, id: \.objectID) { entry in
                                Button {
                                    editing = entry
                                } label: {
                                    HStack(spacing: 14) {
                                        ZStack {
                                            Circle().fill(Brand.blue.opacity(0.12)).frame(width: 40, height: 40)
                                            Image(systemName: "drop.fill")
                                                .font(.system(size: 15))
                                                .foregroundStyle(Brand.blue)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(Fmt.volume(Int(entry.amountMl)))
                                                .font(.system(.body, design: .rounded).weight(.semibold))
                                                .foregroundStyle(t.primaryText)
                                            Text("\(Fmt.time(entry.date)) · \(sourceLabel(entry.source))")
                                                .font(.system(.caption, design: .rounded))
                                                .foregroundStyle(t.secondaryText)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(t.secondaryText)
                                    }
                                }
                                .listRowBackground(t.card)
                            }
                            .onDelete { indexSet in
                                let snapshot = model.entries
                                for index in indexSet where snapshot.indices.contains(index) {
                                    model.delete(snapshot[index])
                                }
                            }
                        } header: {
                            Text("Hoje · \(Fmt.volume(model.consumedToday))")
                        } footer: {
                            Text("Deslize para excluir. Toque para editar valor e horário.")
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Registros de hoje")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Desfazer") {
                        withAnimation { model.undoLast() }
                    }
                    .disabled(model.entries.isEmpty)
                }
            }
            .sheet(item: $editing) { entry in
                EditEntrySheet(entry: entry) { amount, date in
                    model.update(entry: entry, amountMl: amount, date: date)
                    editing = nil
                }
                .presentationDetents([.height(360)])
            }
        }
    }

    private func sourceLabel(_ source: String) -> String {
        switch source {
        case "bottle": return "Minha garrafa"
        case "custom": return "Personalizado"
        case "step": return "Etapa"
        case "rest": return "Intervalo"
        default: return "Registro rápido"
        }
    }
}

@MainActor
struct EditEntrySheet: View {
    @Environment(\.colorScheme) private var scheme
    var entry: WaterEntry
    var onSave: (Int, Date) -> Void

    @State private var amount: String
    @State private var date: Date

    init(entry: WaterEntry, onSave: @escaping (Int, Date) -> Void) {
        self.entry = entry
        self.onSave = onSave
        _amount = State(initialValue: "\(entry.amountMl)")
        _date = State(initialValue: entry.date)
    }

    var body: some View {
        let t = Theme(scheme: scheme)
        NavigationStack {
            Form {
                Section("Volume") {
                    HStack {
                        TextField("mL", text: $amount)
                            .keyboardType(.numberPad)
                        Text("mL").foregroundStyle(t.secondaryText)
                    }
                }
                Section("Horário") {
                    DatePicker("Registrado às", selection: $date, displayedComponents: [.hourAndMinute])
                }
                Section {
                    Text("A edição reorganiza apenas as próximas etapas. O histórico anterior não é apagado.")
                        .font(.footnote)
                        .foregroundStyle(t.secondaryText)
                }
            }
            .navigationTitle("Editar registro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        if let value = Int(amount), value > 0 {
                            onSave(value, date)
                        }
                    }
                }
            }
        }
    }
}
