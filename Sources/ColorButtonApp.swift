import SwiftUI

@main
struct ColorButtonApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    private let colors: [Color] = [.blue, .red, .green, .orange, .purple, .pink, .teal, .indigo]
    @State private var index = 0

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            Button {
                withAnimation(.spring(duration: 0.35)) {
                    index = (index + 1) % colors.count
                }
            } label: {
                Text("Нажми")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 200, height: 200)
                    .background(colors[index], in: Circle())
                    .shadow(color: colors[index].opacity(0.4), radius: 20, y: 8)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact, trigger: index)
        }
    }
}
