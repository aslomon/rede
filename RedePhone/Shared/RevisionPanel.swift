import SwiftUI

extension RevisionKind {
    var symbol: String {
        self == .proofread ? "text.badge.checkmark" : "pencil.line"
    }
}

struct RevisionButtons: View {
    let typing: TypingSession
    var body: some View {
        HStack(spacing: 0) {
            ForEach(RevisionKind.allCases, id: \.self) { kind in
                Button {
                    typing.revision.open(kind, typing: typing)
                } label: {
                    Image(systemName: kind.symbol)
                        .font(.system(size: 19, weight: .medium))
                        .frame(width: 46, height: 44)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(Ink.violet)
                .accessibilityLabel(kind.rawValue)
                .accessibilityHint(kind == .proofread
                    ? "rechtschreibung und grammatik prüfen" : "neue formulierung vorschlagen")
            }
        }
        .background(Capsule().fill(Ink.violet.opacity(0.085)).padding(.vertical, 4))
    }
}

struct RevisionPanel: View {
    @Bindable var revision: TextRevision
    @State private var original = false

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                ForEach(RevisionKind.allCases, id: \.self) { option in
                    modeButton(option)
                }
                Button(action: revision.close) {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("schließen")
            }
            ScrollView {
                Text(display)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }.frame(maxHeight: .infinity)
            controls
        }
        .padding(.horizontal, 12).padding(.bottom, 6)
    }

    private func modeButton(_ option: RevisionKind) -> some View {
        let active = revision.kind == option
        return Button {
            guard !active else { return }
            original = false
            revision.revise(option)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: option.symbol)
                Text(option.rawValue).lineLimit(1).minimumScaleFactor(0.75)
            }
            .font(.system(size: 13, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 32)
            .foregroundStyle(active ? .white : Color.primary)
            .background(active ? Ink.violet : Color.primary.opacity(0.07), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(option.rawValue)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var display: String {
        if original || revision.busy || revision.awaitingConsent { return revision.source?.text ?? "" }
        return revision.output.isEmpty ? revision.notice : revision.output
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if revision.awaitingConsent {
                Text("API-kosten möglich").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button("an OpenAI senden", action: revision.confirm)
                    .buttonStyle(.glassProminent).tint(Ink.violet)
            } else if revision.busy {
                ProgressView()
                Text(revision.online ? "OpenAI bearbeitet …" : "wird auf dem iPhone bearbeitet …").font(.footnote)
            } else if !revision.output.isEmpty {
                Button(original ? "vorschlag" : "original") { original.toggle() }
                    .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                Spacer(minLength: 2)
                Text(revision.notice.isEmpty ? revision.source?.label ?? "" : revision.notice)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Button("ersetzen", systemImage: "checkmark", action: revision.accept)
                    .buttonStyle(.glassProminent).tint(Ink.violet).disabled(original)
            }
        }.frame(minHeight: 42)
    }
}
