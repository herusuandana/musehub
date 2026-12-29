import SwiftUI

struct ThemePicker: View {
    @AppStorage("theme") private var theme = "blue"
    @AppStorage("english") private var english = false

    private static let options: [ThemeOption] = [
        .init(name: "blue", color: .blue, english: "Blue", indonesian: "Biru"),
        .init(name: "green", color: .green, english: "Green", indonesian: "Hijau"),
        .init(name: "orange", color: .orange, english: "Orange", indonesian: "Jingga"),
        .init(name: "red", color: .red, english: "Red", indonesian: "Merah"),
        .init(name: "purple", color: .purple, english: "Purple", indonesian: "Ungu"),
        .init(name: "teal", color: .teal, english: "Teal", indonesian: "Toska")
    ]

    var body: some View {
        Picker(english ? "Accent color" : "Warna aksen", selection: Binding(
            get: { Self.option(theme).name },
            set: { theme = $0 }
        )) {
            ForEach(Self.options) { option in
                Text(english ? option.english : option.indonesian)
                    .tag(option.name)
            }
        }
    }

    static func accent(_ name: String) -> Color {
        option(name).color
    }

    private static func option(_ name: String) -> ThemeOption {
        options.first { $0.name == name.lowercased() } ?? options[0]
    }
}

private struct ThemeOption: Identifiable {
    let name: String
    let color: Color
    let english: String
    let indonesian: String

    var id: String { name }
}
