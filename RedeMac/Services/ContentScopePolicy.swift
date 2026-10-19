import Foundation

struct AXNodeFacts: Sendable, Equatable {
  var role: String
  var subrole = ""
  var roleDescription = ""
  var domClasses: [String] = []
  var identifier = ""
  var editable = false
  var focused = false
  var hasSelection = false
  var ancestorRoles: [String] = []
  var insideContentRegion = false

  var exclusionMetadata: [String] { [role, subrole, roleDescription, identifier] + domClasses }
}

enum ContentScopePolicy {
  enum Scope: Sendable { case content, interface, boundary, unknown }

  static func classify(_ facts: AXNodeFacts) -> Scope {
    if isExcluded(facts) { return .interface }
    if isRegion(facts) { return .boundary }
    let role = facts.role.lowercased()
    if facts.focused && (role == "axtextarea" || facts.editable && role == "axtextfield") {
      return .content
    }
    if facts.focused && facts.editable && facts.domClasses.contains(where: {
      $0.lowercased().contains("contenteditable")
    }) { return .content }
    let readableRoles = ["axstatictext", "axtext", "axparagraph", "axheading", "axtextarea"]
    if facts.insideContentRegion && readableRoles.contains(role) {
      return .content
    }
    return .unknown
  }

  static func isRegion(_ facts: AXNodeFacts) -> Bool {
    guard !isExcluded(facts) else { return false }
    let role = facts.role.lowercased()
    return role.hasPrefix("axdocument") || role == "axarticle" || role == "axdialog"
      || facts.domClasses.contains { $0.lowercased() == "article" }
  }

  private static func isExcluded(_ facts: AXNodeFacts) -> Bool {
    let metadata = (facts.exclusionMetadata + facts.ancestorRoles).joined(separator: " ").lowercased()
    let forbidden = ["secure", "password", "search", "addressbar", "address bar", "locationbar", "location bar",
      "toolbar", "navigation", "sidebar", "outline", "axlist", "axrow", "tablerow", "table row",
      "complementary", "banner", "axmenu", "axbutton", "axfeed", "axlink", "axcombobox"]
    return forbidden.contains { metadata.contains($0) }
  }
}
