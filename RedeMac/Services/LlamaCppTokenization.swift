import Foundation

private struct LlamaTemplateMessage: Encodable {
  let role: String
  let content: String
}

private struct LlamaTemplateRequest: Encodable {
  let messages: [LlamaTemplateMessage]
  let chatTemplateOptions = ["enable_thinking": false]
  enum CodingKeys: String, CodingKey {
    case messages
    case chatTemplateOptions = "chat_template_kwargs"
  }
}

private struct LlamaTemplateResponse: Decodable { let prompt: String }
private struct LlamaTokenRequest: Encodable {
  let content: String
  let addSpecial = false
  enum CodingKeys: String, CodingKey {
    case content
    case addSpecial = "add_special"
  }
}
private struct LlamaTokenResponse: Decodable { let tokens: [Int] }
private struct LlamaGenerationProperties: Decodable {
  let contextTokens: Int
  enum CodingKeys: String, CodingKey { case contextTokens = "n_ctx" }
}
private struct LlamaServerProperties: Decodable {
  let generation: LlamaGenerationProperties
  enum CodingKeys: String, CodingKey { case generation = "default_generation_settings" }
}

extension LlamaCppServerClient {

  func servedContext(requested: Int) async throws -> Int {
    let data = try await contextResponse(endpoint: "props", body: nil)
    return try Self.decodeServedContext(data, requested: requested)
  }

  static func decodeServedContext(_ data: Data, requested: Int) throws -> Int {
    let capacity = try JSONDecoder().decode(LlamaServerProperties.self, from: data)
      .generation.contextTokens
    guard capacity > 0, capacity <= requested else {
      throw LLMError.localModelUnavailable("Ungültige Kontextgröße des lokalen Modells.")
    }
    return capacity
  }

  func promptTokenCount(systemPrompt: String, userText: String) async throws -> Int {
    let template = LlamaTemplateRequest(messages: [
      .init(role: "system", content: systemPrompt), .init(role: "user", content: userText)])
    let formatted = try await contextResponse(endpoint: "apply-template",
      body: JSONEncoder().encode(template))
    let prompt = try JSONDecoder().decode(LlamaTemplateResponse.self, from: formatted).prompt
    let tokenized = try await contextResponse(endpoint: "tokenize",
      body: JSONEncoder().encode(LlamaTokenRequest(content: prompt)))
    return try Self.decodeTokenCount(tokenized, limit: servedContextTokens)
  }

  static func decodeTokenCount(_ data: Data, limit: Int) throws -> Int {
    let tokens = try JSONDecoder().decode(LlamaTokenResponse.self, from: data).tokens
    guard !tokens.isEmpty, tokens.count < limit, tokens.allSatisfy({ $0 >= 0 }) else {
      throw LLMError.localModelUnavailable("Der Text überschreitet den lokalen Modellkontext.")
    }
    return tokens.count
  }

  private func contextResponse(endpoint: String, body: Data?) async throws -> Data {
    var request = URLRequest(url: baseURL.appendingPathComponent(endpoint))
    request.httpMethod = body == nil ? "GET" : "POST"
    request.httpBody = body
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.timeoutInterval = 15
    try RewriteRequestAuthorization.check()
    let (data, response) = try await session.data(for: request)
    try RewriteRequestAuthorization.check()
    guard let http = response as? HTTPURLResponse, http.statusCode == 200,
      data.count <= 4 * 1_024 * 1_024
    else { throw LLMError.localModelUnavailable("Der lokale Modellkontext ist nicht verfügbar.") }
    return data
  }
}
