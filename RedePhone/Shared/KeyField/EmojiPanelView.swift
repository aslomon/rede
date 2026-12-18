import UIKit

/// Horizontally scrolling emoji grid above the bottom row of keys.
@MainActor
final class EmojiPanelView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
  var onSelect: (String) -> Void = { _ in }
  var onCategoryChange: (Int) -> Void = { _ in }

  private static let rowCount = 3
  private let layout = UICollectionViewFlowLayout()
  private lazy var collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
  /// Items padded to full columns so every category starts at the top of a column.
  private let items: [String]
  private let categoryStarts: [Int]
  private var reportedCategory = 0

  override init(frame: CGRect) {
    var flat: [String] = []
    var starts: [Int] = []
    for category in EmojiCatalog.categories {
      starts.append(flat.count / Self.rowCount)
      flat.append(contentsOf: category.emoji)
      while flat.count % Self.rowCount != 0 { flat.append("") }
    }
    items = flat
    categoryStarts = starts
    super.init(frame: frame)
    layout.scrollDirection = .horizontal
    layout.minimumLineSpacing = 0
    layout.minimumInteritemSpacing = 0
    layout.sectionInset = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
    collection.backgroundColor = .clear
    collection.showsHorizontalScrollIndicator = false
    collection.delaysContentTouches = false
    collection.dataSource = self
    collection.delegate = self
    collection.register(EmojiCell.self, forCellWithReuseIdentifier: EmojiCell.identifier)
    addSubview(collection)
    isHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  override func layoutSubviews() {
    super.layoutSubviews()
    collection.frame = bounds
    let side = floor(bounds.height / CGFloat(Self.rowCount))
    guard side > 0, layout.itemSize.height != side else { return }
    layout.itemSize = CGSize(width: side, height: side)
    layout.invalidateLayout()
  }

  func scrollToCategory(_ index: Int) {
    guard categoryStarts.indices.contains(index) else { return }
    let originX = CGFloat(categoryStarts[index]) * layout.itemSize.width
    collection.setContentOffset(
      CGPoint(x: originX, y: 0), animated: !UIAccessibility.isReduceMotionEnabled)
    reportedCategory = index
    onCategoryChange(index)
  }

  // MARK: Data source

  func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int)
    -> Int { items.count }

  func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath)
    -> UICollectionViewCell {
    let cell = collectionView.dequeueReusableCell(
      withReuseIdentifier: EmojiCell.identifier, for: indexPath)
    (cell as? EmojiCell)?.configure(items[indexPath.item])
    return cell
  }

  func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath)
    -> Bool {
    !items[indexPath.item].isEmpty
  }

  func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
    collectionView.deselectItem(at: indexPath, animated: false)
    let value = items[indexPath.item]
    if !value.isEmpty { onSelect(value) }
  }

  func scrollViewDidScroll(_ scrollView: UIScrollView) {
    let column = Int((scrollView.contentOffset.x / max(layout.itemSize.width, 1)).rounded())
    let category = categoryStarts.lastIndex { $0 <= column } ?? 0
    guard category != reportedCategory else { return }
    reportedCategory = category
    onCategoryChange(category)
  }
}

private final class EmojiCell: UICollectionViewCell {
  static let identifier = "emoji"
  private let label = UILabel()

  override init(frame: CGRect) {
    super.init(frame: frame)
    label.textAlignment = .center
    label.font = .systemFont(ofSize: 28)
    label.adjustsFontSizeToFitWidth = true
    label.minimumScaleFactor = 0.6
    contentView.addSubview(label)
    contentView.layer.cornerRadius = 9
    contentView.layer.cornerCurve = .continuous
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  override func layoutSubviews() {
    super.layoutSubviews()
    label.frame = contentView.bounds.insetBy(dx: 2, dy: 2)
  }

  override var isHighlighted: Bool {
    didSet { contentView.backgroundColor = isHighlighted ? KeyPalette.letterFill : .clear }
  }

  func configure(_ emoji: String) {
    label.text = emoji
    isAccessibilityElement = !emoji.isEmpty
    accessibilityLabel = emoji
    accessibilityTraits = .keyboardKey
  }
}
