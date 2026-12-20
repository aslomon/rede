import SwiftUI

enum DictationStart: String, Codable, CaseIterable {
    case top, side, both

    var title: String {
        switch self {
        case .top: "oben"
        case .side: "seite"
        case .both: "beide"
        }
    }

    var instruction: String {
        switch self {
        case .top: "zieh die leiste nach unten"
        case .side: "wisch von rechts nach links"
        case .both: "zieh die leiste nach unten oder wisch von rechts nach links"
        }
    }
}

extension KeyboardOptions {
    var topPull: Bool { entry == .edge && dictationStart != .side }
    var sidePull: Bool { entry == .edge && dictationStart != .top }

    var entryHint: String {
        if entry == .chooser {
            return "tastatur nach rechts ziehen. mikrofon halten oder für freihändig nach links ziehen."
        }
        return "\(dictationStart.instruction). beim schloss loslassen."
    }
}

struct DictationStartPicker: View {
    @Binding var selection: DictationStart

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("diktat starten").font(.subheadline).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Picker("diktat starten", selection: $selection) {
                ForEach(DictationStart.allCases, id: \.self) { start in
                    Text(start.title).accessibilityLabel(start.instruction).tag(start)
                }
            }
            .pickerStyle(.segmented)
            .tint(Ink.violet)
        }
    }
}
