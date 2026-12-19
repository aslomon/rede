import CoreGraphics

/// A local hint for ambiguous taps. Callers decide whether a touch is an ordinary letter tap.
struct LetterPrediction: Equatable, Sendable {
  static let none = Self()

  private let context: GermanLetterContext?
  private let likelihood: [Character: Int]
  private let completionScores: [Character: Int]
  private let favorsSpace: Bool

  private init() {
    context = nil
    likelihood = [:]
    completionScores = [:]
    favorsSpace = false
  }

  init(prefix: String, language: String, candidates: [String], favorsSpace: Bool = false) {
    let languageCode = language.split(maxSplits: 1) { $0 == "-" || $0 == "_" }.first
    guard languageCode?.lowercased() == "de", !prefix.isEmpty else {
      self = .none
      return
    }

    context = GermanLetterContext(prefix: prefix)
    likelihood = GermanTouchWeights.shared.scores(for: prefix)
    completionScores = Self.completionScores(for: prefix, candidates: candidates)
    self.favorsSpace = favorsSpace
  }

  /// The index and biased point come from the same raw hit test.
  func resolve(_ index: Int, at point: CGPoint, in geometry: KeyGeometry) -> Int {
    guard let context, geometry.keys.indices.contains(index) else { return index }
    let source = geometry.keys[index]
    if favorsSpace, source.spec.kind == .character("."),
      let space = adjacentSpace(to: source, at: point, in: geometry) { return space }
    let horizontal = min(10, (source.visual.width + geometry.metrics.gap) * 0.28)
    let vertical = min(11, geometry.rowHeight * 0.23)
    guard horizontal > 0, vertical > 0, source.hit.contains(point) else { return index }

    let nearX = min(point.x - source.hit.minX, source.hit.maxX - point.x) <= horizontal
    let nearY = min(point.y - source.hit.minY, source.hit.maxY - point.y) <= vertical
    guard nearX || nearY, Self.isInKeySlot(point, on: source, in: geometry),
      let sourceLetter = Self.letter(for: source)
    else { return index }

    let sourceScore = context.score(sourceLetter)
    let sourceCompletion = completionScores[sourceLetter, default: 0]
    var best = (index: index, score: -CGFloat.infinity)
    var runnerUp = -CGFloat.infinity
    for (other, target) in geometry.keys.enumerated() where other != index {
      let depth = target.row == source.row
        ? (nearX ? Self.horizontalDepth(point, from: source, to: target, in: geometry) / horizontal : .infinity)
        : (nearY ? Self.verticalDepth(point, from: source, to: target, in: geometry) / vertical : .infinity)
      guard (0...1).contains(depth), let targetLetter = Self.letter(for: target) else { continue }
      let patternGain = context.score(targetLetter) - sourceScore
      let wordGain = likelihood[targetLetter, default: 0] - likelihood[sourceLetter, default: 0]
      let completionGain = completionScores[targetLetter, default: 0] - sourceCompletion
      // The spatial cost grows towards the center. Only a strong prefix can
      // expand a key the full distance, never an isolated system suggestion.
      let score = support(wordGain, patternGain, completionGain, depth: depth)
      if score > best.score {
        runnerUp = best.score
        best = (other, score)
      } else {
        runnerUp = max(runnerUp, score)
      }
    }
    return best.score >= 2.5 && best.score - runnerUp >= 1 ? best.index : index
  }

  /// Only the seam shared by the period and space can count as a word break.
  private func adjacentSpace(to source: PlacedKey, at point: CGPoint, in geometry: KeyGeometry) -> Int? {
    guard source.hit.contains(point), source.visual.minY...source.visual.maxY ~= point.y,
      point.x - source.hit.minX <= min(4, source.hit.width * 0.12) else { return nil }
    return geometry.keys.firstIndex {
      $0.row == source.row && $0.spec.kind == .space &&
        abs($0.visual.maxX + geometry.metrics.gap - source.visual.minX) < 0.01
    }
  }

  private func support(_ word: Int, _ pattern: Int, _ completion: Int, depth: CGFloat) -> CGFloat {
    let grammar = max(-2, min(2, pattern))
    let boost = max(-1, min(2, completion))
    let combined = CGFloat(word) + CGFloat(grammar + boost) * 0.65
    let local = CGFloat(pattern + boost) - 5.5 * depth
    let statistical = combined - 6.0 * depth
    if word <= -2 { return -.infinity }
    return max(statistical, depth < 0.6 ? local : -.infinity)
  }

  private static func letter(for key: PlacedKey) -> Character? {
    guard key.spec.style == .letter, case .character(let value) = key.spec.kind,
      let letter = value.first, value.count == 1, GermanLetterContext.alphabet.contains(letter)
    else { return nil }
    return letter
  }

  /// Hit rectangles stretch into outer margins and the split gutter. Restrict prediction to the nominal key slot.
  private static func isInKeySlot(
    _ point: CGPoint, on source: PlacedKey, in geometry: KeyGeometry
  ) -> Bool {
    let slot = source.visual.insetBy(
      dx: -geometry.metrics.gap / 2 - 0.01, dy: -geometry.metrics.verticalGap / 2 - 0.01)
    return slot.contains(point)
  }

  private static func horizontalDepth(
    _ point: CGPoint, from source: PlacedKey, to target: PlacedKey, in geometry: KeyGeometry
  ) -> CGFloat {
    guard point.y >= source.visual.minY, point.y <= source.visual.maxY else { return .infinity }
    let right = target.visual.midX > source.visual.midX
    let gap = right ? target.visual.minX - source.visual.maxX : source.visual.minX - target.visual.maxX
    // A real horizontal neighbor has the normal visual gap, even in a staggered or split layout.
    guard abs(gap - geometry.metrics.gap) <= 0.01 else { return .infinity }
    return right ? source.hit.maxX - point.x : point.x - source.hit.minX
  }

  private static func verticalDepth(
    _ point: CGPoint, from source: PlacedKey, to target: PlacedKey, in geometry: KeyGeometry
  ) -> CGFloat {
    guard abs(source.row - target.row) == 1 else { return .infinity }
    let slotPadding = geometry.metrics.gap / 2
    let left = max(source.visual.minX, target.visual.minX) - slotPadding
    let right = min(source.visual.maxX, target.visual.maxX) + slotPadding
    guard point.x >= left, point.x <= right else { return .infinity }
    return target.row > source.row ? source.hit.maxY - point.y : point.y - source.hit.minY
  }

  private static func completionScores(for prefix: String, candidates: [String]) -> [Character: Int] {
    guard !candidates.isEmpty, prefix.utf8.prefix(129).count <= 128 else { return [:] }
    let word = prefix.lowercased()
    let prefixLength = word.count
    guard (2...40).contains(prefixLength), word.allSatisfy(GermanLetterContext.alphabet.contains)
    else { return [:] }

    var seen: Set<String> = []
    var counts: [Character: Int] = [:]
    for candidate in candidates.prefix(12) {
      guard candidate.utf8.prefix(129).count <= 128 else { continue }
      let completion = candidate.lowercased()
      guard completion.hasPrefix(word),
        let letter = completion.dropFirst(prefixLength).first,
        GermanLetterContext.alphabet.contains(letter), seen.insert(completion).inserted
      else { continue }
      counts[letter, default: 0] += 1
    }
    // Rival continuations keep their support. A unanimous completion can supply a very small nudge.
    return counts.mapValues { count in
      if counts.count > 1 || prefixLength == 2 { return 2 }
      return count == 1 ? 3 : 4
    }
  }
}
