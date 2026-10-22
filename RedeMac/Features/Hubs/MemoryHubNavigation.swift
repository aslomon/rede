import Observation
import SwiftUI

/// The four facets of the `gedächtnis & privatsphäre` hub, in reading order.
enum MemoryHubFacet: String, CaseIterable, Identifiable {
  case overview
  case history
  case memory
  case logs

  var id: String { rawValue }

  var label: String {
    switch self {
    case .overview: return "übersicht"
    case .history: return "verlauf"
    case .memory: return "gedächtnis"
    case .logs: return "protokolle"
    }
  }

  var icon: String {
    switch self {
    case .overview: return "checklist"
    case .history: return "clock.arrow.circlepath"
    case .memory: return "brain"
    case .logs: return "list.bullet.rectangle"
    }
  }
}

/// Which facet the hub shows. Shared between the window controller (deep links through the
/// `.openArchiveWindow` notification) and the hub view, which also writes it when the user switches.
@MainActor
@Observable
final class MemoryHubNavigation {
  var facet: MemoryHubFacet = .overview
}
