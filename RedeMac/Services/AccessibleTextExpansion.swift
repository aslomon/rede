import Foundation

enum AccessibleTextExpansion {
  static func read(
    initial: String, totalUTF16: Int, limit: Int = 128_000,
    range: (NSRange) -> String?
  ) -> (text: String, omitted: Int) {
    let total = max(initial.utf16.count, totalUTF16)
    var text = String(initial.prefix(max(0, limit)))
    if total > initial.utf16.count {
      var chunks = ""
      var offset = 0
      while offset < min(total, max(0, limit)) {
        let size = min(20_000, min(total, max(0, limit)) - offset)
        guard let part = range(NSRange(location: offset, length: size)), !part.isEmpty else { break }
        chunks += part
        offset += size
      }
      if chunks.utf16.count > text.utf16.count { text = String(chunks.prefix(max(0, limit))) }
    }
    return (text, max(0, total - text.utf16.count))
  }
}
