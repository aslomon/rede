import XCTest

@testable import Rede

final class LocalRewriteBenchmarkTests: XCTestCase {
  private func mac(ram: Double = 48, disk: Double = 200) -> SystemCapabilities {
    SystemCapabilities(totalRAMGB: ram, freeDiskGB: disk, chipName: "Apple M3 Max", isAppleSilicon: true)
  }

  func testRecommendationIsHeldForUnresolvedProductionConstraintFailure() {
    XCTAssertNil(mac().recommendedModel())
    XCTAssertNil(mac().recommendedModel(from: LlamaCppModelCatalog.models.filter {
      $0.rewriteBenchmark == nil
    }))
    XCTAssertNil(mac(disk: 2).recommendedModel())
  }

  func testUnverifiedArtifactsDoNotClaimMinimumTestedRuntime() throws {
    for id in ["qwen3.5-9b-q4-k-m", "gemma-4-e4b-it-q4-0", "gemma-4-e2b-it-q4-0"] {
      XCTAssertNil(try XCTUnwrap(LlamaCppModelCatalog.chatModel(for: id)).minimumRuntimeBuild)
    }
  }

  func testBenchmarkEvidenceMatchesExactArtifactRatherThanID() throws {
    let model = try XCTUnwrap(LlamaCppModelCatalog.chatModel(for: "qwen3.5-4b-q4-k-m"))
    let evidence = try XCTUnwrap(model.rewriteBenchmark)
    XCTAssertFalse(evidence.passed)
    XCTAssertEqual(evidence.passedCases, 7)
    XCTAssertEqual(evidence.totalCases, 8)
    XCTAssertFalse(evidence.canRecommend)
    let altered = LlamaCppModelCatalog.Model(id: model.id, displayName: model.displayName,
      fileName: model.fileName, downloadURL: model.downloadURL, sha256: "wrong", sizeBytes: model.sizeBytes,
      estimatedRuntimeRAMGB: model.estimatedRuntimeRAMGB, parameterSize: model.parameterSize,
      quantization: model.quantization, licenseName: model.licenseName, licenseURL: model.licenseURL,
      blurb: model.blurb, qualityRank: model.qualityRank)
    XCTAssertNil(altered.rewriteBenchmark)
  }

  func testWithdrawnGemmaRemainsCompatibleButCannotBeNewRecommendation() throws {
    let evidence = try XCTUnwrap(LocalRewriteBenchmark.records.first {
      $0.fileName == "gemma-4-E4B-it-Q4_K_M.gguf"
    })
    XCTAssertTrue(evidence.passed)
    XCTAssertFalse(evidence.canRecommend)
    XCTAssertFalse(LlamaCppModelCatalog.models.contains { $0.fileName == evidence.fileName })
  }

  func testMeasuredContextIsBoundedAndOtherRAMTiersAreEstimated() throws {
    let evidence = try XCTUnwrap(LocalRewriteBenchmark.records.first {
      $0.fileName == "Qwen3.5-4B-Q4_K_M.gguf"
    })
    let measured = evidence.budget(for: "custom-preserved-id", capabilities: mac())
    XCTAssertEqual(measured.modelID, "custom-preserved-id")
    XCTAssertEqual(measured.servedContextTokens, 16_384)
    XCTAssertEqual(measured.evidence, .measured(build: "b9360", date: "2026-10-19"))
    let estimated = evidence.budget(for: "fixture", capabilities: mac(ram: 16))
    XCTAssertEqual(estimated.servedContextTokens, 8_192)
    XCTAssertEqual(estimated.evidence, .estimated)
  }

  func testIncompleteProductionVerificationCannotBypassFailedCorpus() throws {
    var evidence = try XCTUnwrap(LlamaCppModelCatalog.chatModel(for: "qwen3.5-4b-q4-k-m")?.rewriteBenchmark)
    evidence.productionConstraintVerified = false
    evidence.productionConstraintPromptSHA256 = nil
    evidence.productionConstraintVerifiedDate = nil
    XCTAssertFalse(evidence.canRecommend)
    evidence.productionConstraintVerified = true
    XCTAssertFalse(evidence.canRecommend)
    evidence.productionConstraintPromptSHA256 = String(repeating: "a", count: 64)
    XCTAssertFalse(evidence.canRecommend)
    evidence.productionConstraintVerifiedDate = "2026-10-19"
    XCTAssertTrue(evidence.canRecommend)
  }
}
