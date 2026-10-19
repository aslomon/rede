import Foundation

/// A message reduced to what linking needs. `key` is an opaque handle (Mail's own id).
struct MailLinkNode: Sendable, Equatable {
  let key: String
  /// Normalized Message-ID; nil when Mail exposed none, in which case nothing can link to it.
  let messageID: String?
  /// Normalized IDs from References and In-Reply-To.
  let references: [String]

  var ids: Set<String> {
    var all = Set(references)
    if let messageID { all.insert(messageID) }
    return all
  }
}

/// Reference-graph membership. A candidate joins the thread only when one of its IDs is already
/// in the thread's ID set, transitively. Subject plays no part here: two threads that happen to
/// share a subject but not a single ID stay apart.
enum MailThreadLinker {
  struct Result: Equatable {
    /// Keys of the linked candidates in discovery order.
    let linkedKeys: [String]
    /// Every ID in the connected component: seeds, linked candidates and everything they cite.
    let componentIDs: Set<String>
  }

  static func link(seeds: [MailLinkNode], candidates: [MailLinkNode]) -> Result {
    var component = seeds.reduce(into: Set<String>()) { $0.formUnion($1.ids) }
    var byID: [String: [Int]] = [:]
    for (index, candidate) in candidates.enumerated() {
      for id in candidate.ids { byID[id, default: []].append(index) }
    }
    var linked: [Int] = []
    var isLinked = Set<Int>()
    var frontier = Array(component).sorted()
    var cursor = 0
    while cursor < frontier.count {
      let id = frontier[cursor]
      cursor += 1
      for index in byID[id] ?? [] where isLinked.insert(index).inserted {
        linked.append(index)
        for newID in candidates[index].ids.sorted() where component.insert(newID).inserted {
          frontier.append(newID)
        }
      }
    }
    return Result(linkedKeys: linked.map { candidates[$0].key }, componentIDs: component)
  }
}
