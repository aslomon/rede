import SwiftUI

struct QuickSettings: View {
    @Bindable var typing: TypingSession
    var dismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("tastatur").font(.headline)
                Spacer()
                Button(action: dismiss) {
                    Image(systemName: "checkmark").frame(width: 44, height: 44)
                }.accessibilityLabel("fertig")
            }
            ScrollView {
                VStack(spacing: 10) {
                    EntryPicker(entry: $typing.options.entry)
                    if typing.options.entry == .edge {
                        DictationStartPicker(selection: $typing.options.dictationStart)
                    }
                    Text(typing.options.entryHint).font(.footnote).foregroundStyle(.secondary)
                    Picker("größe", selection: $typing.options.size) {
                        ForEach(KeySize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    Toggle("breitere tasten", isOn: $typing.options.compactAlphabet)
                    Toggle("größere buchstaben", isOn: $typing.options.largerLetters)
                    Toggle("zahlenreihe", isOn: $typing.options.numberRow)
                    Toggle("tastenvorschau", isOn: $typing.options.previews)
                    Toggle("tipphilfe", isOn: $typing.options.smartKeys)
                    Toggle("korrektur bei leerzeichen", isOn: $typing.options.autoCorrect)
                    Toggle("wortvorschläge", isOn: $typing.options.suggestions)
                    Toggle("haptik", isOn: $typing.options.feedback)
                }.padding(.bottom, 10)
            }
        }
        .padding(.horizontal, 16)
        .tint(Ink.violet)
    }
}
