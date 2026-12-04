import SwiftUI

struct ShoppingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var edited: ShoppingItem?
    @State private var amount = ""

    var body: some View {
        List {
            if model.data.shopping.isEmpty {
                EmptyPanel(title: "Lista vazia", detail: "Salve um planejamento para reunir os ingredientes.", symbol: "cart")
            }
            ForEach(model.data.shopping) { item in
                HStack(spacing: 12) {
                    Button {
                        var changed = item
                        changed.checked.toggle()
                        model.update { $0.shopping.upserting(changed) }
                    } label: {
                        Image(systemName: item.checked ? "checkmark.circle.fill" : "circle")
                            .font(.title2).frame(minWidth: 44, minHeight: 44)
                    }.buttonStyle(.borderless).accessibilityLabel(item.checked ? "Desmarcar \(item.name)" : "Marcar \(item.name) como comprado")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).strikethrough(item.checked)
                        Text("\(item.amount.display) \(item.basis.rawValue)").font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        amount = String(item.amount)
                        edited = item
                    } label: { Image(systemName: "pencil").frame(minWidth: 44, minHeight: 44) }
                        .buttonStyle(.borderless).accessibilityLabel("Editar quantidade de \(item.name)")
                }
            }
        }
        .navigationTitle("Lista de compras")
        .alert("Ajustar quantidade", isPresented: Binding(get: { edited != nil }, set: { if !$0 { edited = nil } }), presenting: edited) { item in
            TextField(item.basis.rawValue, text: $amount).keyboardType(.decimalPad)
            Button("Salvar") {
                guard let quantity = amount.decimalNumber, (0...100_000).contains(quantity) else {
                    model.errorMessage = "Informe uma quantidade válida."
                    return
                }
                var changed = item
                changed.amount = quantity
                model.update { $0.shopping.upserting(changed) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { Text($0.name) }
    }
}
