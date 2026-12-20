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
  func resolve(_ index: Int, at point: CGPoint, in geometry: KeyGeometry, fast: Bool = false) -> Int {
    guard let context, geometry.keys.indices.contains(index) else { return index }
    let source = geometry.keys[index]
    if favorsSpace, source.spec.kind == .character("."),
      let space = adjacentSpace(to: source, at: point, in: geometry) { return space }
    guard let reach = LetterReach(point: point, source: source, in: geometry),
      let sourceLetter = Self.letter(for: source)
    else { return index }

    let sourceScore = context.score(sourceLetter)
    let sourceCompletion = completionScores[sourceLetter, default: 0]
    let spread = TouchSpread(for: source, in: geometry)
    let sourceDistance = spread.distance(from: point, to: source)
    var best = (index: index, score: -CGFloat.infinity)
    var runnerUp = -CGFloat.infinity
    for (other, target) in geometry.keys.enumerated() where other != index {
      let depth = reach.depth(point, from: source, to: target, in: geometry)
      guard (0...1).contains(depth), let targetLetter = Self.letter(for: target) else { continue }
      let patternGain = context.score(targetLetter) - sourceScore
      let wordGain = likelihood[targetLetter, default: 0] - likelihood[sourceLetter, default: 0]
      let completionGain = completionScores[targetLetter, default: 0] - sourceCompletion
      // The spatial cost is a Gaussian log-likelihood ratio between the two glyph centers, so a tap
      // that leans towards the target's center is cheaper than one that only grazes its edge.
      let cost = max(0, spread.distance(from: point, to: target) - sourceDistance)
      // Soften the horizontal penalty only if the physical letter has no measured
      // support and the prefix and spelling pattern agree on the same neighbor.
      let agrees = wordGain >= 4 && likelihood[sourceLetter] == nil && patternGain >= 1
        && completionGain >= 0 && (patternGain >= 2 || completionGain > 0)
      let penalty = fast && source.row == target.row && agrees ? 0.75 * cost : cost
      let score = support(wordGain, patternGain, completionGain, cost: penalty, depth: depth)
      if score > best.score {
        runnerUp = best.score
        best = (other, score)
      } else {
        runnerUp = max(runnerUp, score)
      }
    }
    return best.score >= 2 && best.score - runnerUp >= 1 ? best.index : index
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

  /// `cost` is the extra squared distance, in score points, from the tap to the target's glyph
  /// center. `depth` still bounds the correction to the edge strip, so it only decides eligibility.
  private func support(
    _ word: Int, _ pattern: Int, _ completion: Int, cost: CGFloat, depth: CGFloat
  ) -> CGFloat {
    let grammar = max(-2, min(2, pattern))
    let boost = max(-1, min(2, completion))
    let combined = CGFloat(word) + CGFloat(grammar + boost) * 0.65
    let local = CGFloat(pattern + boost) - 0.92 * cost
    let statistical = combined - cost
    if word <= -2 { return -.infinity }
    return max(statistical, depth < 0.6 ? local : -.infinity)
  }

  private static func letter(for key: PlacedKey) -> Character? {
    guard key.spec.style == .letter, case .character(let value) = key.spec.kind,
      let letter = value.first, value.count == 1, GermanLetterContext.alphabet.contains(letter)
    else { return nil }
    return letter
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

/// How far a tap may sit from its raw key and still be a candidate for correction.
private struct LetterReach {
  let horizontal: CGFloat
  let vertical: CGFloat
  let nearX: Bool
  let nearY: Bool

  /// Nil unless the tap lies in the edge strip of the nominal slot of its raw key.
  init?(point: CGPoint, source: PlacedKey, in geometry: KeyGeometry) {
    horizontal = min(10, (source.visual.width + geometry.metrics.gap) * 0.28)
    vertical = min(11, geometry.rowHeight * 0.23)
    guard horizontal > 0, vertical > 0, source.hit.contains(point) else { return nil }
    nearX = min(point.x - source.hit.minX, source.hit.maxX - point.x) <= horizontal
    nearY = min(point.y - source.hit.minY, source.hit.maxY - point.y) <= vertical
    // Hit rectangles stretch into outer margins and the split gutter. Restrict to the nominal slot.
    let slot = source.visual.insetBy(
      dx: -geometry.metrics.gap / 2 - 0.01, dy: -geometry.metrics.verticalGap / 2 - 0.01)
    guard nearX || nearY, slot.contains(point) else { return nil }
  }

  /// Distance into the strip, as a fraction of its width. Anything outside 0...1 is out of reach.
  func depth(
    _ point: CGPoint, from source: PlacedKey, to target: PlacedKey, in geometry: KeyGeometry
  ) -> CGFloat {
    if target.row == source.row {
      return nearX
        ? Self.horizontalDepth(point, from: source, to: target, in: geometry) / horizontal
        : .infinity
    }
    return nearY
      ? Self.verticalDepth(point, from: source, to: target, in: geometry) / vertical : .infinity
  }

  private static func horizontalDepth(
    _ point: CGPoint, from source: PlacedKey, to target: PlacedKey, in geometry: KeyGeometry
  ) -> CGFloat {
    // The seam between two rows belongs to both neighbours of a key, so a tap there may lean sideways.
    let seam = geometry.metrics.verticalGap / 2
    guard point.y >= source.visual.minY - seam, point.y <= source.visual.maxY + seam else {
      return .infinity
    }
    let right = target.visual.midX > source.visual.midX
    let gap =
      right ? target.visual.minX - source.visual.maxX : source.visual.minX - target.visual.maxX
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
}

/// An anisotropic Gaussian model of where a thumb lands around the glyph it aims at. It follows the key
/// pitch and row height, but a thumb does not grow with the very wide keys of a split layout.
private struct TouchSpread {
  private static let widestSpread: CGFloat = 11
  private let sigmaX: CGFloat
  private let sigmaY: CGFloat

  init(for key: PlacedKey, in geometry: KeyGeometry) {
    sigmaX = min(Self.widestSpread, 0.19 * (key.visual.width + geometry.metrics.gap))
    // At 23% of a row from the seam, preserve the six-point cost of a
    // straight vertical correction. Staggered keys also pay for lateral offset.
    sigmaY = 0.196 * geometry.rowHeight
  }

  /// Half the squared distance to the glyph center, in units of the spread.
  func distance(from point: CGPoint, to key: PlacedKey) -> CGFloat {
    let horizontal = (point.x - key.visual.midX) / sigmaX
    let vertical = (point.y - key.visual.midY) / sigmaY
    return (horizontal * horizontal + vertical * vertical) / 2
  }
}
