import SwiftUI

struct KeyboardAddresses: View {
    @State private var saved = KeyboardAddressBook.addresses
    @State private var draft = ""
    @State private var failed = false
    @FocusState private var editing: Bool

    private var candidate: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicate: Bool {
        saved.contains { $0.caseInsensitiveCompare(candidate) == .orderedSame }
    }
    private var valid: Bool { KeyboardAddressBook.accepts(candidate) && !duplicate }

    var body: some View {
        Form {
            Section {
                TextField("name@beispiel.de", text: $draft)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($editing)
                    .privacySensitive()
                    .submitLabel(.done)
                    .onSubmit(add)
                Button("adresse hinzufügen", systemImage: "plus", action: add)
                    .disabled(!valid)
            } footer: {
                if duplicate {
                    Text("diese adresse ist schon gespeichert.")
                } else if !candidate.isEmpty && !valid {
                    Text("gib eine vollständige e-mail-adresse ein.")
                } else {
                    Text("in e-mail-feldern steht deine adresse über den tasten. tippe sie an, um sie einzufügen.")
                }
            }
            if !saved.isEmpty { savedAddresses }
            Section {
                Text("nur auf diesem iphone, geteilt mit der rede-tastatur. rede liest weder kontakte noch passwörter.")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .redeSheet()
        .navigationTitle("e-mail-adressen")
        .alert("speichern fehlgeschlagen", isPresented: $failed) {
            Button("ok", role: .cancel) {}
        }
    }

    private var savedAddresses: some View {
        Section("gespeichert") {
            ForEach(saved, id: \.self) { address in
                Text(address).privacySensitive()
            }
            .onDelete { indexes in
                var next = saved
                next.remove(atOffsets: indexes)
                save(next)
            }
        }
    }

    private func add() {
        guard valid else { return }
        if save(saved + [candidate]) {
            draft = ""
            editing = false
        }
    }

    @discardableResult
    private func save(_ values: [String]) -> Bool {
        do {
            try VoiceLink.write(values, to: .addresses)
            saved = values
            return true
        } catch {
            failed = true
            return false
        }
    }
}
