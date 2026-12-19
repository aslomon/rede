import SwiftUI

struct SpellingUndoButton: View {
    let word: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.violet)
                Text(word).font(.subheadline.weight(.medium)).lineLimit(1).truncationMode(.middle)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Capsule().fill(Ink.violet.opacity(0.085)).padding(.vertical, 4))
            .contentShape(Rectangle())
        }
        .accessibilityLabel("korrektur rückgängig, original \(word)")
        .accessibilityHint("stellt deine schreibweise wieder her")
    }
}
