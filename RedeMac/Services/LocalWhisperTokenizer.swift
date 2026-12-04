import Foundation
import Hub
import NaturalLanguage
import Tokenizers
import WhisperKit

/// The only tokenizer loading hook used by the local pipeline. WhisperKit's default
/// implementation can fetch from the Hub even when its model download flag is off.
final class OfflineWhisperKit: WhisperKit {
  override func loadTokenizerIfNeeded() async throws {
    guard tokenizer == nil else { return }
    guard let modelFolder, let vocabularySize = textDecoder.logitsSize else {
      throw WhisperError.tokenizerUnavailable()
    }
    textDecoder.isModelMultilingual = vocabularySize != 51864
    tokenizer = try LocalWhisperTokenizer.load(
      modelFolder: modelFolder, vocabularySize: vocabularySize,
      encoderSize: audioEncoder.embedSize)
  }
}

struct LocalWhisperTokenizer: WhisperTokenizer {
  let tokenizer: any Tokenizer
  let specialTokens: SpecialTokens
  let allLanguageTokens: Set<Int>

  init(tokenizer: any Tokenizer, vocabularySize: Int) throws {
    let required = [
      "<|endoftext|>", "<|en|>", "<|notimestamps|>", "<|startofprev|>",
      "<|startoftranscript|>", "<|0.00|>", "<|transcribe|>", "<|translate|>", "<|30.00|>",
    ]
    func exactID(_ token: String) -> Int? {
      guard let id = tokenizer.convertTokenToId(token), tokenizer.convertIdToToken(id) == token
      else { return nil }
      return id
    }
    let ids = required.compactMap { exactID($0) }
    guard let noSpeech = exactID("<|nospeech|>") ?? exactID("<|nocaptions|>"),
      ids.count == required.count, ids[8] == vocabularySize - 1, ids[5] == ids[8] - 1500
    else {
      throw WhisperError.tokenizerUnavailable()
    }
    self.tokenizer = tokenizer
    specialTokens = SpecialTokens(
      endToken: ids[0], englishToken: ids[1], noSpeechToken: noSpeech, noTimestampsToken: ids[2],
      specialTokenBegin: ids[0], startOfPreviousToken: ids[3], startOfTranscriptToken: ids[4],
      timeTokenBegin: ids[5], transcribeToken: ids[6], translateToken: ids[7],
      whitespaceToken: tokenizer.convertTokenToId("Ġ") ?? 220)
    allLanguageTokens = Set(
      Constants.languages.values.compactMap { tokenizer.convertTokenToId("<|\($0)|>") }
        .filter { $0 > ids[0] })
  }

  func encode(text: String) -> [Int] { tokenizer.encode(text: text) }
  func decode(tokens: [Int]) -> String { tokenizer.decode(tokens: tokens) }
  func convertTokenToId(_ token: String) -> Int? { tokenizer.convertTokenToId(token) }
  func convertIdToToken(_ id: Int) -> String? { tokenizer.convertIdToToken(id) }

  func splitToWordTokens(tokenIds: [Int]) -> (words: [String], wordTokens: [[Int]]) {
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(decode(tokens: tokenIds.filter { $0 < specialTokens.specialTokenBegin }))
    let splitOnSpaces = !["zh", "ja", "th", "lo", "my", "yue"].contains(
      recognizer.dominantLanguage?.rawValue ?? "")
    var words: [String] = []
    var wordTokens: [[Int]] = []
    for (word, tokens) in unicodeGroups(tokenIds) {
      let punctuation = UnicodeScalar(word.trimmingCharacters(in: .whitespaces))
        .map { CharacterSet.punctuationCharacters.contains($0) } ?? false
      let special = tokens.first.map { $0 >= specialTokens.specialTokenBegin } ?? false
      if splitOnSpaces, !words.isEmpty, !word.hasPrefix(" "), !punctuation, !special {
        words[words.count - 1] += word
        wordTokens[wordTokens.count - 1].append(contentsOf: tokens)
      } else {
        words.append(word)
        wordTokens.append(tokens)
      }
    }
    return (words, wordTokens)
  }

  private func unicodeGroups(_ tokenIds: [Int]) -> [(String, [Int])] {
    let fullText = decode(tokens: tokenIds)
    var groups: [(String, [Int])] = []
    var pending: [Int] = []
    var textOffset = fullText.startIndex
    for token in tokenIds {
      pending.append(token)
      let part = decode(tokens: pending)
      if let replacement = part.firstIndex(of: "\u{fffd}") {
        let fullIndex = fullText.index(
          textOffset, offsetBy: part.distance(from: part.startIndex, to: replacement),
          limitedBy: fullText.endIndex)
        guard let fullIndex, fullIndex < fullText.endIndex, fullText[fullIndex] == "\u{fffd}"
        else { continue }
      }
      groups.append((part, pending))
      pending.removeAll(keepingCapacity: true)
      textOffset = fullText.index(textOffset, offsetBy: part.count, limitedBy: fullText.endIndex)
        ?? fullText.endIndex
    }
    if !pending.isEmpty {
      groups.append((decode(tokens: pending), pending))
    }
    return groups
  }
}

extension LocalWhisperTokenizer {
  static let filenames = ["tokenizer.json", "tokenizer_config.json"]

  static func load(
    modelFolder: URL, vocabularySize: Int, encoderSize: Int? = nil,
    documentsFolder: URL? = defaultDocumentsFolder
  ) throws -> Self {
    try locate(
      modelFolder: modelFolder, vocabularySize: vocabularySize, encoderSize: encoderSize,
      documentsFolder: documentsFolder
    ).tokenizer
  }

  static let managedFolderName = "tokenizer"

  static func locate(
    modelFolder: URL, vocabularySize: Int, encoderSize: Int? = nil,
    documentsFolder: URL? = defaultDocumentsFolder
  ) throws -> (folder: URL, tokenizer: Self) {
    for folder in folders(
      modelFolder: modelFolder, vocabularySize: vocabularySize, encoderSize: encoderSize,
      documentsFolder: documentsFolder)
    {
      try Task.checkCancellation()
      if let parsed = try? parse(folder, vocabularySize: vocabularySize) {
        try Task.checkCancellation()
        return (folder, parsed)
      }
    }
    let config = WhisperTokenizerModelConfig.read(from: modelFolder)
    throw unavailable(
      modelFolder, vocabularySize: config?.vocabularySize ?? Self.vocabularySize(modelFolder.lastPathComponent),
      encoderSize: config?.encoderSize)
  }

  static func parse(_ folder: URL, vocabularySize: Int) throws -> Self {
    guard filenames.allSatisfy({
      FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path)
    }) else {
      throw WhisperError.tokenizerUnavailable()
    }
    // configuration(fileURL:) reads bytes from disk. Validate the Whisper schema before
    // constructing swift-transformers factories, which trap on some malformed configurations.
    let config = try HubApi.shared.configuration(
      fileURL: folder.appendingPathComponent("tokenizer_config.json"))
    let data = try HubApi.shared.configuration(
      fileURL: folder.appendingPathComponent("tokenizer.json"))
    guard isWhisperTokenizer(config: config, data: data, vocabularySize: vocabularySize) else {
      throw WhisperError.tokenizerUnavailable()
    }
    let parsed = try PreTrainedTokenizer(tokenizerConfig: config, tokenizerData: data)
    return try Self(tokenizer: parsed, vocabularySize: vocabularySize)
  }

  private static func isWhisperTokenizer(config: Config, data: Config, vocabularySize: Int) -> Bool {
    guard let tokenizerClass = config.tokenizerClass.string(),
      ["WhisperTokenizer", "WhisperTokenizerFast"].contains(tokenizerClass),
      data.model.type.string() == "BPE",
      let vocab = data.model.vocab.dictionary(), vocab.count >= 50_256,
      let merges = data.model.merges.array(), !merges.isEmpty,
      data.normalizer.isNull(),
      data.preTokenizer.type.string() == "ByteLevel",
      data.decoder.type.string() == "ByteLevel",
      let added = data.addedTokens.array(),
      added.contains(where: {
        $0.content.string() == "<|30.00|>" && $0.id.integer() == vocabularySize - 1
      })
    else { return false }

    let post: Config = data.postProcessor
    return (post.isNull() || post.type.string() == "ByteLevel" || (
      post.type.string() == "TemplateProcessing" &&
      post.single.array()?.allSatisfy({ $0.Sequence.id.string() != "B" }) == true &&
      post.pair.array() != nil
    )) && merges.allSatisfy { merge in
      if let pair: [String] = merge.get() { return pair.count == 2 }
      if let pair: String = merge.get() { return pair.components(separatedBy: " ").count == 2 }
      return false
    }
  }

  private static var defaultDocumentsFolder: URL? {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
  }

  static func folders(
    modelFolder: URL, vocabularySize: Int? = nil, encoderSize: Int? = nil,
    documentsFolder: URL?
  ) -> [URL] {
    let managed = modelFolder.appendingPathComponent(managedFolderName, isDirectory: true)
    let candidates = repositories(modelFolder, vocabularySize: vocabularySize, encoderSize: encoderSize)
    return [managed, modelFolder] + candidates.flatMap { repository in
      let repoPath = "models/\(repository)"
      let nested = modelFolder.appendingPathComponent(repoPath, isDirectory: true)
      let migrated = modelFolder.deletingLastPathComponent().appendingPathComponent(
        repoPath, isDirectory: true)
      let original = documentsFolder?.appendingPathComponent(
        "huggingface/\(repoPath)", isDirectory: true)
      return [nested, migrated] + [original].compactMap { $0 }
    }
  }

  static func repositories(
    _ modelFolder: URL, vocabularySize: Int?, encoderSize: Int?
  ) -> [String] {
    let name = modelFolder.lastPathComponent
    let named = repository(name)
    let detected = vocabularySize.flatMap {
      detectedRepository(vocabularySize: $0, encoderSize: encoderSize)
    }
    let largeV2 = "openai/whisper-large-v2"
    let largeV1 = "openai/whisper-large"
    let aliases = [named, detected].contains(largeV2) || [named, detected].contains(largeV1)
      ? [largeV2, largeV1] : []
    let compatibleName = vocabularySize == nil || vocabularySize == self.vocabularySize(name)
      ? named : nil
    var seen = Set<String>()
    return ([detected, compatibleName].compactMap { $0 } + aliases).filter {
      seen.insert($0).inserted
    }
  }

  static func unavailable(
    _ modelFolder: URL, vocabularySize: Int?, encoderSize: Int? = nil
  ) -> LocalTranscriptionError {
    let repairable = repositories(modelFolder, vocabularySize: vocabularySize, encoderSize: encoderSize)
      .contains { WhisperTokenizerSource.source(repository: $0) != nil }
    return .tokenizerUnavailable(modelFolder, repairable: repairable)
  }

  static func repository(_ name: String) -> String? {
    // WhisperKit uses the standard large-v3 tokenizer for every large-v3 Turbo variant.
    for variant in ["large-v3", "large-v2", "large-v1", "large", "medium", "small", "base", "tiny"]
    where name.contains("whisper-\(variant)") {
      let actual = variant == "large-v1" ? "large" : variant
      let englishOnly = name.contains("whisper-\(variant).en")
      return "openai/whisper-\(actual)\(englishOnly ? ".en" : "")"
    }
    return nil
  }

  static func detectedRepository(vocabularySize: Int, encoderSize: Int?) -> String? {
    if vocabularySize == 51866 { return "openai/whisper-large-v3" }
    guard vocabularySize == 51864 || vocabularySize == 51865, let encoderSize else {
      return nil
    }
    let variants = [384: "tiny", 512: "base", 768: "small", 1024: "medium", 1280: "large-v2"]
    guard let variant = variants[encoderSize] else { return nil }
    return "openai/whisper-\(variant)\(vocabularySize == 51864 ? ".en" : "")"
  }

  static func vocabularySize(_ modelName: String) -> Int? {
    guard let repo = repository(modelName) else { return nil }
    if repo.hasSuffix("large-v3") { return 51866 }
    return repo.hasSuffix(".en") ? 51864 : 51865
  }
}

struct WhisperTokenizerModelConfig: Decodable {
  let vocabularySize: Int
  let encoderSize: Int

  enum CodingKeys: String, CodingKey {
    case vocabularySize = "vocab_size"
    case encoderSize = "d_model"
  }

  static func read(from modelFolder: URL) -> Self? {
    guard let data = try? Data(contentsOf: modelFolder.appendingPathComponent("config.json"))
    else { return nil }
    return try? JSONDecoder().decode(Self.self, from: data)
  }
}
