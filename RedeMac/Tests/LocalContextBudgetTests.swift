import XCTest

@testable import Rede

final class LocalContextBudgetTests: XCTestCase {
  func testPromptBudgetReservesCompletionAndTemplateSpace() {
    let budget = LocalContextBudget(modelID: "fixture", servedContextTokens: 8_192)
    XCTAssertEqual(budget.servedContextTokens, 8_192)
    XCTAssertEqual(budget.completionReserveTokens, 2_048)
    XCTAssertEqual(budget.maxPromptTokens, 6_016)
    XCTAssertEqual(budget.evidence, .estimated)
  }

  func testSmallContextNeverGrowsToFitReserve() {
    let budget = LocalContextBudget(modelID: "fixture", servedContextTokens: 32)
    XCTAssertEqual(budget.servedContextTokens, 32)
    XCTAssertEqual(budget.maxPromptTokens, 0)
    XCTAssertEqual(budget.completionLimit(promptTokens: 31, requested: 384), 1)
    XCTAssertEqual(budget.completionLimit(promptTokens: 32, requested: 384), 0)
  }

  func testCompletionNeverOverflowsServedContext() {
    let budget = LocalContextBudget(modelID: "fixture", servedContextTokens: 4_096)
    XCTAssertEqual(budget.completionLimit(promptTokens: 4_000, requested: 2_048), 96)
    XCTAssertEqual(budget.completionLimit(promptTokens: 4_097, requested: 384), 0)
    XCTAssertEqual(budget.completionLimit(promptTokens: 1, requested: Int.max), 2_048)
  }

  func testInvalidValuesCannotCreateCapacity() {
    let budget = LocalContextBudget(modelID: "fixture", servedContextTokens: -1)
    XCTAssertEqual(budget.servedContextTokens, 0)
    XCTAssertEqual(budget.maxPromptTokens, 0)
    XCTAssertEqual(budget.completionLimit(promptTokens: -1, requested: 384), 0)
  }

  func testMeasuredEvidenceIsPreserved() {
    let budget = LocalContextBudget(modelID: "fixture", servedContextTokens: 16_384,
      evidence: .measured(build: "b9360", date: "2026-10-19"))
    XCTAssertEqual(budget.evidence, .measured(build: "b9360", date: "2026-10-19"))
  }

  func testRuntimeReuseKeyIncludesContextAndModel() {
    let original = LocalRuntimeConfiguration(modelID: "fixture", contextTokens: 4_096)
    XCTAssertNotEqual(original, LocalRuntimeConfiguration(modelID: "fixture", contextTokens: 8_192))
    XCTAssertNotEqual(original, LocalRuntimeConfiguration(modelID: "other", contextTokens: 4_096))
    XCTAssertEqual(original, LocalRuntimeConfiguration(modelID: "fixture", contextTokens: 4_096))
  }
}
