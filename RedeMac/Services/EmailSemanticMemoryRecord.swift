import Foundation

struct EmailSemanticMemoryRecord: Codable, Identifiable, Sendable, Equatable {
  let id: UUID
  let date: Date
  let modeID: ModeConfig.ID
  let appBundleID: String?
  let appName: String?
  let windowTitle: String?
  let rawTranscript: String
  let finalText: String
  let embedding: [Double]
  let embeddingModel: String
  let embeddingVersion: String?

  init(
    id: UUID = UUID(),
    date: Date,
    modeID: ModeConfig.ID,
    appBundleID: String?,
    appName: String?,
    windowTitle: String?,
    rawTranscript: String,
    finalText: String,
    embedding: [Double],
    embeddingModel: String,
    embeddingVersion: String? = nil
  ) {
    self.id = id
    self.date = date
    self.modeID = modeID
    self.appBundleID = appBundleID
    self.appName = appName
    self.windowTitle = windowTitle
    self.rawTranscript = rawTranscript
    self.finalText = finalText
    self.embedding = embedding
    self.embeddingModel = embeddingModel
    self.embeddingVersion = embeddingVersion
  }
}
