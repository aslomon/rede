import CoreGraphics

struct PlacedKey {
  let spec: KeySpec
  let row: Int
  /// Drawn rectangle (with the thin visual gap).
  var visual: CGRect
  /// Hit rectangles partition the row. The additional split check excludes the central gutter.
  var hit: CGRect
}

/// Pure layout engine: rows in, frames out. No UIKit, so it can be dumped and checked offline.
struct KeyGeometry {
  private(set) var keys: [PlacedKey] = []
  private var rowKeyIndices: [[Int]] = []
  private(set) var rowHeight: CGFloat = 0
  private(set) var metrics = Metrics.standard
  private var top: CGFloat = 0
  private var size: CGSize = .zero
  private var split = false

  static let empty = KeyGeometry()

  init() {}

  init(rows: [RowSpec], size: CGSize, split: Bool, metrics: Metrics = .standard) {
    self.size = size
    self.split = split
    self.metrics = metrics
    self.top = metrics.topInset
    let innerHeight = size.height - metrics.topInset - metrics.bottomInset
    rowHeight = innerHeight / CGFloat(max(rows.count, 1))
    for (rowIndex, row) in rows.enumerated() {
      let indices = place(
        row, rowIndex: rowIndex, rowCount: rows.count, split: split, metrics: metrics)
      rowKeyIndices.append(indices)
    }
  }

  /// Visual gaps belong to the nearest key. The open space between split clusters stays inert.
  func keyIndex(at point: CGPoint) -> Int? {
    guard !rowKeyIndices.isEmpty, rowHeight > 0 else { return nil }
    let row = min(
      max(Int(((point.y - top) / rowHeight).rounded(.down)), 0), rowKeyIndices.count - 1)
    let candidates = rowKeyIndices[row]
    guard !candidates.isEmpty else { return nil }
    for index in candidates where point.x >= keys[index].hit.minX && point.x < keys[index].hit.maxX {
      if split, abs(point.x - keys[index].visual.midX) > max(38, keys[index].visual.width * 0.6) {
        return nil
      }
      return index
    }
    return point.x < size.width / 2 ? candidates.first : candidates.last
  }

  /// Same as `keyIndex(at:)`, but a finger already on `current` keeps it until it is clearly past the edge.
  /// This is hysteresis on geometry only: a thumb rolling over a boundary does not flip the key.
  func keyIndex(at point: CGPoint, preferring current: Int?) -> Int? {
    if let current, keys.indices.contains(current) {
      let key = keys[current]
      let slackX = key.visual.width * KeyMetrics.stickyX
      let slackY = rowHeight * KeyMetrics.stickyY
      if key.hit.insetBy(dx: -slackX, dy: -slackY).contains(point) { return current }
    }
    return keyIndex(at: point)
  }

  struct Metrics: Equatable {
    var margin: CGFloat
    var gap: CGFloat
    var verticalGap: CGFloat
    var topInset: CGFloat
    var bottomInset: CGFloat
    var splitGapFraction: CGFloat
    var cornerRadius: CGFloat

    static let standard = Metrics(
      margin: KeyMetrics.sideMargin, gap: KeyMetrics.horizontalGap,
      verticalGap: KeyMetrics.verticalGap,
      topInset: KeyMetrics.topInset, bottomInset: KeyMetrics.bottomInset,
      splitGapFraction: KeyMetrics.splitGapFraction, cornerRadius: KeyMetrics.cornerRadius)

    static let large = Metrics(
      margin: KeyMetrics.largeSideMargin, gap: KeyMetrics.largeHorizontalGap,
      verticalGap: KeyMetrics.largeVerticalGap,
      topInset: KeyMetrics.topInset, bottomInset: KeyMetrics.bottomInset,
      splitGapFraction: KeyMetrics.splitGapFraction, cornerRadius: KeyMetrics.largeCornerRadius)
  }

  private struct Cluster {
    let items: ArraySlice<KeySpec>
    let origin: CGFloat
    let width: CGFloat
  }

  // MARK: Placement

  private mutating func place(
    _ row: RowSpec, rowIndex: Int, rowCount: Int, split: Bool, metrics: Metrics
  ) -> [Int] {
    let rowTop = top + CGFloat(rowIndex) * rowHeight
    let visualY = rowTop + metrics.verticalGap / 2
    let visualHeight = rowHeight - metrics.verticalGap
    let hitMinY = rowIndex == 0 ? 0 : rowTop
    let hitMaxY = rowIndex == rowCount - 1 ? size.height : rowTop + rowHeight

    let clusters = clusters(for: row, split: split, metrics: metrics)
    var placed: [PlacedKey] = []
    for cluster in clusters {
      let totalWeight = cluster.items.reduce(0) { $0 + $1.weight }
      guard totalWeight > 0 else { continue }
      var cursor = cluster.origin
      for spec in cluster.items {
        let slotWidth = spec.weight / totalWeight * cluster.width
        defer { cursor += slotWidth }
        guard !spec.isSpacer else { continue }
        let visual = CGRect(
          x: cursor + metrics.gap / 2, y: visualY, width: slotWidth - metrics.gap,
          height: visualHeight)
        placed.append(PlacedKey(spec: spec, row: rowIndex, visual: visual, hit: visual))
      }
    }

    // Hit rectangles: contiguous partition of the row, split at the midpoint between neighbours.
    for index in placed.indices {
      let leading = index == 0 ? 0 : (placed[index - 1].visual.maxX + placed[index].visual.minX) / 2
      let trailing =
        index == placed.count - 1
        ? size.width : (placed[index].visual.maxX + placed[index + 1].visual.minX) / 2
      placed[index].hit = CGRect(
        x: leading, y: hitMinY, width: trailing - leading, height: hitMaxY - hitMinY)
    }
    let start = keys.count
    keys.append(contentsOf: placed)
    return Array(start..<keys.count)
  }

  private func clusters(for row: RowSpec, split: Bool, metrics: Metrics) -> [Cluster] {
    let usable = size.width - 2 * metrics.margin
    var clusters: [Cluster] = []
    if split, let splitAfter = row.splitAfter {
      // One key unit for every row: clusters hug the outer edges, the gap absorbs the rest.
      let gapWidth = usable * metrics.splitGapFraction
      let leftItems = row.items.prefix(splitAfter)
      let rightItems = row.items.dropFirst(splitAfter)
      let leftWeight = leftItems.reduce(0) { $0 + $1.weight }
      let rightWeight = rightItems.reduce(0) { $0 + $1.weight }
      // Keep every row on the same grid, leaving the central fold free even
      // when one side has an extra letter. A full half-row may approach the fold.
      let units = max(1, leftWeight + rightWeight, 2 * row.unitFloor)
      let foldLimit = (usable / 2 - 12) / max(1, leftWeight, rightWeight)
      let unit = min(68, (usable - gapWidth) / units, foldLimit)
      let leftWidth = leftWeight * unit
      let rightWidth = rightWeight * unit
      clusters = [
        Cluster(items: leftItems, origin: metrics.margin, width: leftWidth),
        Cluster(items: rightItems, origin: metrics.margin + usable - rightWidth, width: rightWidth)
      ]
    } else {
      clusters = [Cluster(items: row.items[...], origin: metrics.margin, width: usable)]
    }

    return clusters
  }
}
