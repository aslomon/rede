import Foundation

struct AccessibleContextNode: Sendable {
  let id: Int
  var text = ""
  var children: [Int] = []
  var kind: AccessibleContextSegment.Kind = .content
  var secure = false
  var isContentRegion = false
  var omittedCharacters = 0
}

protocol AccessibleContextNodeSource: Sendable {
  func read(_ id: Int) -> AccessibleContextNode?
}

struct AccessibleContextCapture: Sendable {
  var segments: [AccessibleContextSegment]
  var coverage: ContextCoverage
}

enum AccessibleContextTraversal {
  private struct Visit {
    let id: Int
    let path: [Int]
    let priority: Int
    var insideContentRegion = false
  }

  static func capture(
    source: any AccessibleContextNodeSource, root: Int, focused: Int? = nil,
    maxNodes: Int = 500, maxDepth: Int = 12, maxCharacters: Int = 128_000,
    duration: Duration = .milliseconds(400)
  ) -> AccessibleContextCapture {
    let deadline = ContinuousClock.now + duration
    var state = State(pending: [Visit(id: root, path: [], priority: 0)])
    if let focused { state.pending.insert(Visit(id: focused, path: [-1], priority: 10), at: 0) }
    while !state.pending.isEmpty {
      if Task.isCancelled || ContinuousClock.now >= deadline { state.coverage.hitDeadline = true; break }
      if state.coverage.visitedNodes >= maxNodes { state.coverage.hitNodeCap = true; break }
      state.pending.sort {
        $0.priority == $1.priority ? $0.path.lexicographicallyPrecedes($1.path) : $0.priority > $1.priority
      }
      readNext(source, maxDepth: maxDepth, maxCharacters: maxCharacters, state: &state)
    }
    state.coverage.traversalFinished = state.pending.isEmpty
      && !state.coverage.hitDeadline && !state.coverage.hitNodeCap
    let segments = state.pieces.sorted { $0.path.lexicographicallyPrecedes($1.path) }.map(\.segment)
    state.coverage.segmentCount = segments.count
    return .init(segments: segments, coverage: state.coverage)
  }

  private struct State {
    var pending: [Visit]
    var visited = Set<Int>()
    var pieces: [(path: [Int], segment: AccessibleContextSegment)] = []
    var coverage = ContextCoverage(source: .windowAX)
  }

  private static func readNext(
    _ source: any AccessibleContextNodeSource, maxDepth: Int, maxCharacters: Int, state: inout State
  ) {
    let visit = state.pending.removeFirst()
    guard state.visited.insert(visit.id).inserted else { return }
    state.coverage.visitedNodes += 1
    guard let node = source.read(visit.id) else { state.coverage.unavailableNodes += 1; return }
    if node.secure { state.coverage.secureSkipped += 1; return }
    if node.kind == .userInterface { state.coverage.excludedInterfaceNodes += 1; return }
    let authorized = visit.insideContentRegion || node.isContentRegion
    if authorized {
      append(node, path: visit.path, limit: maxCharacters, pieces: &state.pieces, coverage: &state.coverage)
    } else { state.coverage.unscopedNodes += 1 }
    guard visit.path.count < maxDepth else {
      if !node.children.isEmpty { state.coverage.hitDepthCap = true }
      return
    }
    for (index, child) in node.children.enumerated() {
      state.pending.append(Visit(id: child, path: visit.path + [index],
        priority: authorized ? 10 : 0, insideContentRegion: authorized))
    }
  }

  private static func append(
    _ node: AccessibleContextNode, path: [Int], limit: Int,
    pieces: inout [(path: [Int], segment: AccessibleContextSegment)],
    coverage: inout ContextCoverage
  ) {
    let text = node.text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    coverage.charsRead += text.count + node.omittedCharacters
    coverage.omittedChars += node.omittedCharacters
    let room = max(0, limit - coverage.charsKept)
    let kept = String(text.prefix(room))
    if node.kind == .content {
      coverage.charsKept += kept.count
      coverage.omittedChars += max(0, text.count - kept.count)
    }
    if !kept.isEmpty { pieces.append((path, .init(text: kept, kind: node.kind))) }
  }
}
