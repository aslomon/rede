import SwiftUI

struct ModePicker: View {
    let studio: Studio

    var body: some View {
        Menu {
            Picker("modus", selection: Bindable(studio).mode) {
                ForEach(WritingMode.allCases) { mode in
                    Label(mode.rawValue, systemImage: mode.symbol).tag(mode)
                }
            }
        } label: {
            HStack(spacing: 5) {
                if studio.library.cloudID != nil { Image(systemName: "cloud.fill").foregroundStyle(Ink.violet) }
                Text(studio.mode.title)
                Image(systemName: "chevron.up.chevron.down").font(.caption.bold())
            }
            .font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(.primary)
            .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }.accessibilityLabel("modus, " + studio.mode.rawValue)
    }
}

struct VoiceBar: View {
    let studio: Studio
    private var voice: Dictation { studio.dictation }
    private var pad: WritingPad { studio.pad }

    var body: some View {
        HStack(spacing: 10) {
            if voice.armed {
                Label(voice.recording ? "diktat" : "tastatur-mikrofon", systemImage: "waveform")
                if voice.recording {
                    Text(voice.recordingSince, style: .timer).monospacedDigit()
                } else if voice.status.expires > Date() {
                    Text(voice.status.expires, style: .timer).monospacedDigit()
                }
                Spacer()
                Button("stoppen") { voice.interrupt() }
            } else if voice.recording || voice.phase == .preparing {
                Label(voice.recording ? "aufnahme läuft" : "mikrofon startet …", systemImage: "waveform")
                Spacer()
                Button(voice.recording ? "stoppen" : "abbrechen") {
                    if voice.recording { voice.finish() } else { voice.stop() }
                }
            } else if !studio.deferredText.isEmpty {
                Button("diktat ansehen", systemImage: "text.bubble") { pad.showBoard() }
            } else if studio.working {
                ProgressView()
                Text("umschreiben …")
                Spacer()
                Button("abbrechen") { studio.cancelRewrite() }
            } else if voice.phase == .importing {
                ProgressView()
                Text("audio wird erkannt …")
                Spacer()
                Button("abbrechen") { voice.stop() }
            } else {
                ModePicker(studio: studio)
                Spacer()
                Button { pad.showBoard() } label: {
                    Label("eingabe", systemImage: "rectangle.split.2x1").frame(minHeight: 44)
                }
            }
        }.font(.subheadline.weight(.medium))
            .frame(minHeight: 44)
            .padding(.horizontal, 16)
            .glassEffect()
            .padding(.horizontal, 14)
    }
}
