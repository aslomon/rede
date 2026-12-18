import SwiftUI

enum MicrophoneGuide {
    case fullAccess, permissions, start

    var title: String {
        switch self {
        case .fullAccess: "vollzugriff für diktat"
        case .permissions: "mikrofon freigeben"
        case .start: "direktstart nicht verfügbar"
        }
    }

    var detail: String {
        switch self {
        case .fullAccess:
            "Einstellungen › Allgemein › Tastatur › Tastaturen › rede › Vollzugriff erlauben. Tippen geht auch ohne."
        case .permissions:
            "Tippe in rede auf „mikrofon freigeben“. Schon erlaubt? Starte unter „…“ das Tastatur-Mikrofon."
        case .start:
            "Tippe in rede auf „…“ und „tastatur-mikrofon“. Wechsle dann zurück und starte hier das Diktat."
        }
    }
}

struct MicrophoneHelp: View {
    let guide: MicrophoneGuide
    let typing: TypingSession
    let dismiss: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(guide.title, systemImage: "mic").font(.headline)
                Spacer(minLength: 0)
                Button { dismiss?() } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("zurück")
            }
            ScrollView {
                Text(guide.detail).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                dismiss?()
            } label: {
                Label(typing.choosingInput ? "zur auswahl" : "weitertippen", systemImage: "keyboard")
                    .frame(minHeight: 44)
            }.foregroundStyle(Ink.violet)
        }
        .frame(maxWidth: 490).padding(.horizontal, 20).padding(.vertical, 6)
    }
}
