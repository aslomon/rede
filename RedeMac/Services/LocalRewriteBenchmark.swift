import Foundation

/// Exact-artifact results from eight synthetic German cases with the concurrent nomic server.
/// Measurements describe this small workload on M3 Max / 48 GiB, not all Macs or writing tasks.
struct LocalRewriteBenchmark: Equatable, Sendable {
  let fileName: String
  let sha256: String
  let sizeBytes: Int64
  let runtimeBuild: String
  let date: String
  let warmMedianSeconds: Double
  let warmMaximumSeconds: Double
  let peakFootprintBytes: Int64
  let passedCases: Int
  let totalCases: Int
  let servedContextTokens: Int
  let isCurrentPublisherArtifact: Bool
  var productionConstraintVerified = false
  var productionConstraintPromptSHA256: String?
  var productionConstraintVerifiedDate: String?

  var passed: Bool { totalCases > 0 && passedCases == totalCases }
  var hasAcceptedRewriteEvidence: Bool {
    passed || (productionConstraintVerified && passedCases == totalCases - 1
      && productionConstraintPromptSHA256 != nil && productionConstraintVerifiedDate != nil)
  }
  var canRecommend: Bool { hasAcceptedRewriteEvidence && isCurrentPublisherArtifact }

  func matches(_ model: LlamaCppModelCatalog.Model) -> Bool {
    model.fileName == fileName && model.sha256 == sha256 && model.sizeBytes == sizeBytes
  }

  func budget(for modelID: String, capabilities: SystemCapabilities) -> LocalContextBudget {
    let largeAppleSilicon = capabilities.isAppleSilicon && capabilities.totalRAMGB >= 48
    let estimatedRAM = Double(sizeBytes + peakFootprintBytes) / 1_000_000_000 + 0.25
    let smallerCap = capabilities.fit(forRuntimeRAMGB: estimatedRAM) == .comfortable ? 8_192 : 4_096
    let capacity = largeAppleSilicon ? servedContextTokens : min(smallerCap, servedContextTokens)
    let exactHardware = capabilities.chipName == "Apple M3 Max" && capabilities.totalRAMGB == 48
    return LocalContextBudget(modelID: modelID, servedContextTokens: capacity,
      evidence: exactHardware ? .measured(build: runtimeBuild, date: date) : .estimated)
  }

  static let records: [LocalRewriteBenchmark] = [
    LocalRewriteBenchmark(fileName: "gemma-4-E4B-it-Q4_K_M.gguf",
      sha256: "90ce98129eb3e8cc57e62433d500c97c624b1e3af1fcc85dd3b55ad7e0313e9f",
      sizeBytes: 5_335_289_824, runtimeBuild: "b9360", date: "2026-10-19",
      warmMedianSeconds: 0.7344, warmMaximumSeconds: 11.7429, peakFootprintBytes: 780_997_456,
      passedCases: 8, totalCases: 8, servedContextTokens: 16_384, isCurrentPublisherArtifact: false),
    LocalRewriteBenchmark(fileName: "Qwen3.5-4B-Q4_K_M.gguf",
      sha256: "00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4",
      sizeBytes: 2_740_937_888, runtimeBuild: "b9360", date: "2026-10-19",
      warmMedianSeconds: 0.97435, warmMaximumSeconds: 11.0339, peakFootprintBytes: 1_820_446_488,
      passedCases: 7, totalCases: 8, servedContextTokens: 16_384, isCurrentPublisherArtifact: true)
  ]
}

extension LlamaCppModelCatalog.Model {
  var rewriteBenchmark: LocalRewriteBenchmark? {
    LocalRewriteBenchmark.records.first { $0.matches(self) }
  }
}
