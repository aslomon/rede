import ApplicationServices
import Foundation

/// Native adapter confined to one detached capture worker. It starts at the nearest positively
/// scoped region containing focus, never at the whole browser/window or a sibling article.
final class AccessibilityContextNodeSource: AccessibleContextNodeSource, @unchecked Sendable {
  private var elements: [Int: AXUIElement]
  private var ancestors: [Int: [String]] = [:]
  private let reader: AccessibilityContextReader
  private(set) var root: Int
  let focused: Int
  private(set) var selection = ContextAdapterSelection(kind: .selectionOnly)

  init(window: AXUIElement, focused: AXUIElement) {
    self.focused = Int(bitPattern: CFHash(focused))
    root = self.focused
    elements = [self.focused: focused]
    reader = AccessibilityContextReader(deadline: .now + .milliseconds(400))
  }

  func selectScope() {
    guard let element = elements[focused] else { return }
    var chain: [(AXUIElement, AXNodeFacts)] = []
    var next = reader.parent(element)
    var seen: Set<Int> = [focused]
    while let parent = next, chain.count < 12 {
      let id = Int(bitPattern: CFHash(parent))
      guard seen.insert(id).inserted else { break }
      let facts = reader.facts(parent)
      chain.append((parent, facts))
      if facts.role == "AXWindow" || facts.role == "AXApplication" { break }
      next = reader.parent(parent)
    }
    let facts = reader.facts(element, focused: true)
    selection = ContextAdapterRegistry.select(focused: facts, ancestors: chain.map(\.1))
    if let index = selection.regionAncestorIndex {
      let scoped = chain[index].0
      root = Int(bitPattern: CFHash(scoped))
      elements[root] = scoped
      let siblings = reader.parent(scoped).map { reader.children($0) } ?? []
      selection.ambiguousRegions = siblings.filter { ContentScopePolicy.isRegion(reader.facts($0)) }.count > 1
    }
    ancestors[focused] = chain.flatMap { [$0.1.role, $0.1.subrole] + $0.1.domClasses }
  }

  func read(_ id: Int) -> AccessibleContextNode? {
    guard let element = elements[id], ContinuousClock.now < reader.deadline, !Task.isCancelled else { return nil }
    let facts = reader.facts(element, focused: id == focused,
      ancestors: ancestors[id] ?? [], insideRegion: root != focused)
    let scope = ContentScopePolicy.classify(facts)
    if scope == .interface { return .init(id: id, kind: .userInterface) }
    if root == focused && selection.kind == .selectionOnly { return .init(id: id) }
    let content = scope == .content ? reader.text(element) : (text: "", omitted: 0)
    let childIDs = reader.children(element).map { child -> Int in
      let identity = Int(bitPattern: CFHash(child))
      elements[identity] = child
      ancestors[identity] = (ancestors[id] ?? []) + [facts.role, facts.subrole] + facts.domClasses
      return identity
    }
    return .init(id: id, text: content.text, children: childIDs,
      isContentRegion: id == root || scope == .content, omittedCharacters: content.omitted)
  }
}
