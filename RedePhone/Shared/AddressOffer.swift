import SwiftUI

/// The containing app is the sole writer. Keep addresses out of the vocabulary,
/// dictation context, settings sync and message history.
enum KeyboardAddressBook {
    static func accepts(_ value: String) -> Bool {
        guard value.utf8.count <= 254,
              !value.contains(where: { $0.isWhitespace || $0.isNewline || ",;<>".contains($0) }),
              !value.contains("..") else { return false }
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !parts[0].hasPrefix("."),
              !parts[0].hasSuffix("."), parts[1].contains(".") else { return false }
        return parts[1].split(separator: ".", omittingEmptySubsequences: false).allSatisfy {
            !$0.isEmpty && !$0.hasPrefix("-") && !$0.hasSuffix("-") &&
            $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
        }
    }

    static var addresses: [String] {
        let saved: [String] = VoiceLink.read(.addresses) ?? []
        return saved.filter(accepts)
    }
}

struct AddressOffer {
    let document: UUID
    let matches: [String]
    let insert: (String) -> Void
}

struct AddressButton: View {
    let offer: AddressOffer
    @State private var index = 0

    var body: some View {
        let matches = offer.matches
        let position = matches.indices.contains(index) ? index : 0
        if let address = matches.dropFirst(position).first {
            HStack(spacing: 0) {
                Button { offer.insert(address) } label: {
                    Text(address)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("e-mail-adresse einfügen, \(address)")
                if matches.count > 1 {
                    Button { index = (position + 1) % matches.count } label: {
                        Image(systemName: "chevron.right")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("nächste e-mail-adresse")
                    .accessibilityValue("\(position + 1) von \(matches.count)")
                }
            }
            .onChange(of: matches) { index = 0 }
        }
    }
}
