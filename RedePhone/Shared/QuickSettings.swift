import SwiftUI

struct QuickSettings: View {
    @Bindable var typing: TypingSession
    var dismiss: () -> Void
    @State private var lookback = LookbackPermission.current != nil
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            if confirming || failed {
                consent
            } else {
                settings
            }
        }
        .padding(.horizontal, 16)
        .tint(Ink.violet)
    }

    // Keyboard extensions cannot present a UIKit alert. Keep confirmation inside the board.
    private var consent: some View {
        VStack(spacing: 4) {
            Text(failed ? "änderung fehlgeschlagen" : "vorlauf einschalten?")
                .font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8).accessibilityAddTraits(.isHeader)
            let message = Text(failed ? "bitte ändere die einstellung in der rede-app." : LookbackSettings.warning)
                .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .vertical) {
                message
                ScrollView { message }
            }
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                Button(failed ? "zurück" : "abbrechen") {
                    confirming = false
                    failed = false
                }.frame(minHeight: 44).buttonStyle(.glass)
                if !failed {
                    Button("einschalten") { apply(true) }
                        .frame(minHeight: 44).buttonStyle(.glassProminent)
                }
            }.controlSize(.large).padding(.bottom, 4)
        }
    }

    private func apply(_ value: Bool) {
        confirming = false
        do {
            try LookbackPermission.set(value)
        } catch { failed = true }
        lookback = LookbackPermission.current != nil
    }

    private var settings: some View {
        Group {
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
                    if typing.options.entry == .edge || lookback {
                        LookbackSwitch(enabled: lookback, confirm: { confirming = true }, apply: apply)
                    }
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
    }
}
