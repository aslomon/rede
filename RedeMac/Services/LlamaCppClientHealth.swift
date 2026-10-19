import Foundation

extension LlamaCppServerClient {
  private struct HealthPayload: Decodable {
    let status: String?
  }

  func healthStatus() async -> HealthStatus {
    let url = baseURL.appendingPathComponent("health")
    do {
      let (data, response) = try await session.data(from: url)
      guard let http = response as? HTTPURLResponse else { return .unavailable }
      return try Self.healthStatus(statusCode: http.statusCode, data: data)
    } catch {
      return .unavailable
    }
  }

  static func healthStatus(statusCode: Int, data: Data) throws -> HealthStatus {
    if statusCode == 200 { return .ready }
    if statusCode == 503 { return .loading }
    if let payload = try? JSONDecoder().decode(HealthPayload.self, from: data),
      payload.status?.lowercased().contains("loading") == true {
      return .loading
    }
    return .unavailable
  }

}
