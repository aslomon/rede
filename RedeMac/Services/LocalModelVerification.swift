import Foundation

enum LocalModelVerification: Equatable, Sendable {
  case unverified
  case loadTested(build: String, date: String)
}

extension LlamaCppModelCatalog.Model {
  var repository: String? {
    guard downloadURL.host == "huggingface.co" else { return nil }
    let components = downloadURL.pathComponents.filter { $0 != "/" }
    guard components.count >= 4, components[2] == "resolve" else { return nil }
    return components.prefix(2).joined(separator: "/")
  }

  var minimumRuntimeBuild: String? {
    rewriteBenchmark?.runtimeBuild
  }

  /// Verification attaches to an exact artifact, never to a model family or quantization label.
  var verification: LocalModelVerification {
    guard let evidence = rewriteBenchmark else { return .unverified }
    return .loadTested(build: evidence.runtimeBuild, date: evidence.date)
  }
}
