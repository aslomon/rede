import SwiftUI

struct WritingStyleSection: View {
    @Bindable var library: WritingLibrary

    var body: some View {
        Section {
            Toggle("meinen schreibstil nutzen", isOn: learning)
            if learning.wrappedValue {
                Picker("ton", selection: tone) {
                    ForEach(RhythmGuide.Tone.allCases, id: \.self) { value in
                        Text(value.rawValue).tag(value)
                    }
                }
                Label(status, systemImage: library.learningCount >= 3 ? "checkmark.circle" : "text.alignleft")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("schreibstil")
        } footer: {
            Text("""
                rede lernt aus gespeicherten texten auf diesem iPhone. nur merkmale wie satzbau, absätze und \
                ton gehen an die tastatur und bei aktivem OpenAI auch an OpenAI. ein geändertes diktat kannst \
                du mit dem original vergleichen. deine aktuelle anweisung hat vorrang.
                """)
        }
        Section {
            Toggle("eigene stilvorgabe", isOn: $library.preferences.useStyle)
            if library.preferences.useStyle {
                TextField("z. B. kurz, persönlich, immer per du", text: $library.preferences.style, axis: .vertical)
                    .lineLimit(2...6)
            }
        } footer: {
            Text("gilt beim umschreiben in der app. bei aktivem OpenAI wird diese vorgabe mitgesendet.")
        }
    }

    private var status: String {
        let count = library.learningCount
        if count >= 3 { return "aus \(count) texten abgeleitet" }
        return "\(count) von 3 texten · sichere verschiedene texte mit je mindestens fünf wörtern."
    }

    private var learning: Binding<Bool> {
        Binding(get: { library.preferences.learnStyle == true }, set: { library.preferences.learnStyle = $0 })
    }

    private var tone: Binding<RhythmGuide.Tone> {
        Binding(get: { library.preferences.preferredTone ?? .natural }, set: { library.preferences.preferredTone = $0 })
    }
}
