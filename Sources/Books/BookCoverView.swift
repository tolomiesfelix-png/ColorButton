import SwiftUI

/// Генерируемая обложка: цветной прямоугольник (цвет зависит от названия) и название белым текстом.
struct BookCoverView: View {
    private let title: String
    private let size: CGFloat

    /// size — ширина обложки; высота в 1,45 раза больше.
    init(title: String, size: CGFloat) {
        self.title = title
        self.size = size
    }

    private static let colors: [Color] = [
        Color(red: 0.26, green: 0.32, blue: 0.70),  // индиго
        Color(red: 0.12, green: 0.44, blue: 0.40),  // морская волна
        Color(red: 0.55, green: 0.19, blue: 0.25),  // вишня
        Color(red: 0.18, green: 0.42, blue: 0.22),  // зелёный
        Color(red: 0.62, green: 0.36, blue: 0.10),  // охра
        Color(red: 0.36, green: 0.24, blue: 0.56),  // фиолетовый
        Color(red: 0.13, green: 0.36, blue: 0.58),  // синий
        Color(red: 0.42, green: 0.30, blue: 0.24),  // коричневый
        Color(red: 0.28, green: 0.33, blue: 0.40),  // графит
        Color(red: 0.70, green: 0.30, blue: 0.20),  // терракота
    ]

    /// Цвет по названию. Хэш считается по символам сам (не `hashValue` — он меняется между запусками).
    static func color(for text: String) -> Color {
        let key = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        var h: UInt32 = 5381
        for u in key.unicodeScalars {
            h = (h &* 33) &+ u.value
        }
        return colors[Int(h % UInt32(colors.count))]
    }

    private var initial: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        let base = BookCoverView.color(for: title)
        let shape = RoundedRectangle(cornerRadius: max(3, size * 0.06), style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(
                LinearGradient(colors: [base, base.opacity(0.82)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            // Корешок
            Rectangle()
                .fill(Color.black.opacity(0.18))
                .frame(width: max(2, size * 0.05))
            if size >= 56 {
                Text(title)
                    .font(.system(size: size * 0.13, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .lineLimit(6)
                    .minimumScaleFactor(0.5)
                    .padding(.top, size * 0.12)
                    .padding(.leading, size * 0.13)
                    .padding(.trailing, size * 0.08)
            } else {
                Text(initial)
                    .font(.system(size: size * 0.45, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: size, height: size * 1.45)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.15), radius: 2, x: 0, y: 1)
        .accessibilityHidden(true)
    }
}
