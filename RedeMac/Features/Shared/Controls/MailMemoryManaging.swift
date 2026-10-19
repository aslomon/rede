import Foundation

/// The slice of `MailMemoryStore` the settings UI uses. A seam for tests; the store conforms.
///
/// Every method takes the explicit `forManagement` lease flag with no default. The UI passes
/// `true` only from a user gesture inside the Manage expansion, so a disabled store can be listed
/// and emptied without ever switching capture, retrieval or learning on. `false` is the ordinary
/// path, which the store answers with `.disabled` and zero IO while its opt-in is off.
protocol MailMemoryManaging: Sendable {
  func open(forManagement: Bool) async -> StoreState
  func threads(offset: Int, limit: Int, forManagement: Bool) async -> [MailThreadSummary]
  func trashReceipts(forManagement: Bool) async throws -> [TrashReceipt]
  func trash(threadKey: String, forManagement: Bool) async throws -> TrashReceipt
  func restore(_ receipt: TrashReceipt, forManagement: Bool) async throws
  func trashAll(confirmed: Bool, forManagement: Bool) async throws -> TrashReceipt
}

extension MailMemoryStore: MailMemoryManaging {}
