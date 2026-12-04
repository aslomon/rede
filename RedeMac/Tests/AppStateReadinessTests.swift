import AppKit
import XCTest

@testable import Rede

@MainActor
final class AppStateReadinessTests: XCTestCase {
  func testOnlineProcessingDoesNotAskForLocalModelsOnMainPage() {
    let root = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    var settings = AppSettings()
    settings.secureLocalModeEnabled = false
    let state = AppState(
      appSettings: settings,
      localModelManager: LocalModelManager(store: LlamaCppModelStore(rootDirectory: root)),
      prewarmEnginesAtLaunch: false,
      credentialPresence: { _ in false }
    )

    let issueIDs = Set(state.mainPageReadinessIssues.map(\.id))

    XCTAssertFalse(issueIDs.contains("local-whisper"))
    XCTAssertFalse(issueIDs.contains("local-llm"))
  }

  func testLocalProcessingShowsMissingLocalLLMForRewriteModes() {
    let root = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    var settings = AppSettings()
    settings.secureLocalModeEnabled = true
    let state = AppState(
      appSettings: settings,
      localModelManager: LocalModelManager(store: LlamaCppModelStore(rootDirectory: root)),
      prewarmEnginesAtLaunch: false,
      credentialPresence: { _ in false }
    )

    let issueIDs = Set(state.mainPageReadinessIssues.map(\.id))

    XCTAssertTrue(issueIDs.contains("local-llm"))
  }

  func testRepeatedReadinessChecksShareOneCredentialSnapshot() {
    var present = true
    var reads = 0
    let state = AppState(
      appSettings: AppSettings(), prewarmEnginesAtLaunch: false,
      credentialPresence: { _ in
        reads += 1
        return present
      }, settingsFileURL: temporaryDirectory().appendingPathComponent("settings.json"))
    let initialReads = reads
    for _ in 0..<4 {
      XCTAssertTrue(state.isConfigured)
      XCTAssertTrue(state.hasOpenAIKey)
      _ = state.mainPageReadinessIssues
    }
    XCTAssertEqual(reads, initialReads)
    present = false
    state.refreshCredentialPresence()
    XCTAssertFalse(state.hasOpenAIKey)
    XCTAssertEqual(reads, initialReads + 1)
  }

  func testSettingsLoadFromTheSameFileUsedForLifecycleSaves() throws {
    let directory = temporaryDirectory()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("settings.json")
    let center = NotificationCenter()
    let stored = AppState(
      appSettings: AppSettings(), transcriptionSettings: TranscriptionSettings(language: "it"),
      prewarmEnginesAtLaunch: false, credentialPresence: { _ in false },
      settingsFileURL: file, lifecycleCenter: center)
    stored.appSettings.userDisplayName = "Test Fixture"
    center.post(name: NSApplication.willResignActiveNotification, object: nil)
    let reopened = AppState(
      prewarmEnginesAtLaunch: false, credentialPresence: { _ in false }, settingsFileURL: file)
    XCTAssertEqual(reopened.transcriptionSettings.language, "it")
    XCTAssertEqual(reopened.appSettings.userDisplayName, "Test Fixture")
  }

  private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
  }
}
