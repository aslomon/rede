import Foundation

/// Fresh thread-safe privacy/run state for background actors. Disabling also revokes old captures.
final class MailFeatureGate: @unchecked Sendable {
  private let lock = NSLock()
  private var connector = false
  private var memory = false
  private var references = false
  private var modeMemory = false
  private var busy = false
  private var generation = UUID()

  var connectorEnabled: Bool { lock.withLock { connector } }
  var memoryEnabled: Bool { lock.withLock { memory } }
  var runMemoryEnabled: Bool { lock.withLock { memory && modeMemory } }
  var isIdle: Bool { lock.withLock { !busy } }

  func update(connector: Bool, memory: Bool, references: Bool) {
    lock.withLock {
      if self.connector != connector || self.memory != memory || self.references != references {
        generation = UUID()
      }
      self.connector = connector
      self.memory = memory
      self.references = references
    }
  }

  func beginRun(modeMemory: Bool) -> UUID {
    lock.withLock {
      generation = UUID()
      self.modeMemory = modeMemory
      busy = true
      return generation
    }
  }

  func cancelRun() { lock.withLock { generation = UUID(); busy = false; modeMemory = false } }
  func setPhase(active: Bool, idle: Bool) {
    lock.withLock {
      busy = active
      if idle { generation = UUID(); modeMemory = false }
    }
  }
  func allows(_ token: UUID) -> Bool { lock.withLock { connector && generation == token } }
  func allowsMemory(_ token: UUID) -> Bool { lock.withLock { memory && modeMemory && generation == token } }
}
