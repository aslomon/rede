import SwiftUI

/// "zuletzt gelesen": what the last dictation could read, as counts and labels only. No message
/// text, no window titles. Renders nothing until a dictation has produced a coverage, like the
/// recent-dictations list. "gelesen" never means "everything": see `MailMemoryCopy`.
struct MailMemoryCoverageSection: View {
  let context: ContextCoverage?
  let mail: MailThreadCoverage?

  var body: some View {
    if context != nil || mail != nil {
      SettingsSection("zuletzt gelesen", icon: "scope") {
        if let context {
          row(icon: "text.cursor", name: "app-kontext", line: MailMemoryCopy.coverage(context))
        }
        if let mail {
          row(icon: "envelope", name: "Apple Mail", line: MailMemoryCopy.coverage(mail))
        }
        InfoDisclosure("was heißt „gelesen“?") {
          Text(MailMemoryCopy.contextDisclosure)
        }
      }
    }
  }

  private func row(icon: String, name: String, line: MailMemoryCopy.CoverageLine) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 5) {
        Image(systemName: icon)
          .font(.system(size: 10, weight: .semibold))
          .accessibilityHidden(true)
        Text(name)
      }
      .font(.system(size: 10.5))
      .foregroundStyle(.secondary)
      Text(line.title)
        .font(.system(size: 11.5, weight: .semibold))
        .fixedSize(horizontal: false, vertical: true)
      if let detail = line.detail {
        Text(detail)
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tokenCard(cornerRadius: 8)
    .accessibilityElement(children: .combine)
  }
}
