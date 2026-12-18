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
                Text(studio.mode == .custom ? "eigener" : studio.mode.rawValue.lowercased())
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
                Label("mikrofon aktiv", systemImage: "waveform")
                Text(voice.status.expires, style: .timer).monospacedDigit()
                Spacer()
                Button("stoppen") { voice.stop() }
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

struct RecordingMeter: View {
    let voice: Dictation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "mic.fill").foregroundStyle(Ink.lime)
                Text(voice.recordingSince, style: .timer)
                    .monospacedDigit().fixedSize()
            }.font(.headline)
            if !reduceMotion {
                Canvas { context, size in
                    let stride = size.width / 38
                    for (index, level) in voice.levels.reversed().enumerated() {
                        let height = max(4, level * size.height)
                        let bar = CGRect(x: size.width - CGFloat(index + 1) * stride,
                                         y: (size.height - height) / 2, width: stride * 0.6, height: height)
                        context.fill(Path(roundedRect: bar, cornerRadius: 4), with: .color(Ink.lime))
                    }
                }.frame(height: 62).accessibilityHidden(true)
            }
            Text(voice.partial.isEmpty ? "ich höre zu …" : voice.partial)
                .font(.title3).lineLimit(4).truncationMode(.head)
                .multilineTextAlignment(.center)
        }
        .padding(22).foregroundStyle(.white)
        .frame(maxWidth: 520)
        .background(Ink.dark, in: .rect(cornerRadius: 34))
        .padding(.horizontal, 18)
    }
}
