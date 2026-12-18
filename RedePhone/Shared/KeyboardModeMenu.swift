import SwiftUI

struct KeyboardModeMenu: View {
    let typing: TypingSession

    let dismiss: () -> Void

    var body: some View {
        let grid = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
        VStack(spacing: 5) {
            HStack {
                Text("auf diesem iPhone").font(.subheadline.weight(.semibold))
                Spacer()
                Button("fertig", systemImage: "xmark", action: dismiss)
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
            }
            LazyVGrid(columns: grid, spacing: 7) {
                ForEach(WritingMode.allCases) { mode in
                    Button {
                        typing.keyboardMode = mode
                        dismiss()
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: mode.symbol).font(.body.weight(.medium))
                            Text(mode == .custom ? "eigener" : mode.rawValue.lowercased())
                                .font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 55)
                        .foregroundStyle(mode == typing.keyboardMode ? .white : Color.primary)
                        .glassEffect(.regular.tint(mode == typing.keyboardMode ? Ink.violet : nil)
                            .interactive(), in: .rect(cornerRadius: 18))
                    }.accessibilityAddTraits(mode == typing.keyboardMode ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 15)
    }
}

struct DictationOffer: View {
    let text: String
    let message: String
    var accept: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            ScrollView {
                Text(text)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                if !message.isEmpty {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Button("einfügen", systemImage: "checkmark", action: accept)
                    .buttonStyle(.glassProminent).tint(Ink.violet)
                    .controlSize(.large)
            }
        }
        .padding(.horizontal, 16).padding(.top, 14)
    }
}
