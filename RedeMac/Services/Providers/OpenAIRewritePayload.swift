import Foundation

struct OpenAIRewriteRequest: Encodable {
  struct Message: Encodable {
    let role: String
    let content: String
  }
  let model: String
  let messages: [Message]
  let temperature: Double?
  let reasoningEffort: RewriteReasoningEffort?

  enum CodingKeys: String, CodingKey {
    case model, messages, temperature
    case reasoningEffort = "reasoning_effort"
  }
}

struct OpenAIRewriteResponseMessage: Decodable { let content: String? }

private enum OpenAIRewriteChoiceCodingKeys: String, CodingKey {
  case message
  case finishReason = "finish_reason"
}

struct OpenAIRewriteResponse: Decodable {
  struct Choice: Decodable {
    let message: OpenAIRewriteResponseMessage?
    let finishReason: String?

    init(from decoder: Decoder) throws {
      let fields = try decoder.container(keyedBy: OpenAIRewriteChoiceCodingKeys.self)
      message = try fields.decodeIfPresent(OpenAIRewriteResponseMessage.self, forKey: .message)
      finishReason = try fields.decodeIfPresent(String.self, forKey: .finishReason)
    }
  }
  let choices: [Choice]?
}

struct OpenAIErrorResponse: Decodable {
  struct APIError: Decodable {
    let message: String?
    let code: String?
    let param: String?

    var namesReasoningEffort: Bool {
      param == "reasoning_effort" || message?.lowercased().contains("reasoning_effort") == true
    }

    var isModelUnavailable: Bool {
      code == "model_not_found"
        || (message?.lowercased().contains("model") == true
          && message?.lowercased().contains("does not exist") == true)
    }
  }
  let error: APIError?
}
