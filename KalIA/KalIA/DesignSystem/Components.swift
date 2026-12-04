import SwiftUI
import UIKit

enum Palette {
    static let lime = Color(red: 184 / 255, green: 245 / 255, blue: 106 / 255)
    static let ink = Color(red: 16 / 255, green: 19 / 255, blue: 16 / 255)
    static let carbs = Color(red: 1, green: 184 / 255, blue: 107 / 255)
    static let fat = Color(red: 169 / 255, green: 163 / 255, blue: 245 / 255)
    static let fiber = Color(red: 108 / 255, green: 205 / 255, blue: 206 / 255)
    static let alert = Color(red: 1, green: 100 / 255, blue: 100 / 255)
    static let interactive = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 184 / 255, green: 245 / 255, blue: 106 / 255, alpha: 1)
            : UIColor(red: 57 / 255, green: 100 / 255, blue: 23 / 255, alpha: 1)
    })
    static let background = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 16 / 255, green: 19 / 255, blue: 16 / 255, alpha: 1)
            : UIColor(red: 243 / 255, green: 246 / 255, blue: 239 / 255, alpha: 1)
    })
    static let card = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 28 / 255, green: 34 / 255, blue: 30 / 255, alpha: 1)
            : .white
    })
}

struct KalCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content.frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 24))
            .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(.primary.opacity(0.07)) }
    }
}

struct KalAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).frame(maxWidth: .infinity).padding(14)
            .foregroundStyle(Palette.ink)
            .background(Palette.lime.opacity(configuration.isPressed ? 0.78 : 1), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct EmptyPanel: View {
    var title: String
    var detail: String
    var symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Palette.interactive).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
    }
}

struct NutritionLine: View {
    let total: Nutrients
    var body: some View {
        Text("\(total.kcal.display) kcal · P \(label(total.protein)) · C \(label(total.carbs)) · G \(label(total.fat))")
            .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            .accessibilityLabel("\(total.kcal.display) quilocalorias, proteínas \(label(total.protein)), carboidratos \(label(total.carbs)), gorduras \(label(total.fat))")
    }

    private func label(_ value: Double?) -> String { value.map { "\($0.display) g" } ?? "—" }
}

struct DecimalField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        HStack {
            Text(title)
            TextField(title, text: $text).labelsHidden()
                .multilineTextAlignment(.trailing).keyboardType(.decimalPad)
        }
    }
}

struct OptionalNumberField: View {
    let title: String
    @Binding var value: Double?

    var body: some View {
        TextField(title, value: $value, format: .number.locale(Locale(identifier: "pt_BR")))
            .keyboardType(.decimalPad)
    }
}

struct TimeField: View {
    var title: String
    @Binding var minute: Int

    var body: some View {
        DatePicker(title, selection: Binding(get: {
            MealPlanner.dateAt(minute, from: .now) ?? .now
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }), displayedComponents: .hourAndMinute)
    }
}

func confirmationFeedback() {
    UINotificationFeedbackGenerator().notificationOccurred(.success)
}
