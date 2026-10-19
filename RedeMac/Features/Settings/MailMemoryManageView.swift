import SwiftUI

/// The expansion behind "gespeicherte mails verwalten": counts, the paged thread list, the undo
/// rows from persisted receipts and the clear-all action. Renders `MailMemoryManagementModel`;
/// every action is a user gesture and goes out through the model, which owns the store access.
struct MailMemoryManageView: View {
  let model: MailMemoryManagementModel

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      statsRow
      capBanner
      feedbackLine
      threadList
      receiptRows
      if let state = model.managedState, state.threadCount > 0 { clearAll(state) }
    }
    .onDisappear { model.collapse() }
  }

  // MARK: - Stats + cap

  @ViewBuilder
  private var statsRow: some View {
    HStack(spacing: 8) {
      if model.operation == .loading { ProgressView().controlSize(.small) }
      if let state = model.managedState, state.status != .unavailable {
        if state.threadCount == 0 {
          Text("noch nichts gespeichert.")
        } else {
          Text(
            "\(MailMemoryCopy.threadCount(state.threadCount)) · "
              + MailMemoryCopy.byteCount(state.totalBytes))
        }
        if state.quarantinedFiles > 0 {
          Text("· \(state.quarantinedFiles) nicht lesbare dateien beiseitegelegt")
        }
      }
      Spacer(minLength: 0)
    }
    .font(.system(size: 10.5))
    .foregroundStyle(.secondary)
  }

  @ViewBuilder
  private var capBanner: some View {
    if model.managedState?.status == .capReached {
      VStack(alignment: .leading, spacing: 4) {
        Label("speichern pausiert — limit erreicht", systemImage: "exclamationmark.triangle.fill")
          .font(.system(size: 11.5, weight: .semibold))
          .foregroundStyle(.orange)
        Text(
          "2 GB oder 20.000 threads sind voll. vorhandene threads bleiben liegen. nach dem "
            + "entfernen versucht rede es wieder. rede löscht oder verdichtet nichts von selbst."
        )
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .tintBanner(.orange)
    }
  }

  @ViewBuilder
  private var feedbackLine: some View {
    if let message = model.failure?.message {
      Text(message)
        .font(.system(size: 10.5))
        .foregroundStyle(.orange)
        .fixedSize(horizontal: false, vertical: true)
    } else if let notice = model.notice {
      Text(noticeText(notice))
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func noticeText(_ notice: MailMemoryManagementModel.Notice) -> String {
    switch notice {
    case .trashed: return "der thread liegt jetzt im papierkorb."
    case .trashedAll: return "alle gespeicherten mails liegen jetzt im papierkorb."
    case .restored: return "wiederhergestellt."
    }
  }

  // MARK: - Threads

  @ViewBuilder
  private var threadList: some View {
    if !model.threads.isEmpty {
      ScrollView {
        LazyVStack(spacing: 6) {
          ForEach(model.threads, id: \.threadKey) { summary in
            MailThreadRow(summary: summary, disabled: model.isBusy) {
              Task { await model.trash(summary) }
            }
          }
          if model.hasMore {
            Button("mehr anzeigen") { Task { await model.loadMore() } }
              .buttonStyle(PopoverActionButtonStyle(.quiet))
              .disabled(model.isBusy)
          }
        }
      }
      .frame(maxHeight: 240)
    }
  }

  // MARK: - Undo + clear all

  @ViewBuilder
  private var receiptRows: some View {
    if !model.receipts.isEmpty {
      VStack(alignment: .leading, spacing: 6) {
        Text("zuletzt im papierkorb")
          .font(.system(size: 10.5, weight: .medium))
          .foregroundStyle(.secondary)
        Text("zurückholen geht, solange du den papierkorb nicht leerst.")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        ForEach(model.receipts, id: \.id) { receipt in
          HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
              Text(receiptTitle(receipt))
                .font(.system(size: 11.5, weight: .semibold))
                .lineLimit(1)
              Text("\(RelativeTime.short(receipt.createdAt)) · im papierkorb")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button {
              Task { await model.restore(receipt) }
            } label: {
              Label("wiederherstellen", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(PopoverActionButtonStyle(.secondary))
            .disabled(model.isBusy)
          }
          .padding(8)
          .frame(maxWidth: .infinity, alignment: .leading)
          .tokenCard(cornerRadius: 8)
        }
      }
    }
  }

  private func receiptTitle(_ receipt: TrashReceipt) -> String {
    switch receipt.kind {
    case .all: return "alle gespeicherten mails"
    case .thread:
      let subject = model.sessionSubjects[receipt.id]?
        .trimmingCharacters(in: .whitespacesAndNewlines)
      return subject.flatMap { $0.isEmpty ? nil : $0 } ?? "ein thread"
    }
  }

  private func clearAll(_ state: StoreState) -> some View {
    MailMemoryTrashAllButton(
      summary: "\(MailMemoryCopy.threadCount(state.threadCount)) "
        + "(\(MailMemoryCopy.byteCount(state.totalBytes)))",
      disabled: model.isBusy
    ) {
      Task { await model.trashAll(confirmed: true) }
    }
  }
}

// MARK: - Rows

/// SUBJECT · PARTICIPANTS · DATE · COUNT only. No body text, no addresses beyond the participant
/// names the store already summarises, no query field.
private struct MailThreadRow: View {
  let summary: MailThreadSummary
  let disabled: Bool
  let trash: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      VStack(alignment: .leading, spacing: 1) {
        Text(summary.subject.isEmpty ? "(ohne betreff)" : summary.subject)
          .font(.system(size: 11.5, weight: .semibold))
          .lineLimit(1)
        let people = MailMemoryCopy.participantsLine(summary.participants)
        if !people.isEmpty {
          Text(people)
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Text(
          "\(RelativeTime.short(summary.lastDate)) · "
            + MailMemoryCopy.messageCount(summary.messageCount)
        )
          .font(.system(size: 10))
          .foregroundStyle(.tertiary)
          .lineLimit(1)
      }
      Spacer(minLength: 8)
      Button(action: trash) {
        Image(systemName: "trash")
      }
      .buttonStyle(PopoverIconButtonStyle(.danger))
      .disabled(disabled)
      .help("in den papierkorb legen")
      .accessibilityLabel("thread \(summary.subject) in den papierkorb legen")
    }
    .padding(8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tokenCard(cornerRadius: 8)
  }
}

/// Same shape as `DestructiveClearButton`, but the dialog names the real action: the files move
/// to the Trash and can be restored from there. It never says "löschen" and never promises space.
private struct MailMemoryTrashAllButton: View {
  let summary: String
  let disabled: Bool
  let confirm: () -> Void

  @State private var showConfirm = false

  var body: some View {
    Button {
      showConfirm = true
    } label: {
      Label("alle in den papierkorb", systemImage: "trash")
    }
    .buttonStyle(PopoverActionButtonStyle(.danger))
    .disabled(disabled)
    .confirmationDialog(
      "alle gespeicherten mails in den papierkorb legen?", isPresented: $showConfirm,
      titleVisibility: .visible
    ) {
      Button("in den papierkorb", role: .destructive, action: confirm)
      Button("abbrechen", role: .cancel) {}
    } message: {
      Text(
        "\(summary) werden aus rede in den papierkorb verschoben. du kannst sie dort "
          + "zurückholen, solange du den papierkorb nicht leerst."
      )
    }
  }
}
