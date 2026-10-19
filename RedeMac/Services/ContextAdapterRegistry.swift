import Foundation

struct ContextAdapterSelection: Sendable, Equatable {
  enum Kind: Sendable { case editableText, documentRegion, selectionOnly }
  var kind: Kind
  var regionAncestorIndex: Int?
  var ambiguousRegions = false
}

enum ContextAdapterRegistry {
  static func select(
    focused: AXNodeFacts, ancestors: [AXNodeFacts], siblingRegions: Int = 0
  ) -> ContextAdapterSelection {
    var target = focused
    target.ancestorRoles += ancestors.flatMap { [$0.role, $0.subrole] + $0.domClasses }
    guard ContentScopePolicy.classify(target) != .interface else { return .init(kind: .selectionOnly) }
    let region = ancestors.firstIndex(where: ContentScopePolicy.isRegion)
    let editable = ContentScopePolicy.classify(target) == .content
    return .init(kind: editable ? .editableText : region == nil ? .selectionOnly : .documentRegion,
      regionAncestorIndex: region, ambiguousRegions: region != nil && siblingRegions > 1)
  }
}
