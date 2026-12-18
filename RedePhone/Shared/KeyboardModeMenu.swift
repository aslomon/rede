import SwiftUI

struct ModeControl: View {
    let typing: TypingSession
    var compact = false

    var body: some View {
        let mode = typing.options.mode
        Button { typing.showingModes = true } label: {
            HStack(spacing: 5) {
                if typing.cloudID != nil {
                    Image(systemName: "cloud.fill").foregroundStyle(Ink.violet)
                    if !compact { Text("OpenAI").foregroundStyle(.secondary) }
                } else if !compact { Text("modus").foregroundStyle(.secondary) }
                Text(mode == .automatic && !compact ? "automatisch" : mode.title)
                    .fontWeight(.semibold)
                if typing.options.variants && !compact {
                    Image(systemName: "square.on.square")
                }
                Image(systemName: "chevron.down").font(.caption2.bold())
            }
            .font(.subheadline)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, compact ? 4 : 12)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel((typing.cloudID == nil ? "lokal, " : "OpenAI, ") + "diktiermodus, " + mode.rawValue)
        .accessibilityHint("modus und varianten auswählen")
    }
}

struct KeyboardModeMenu: View {
    @Bindable var typing: TypingSession

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 12) {
                if typing.cloudID != nil, !typing.voiceActive {
                    Button("lokal", systemImage: "icloud.slash", action: typing.useLocal)
                        .accessibilityHint("OpenAI für app und tastatur ausschalten")
                        .frame(minHeight: 44).fixedSize()
                }
                if typing.cloudID != nil && !typing.voiceActive { Spacer(minLength: 0) }
                Text(typing.cloudID == nil ? "zwei varianten" : "2 varianten")
                    .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                if typing.cloudID == nil || typing.voiceActive { Spacer(minLength: 0) }
                Toggle("zwei varianten", isOn: $typing.options.variants)
                    .labelsHidden().fixedSize()
                    .sensoryFeedback(.selection, trigger: typing.options.variants) { _, _ in typing.options.feedback }
                    .accessibilityHint("bei umformulierungen bis zu zwei verschiedene vorschläge zeigen")
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                        .background(.quaternary, in: Circle())
                        .frame(width: 48, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("modi schließen")
            }
            HStack(spacing: 7) {
                ForEach([WritingMode.automatic, .dictation, .english]) { modeButton($0) }
            }
            HStack(spacing: 7) {
                ForEach([WritingMode.mail, .prompt, .social, .custom]) { modeButton($0) }
            }.padding(.top, 4)
        }
        .padding(.horizontal, 15)
        .frame(maxWidth: 570)
        .tint(Ink.violet)
        .accessibilityAction(.escape, close)
    }

    private func close() {
        typing.showingModes = false
    }

    private func modeButton(_ mode: WritingMode) -> some View {
        let selected = typing.options.mode == mode
        return Button {
            typing.options.mode = mode
            close()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: mode.symbol).font(.body.weight(.medium))
                Text(mode == .automatic ? "automatisch" : mode.title)
                    .font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.76)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(selected ? .white : Color.primary)
            .glassEffect(.regular.tint(selected ? Ink.violet : nil).interactive(), in: .rect(cornerRadius: 18))
        }
        .accessibilityLabel(mode.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

@MainActor @Observable
final class SpeechPreview {
    var values: [SpeechVersion: String] = [:]
    var selected = SpeechVersion.first
    var mode = WritingMode.dictation

    var text: String { values[selected] ?? "" }

    func show(_ state: VoiceStatus) {
        mode = state.mode
        selected = .first
        values = [.first: state.text]
        values[.second] = state.alternate
        values[.original] = state.original
    }
}

struct DictationOffer: View {
    let text: String
    let message: String
    let preview: SpeechPreview?
    let dismiss: (() -> Void)?
    let accept: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            if let preview, preview.values.count > 1 {
                HStack(spacing: 8) {
                    Text(preview.mode.rawValue).font(.subheadline.bold()).lineLimit(1)
                    Picker("fassung", selection: Bindable(preview).selected) {
                        ForEach(SpeechVersion.allCases, id: \.self) { version in
                            if preview.values[version] != nil {
                                Text(version.title).tag(version)
                            }
                        }
                    }.pickerStyle(.segmented)
                }.frame(height: 44)
            } else if let preview, preview.mode != .dictation, !message.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: preview.mode.symbol)
                    Text(preview.mode.rawValue).fontWeight(.semibold)
                    Text("· original").foregroundStyle(.secondary)
                }.font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            }
            ScrollView {
                Text(text).font(.body).frame(maxWidth: .infinity, alignment: .leading)
            }.id(preview?.selected)
            HStack(spacing: 6) {
                Button { dismiss?() } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("verwerfen")
                if !message.isEmpty {
                    Text(message).font(.footnote).foregroundStyle(.secondary).lineLimit(3).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                Button("einfügen", systemImage: "checkmark", action: accept)
                    .buttonStyle(.glassProminent).tint(Ink.violet)
                    .controlSize(.large).fixedSize()
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
    }
}
