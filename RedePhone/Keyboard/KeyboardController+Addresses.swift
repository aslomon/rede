import UIKit

extension KeyboardController {
    // Match the declared purpose, never the text of an arbitrary field.
    private var emailPrefix: String? {
        let proxy = textDocumentProxy
        let purpose: UITextContentType? = proxy.textContentType ?? nil
        guard proxy.isSecureTextEntry != true,
              purpose == .emailAddress || (purpose == nil && proxy.keyboardType == .emailAddress),
              !hasSelection, afterCursor?.isEmpty != false else { return nil }
        let prefix = beforeCursor ?? ""
        guard !prefix.isEmpty || !proxy.hasText else { return nil }
        return prefix
    }

    func currentAddresses() -> AddressOffer? {
        guard let prefix = emailPrefix, let document = typingDocument else { return nil }
        let matches = KeyboardAddressBook.addresses.filter {
            $0.count > prefix.count && $0.lowercased().hasPrefix(prefix.lowercased())
        }
        guard !matches.isEmpty else { return nil }
        return AddressOffer(document: document, matches: matches) { [weak self] address in
            guard let self else { return }
            defer { refresh() }
            guard viewIfLoaded?.window != nil, typingDocument == document,
                  emailPrefix == prefix, matches.contains(address),
                  KeyboardAddressBook.addresses.contains(address) else { return }
            // Never replace existing text or add a space/Return.
            type(String(address.dropFirst(prefix.count)))
        }
    }
}
