#if canImport(UIKit)
  import UIKit

  /// The list at the caret: a view the document owns, never first responder (D77's standing half). A system list of
  /// rows, the highlighted one drawn selected, on a panel.
  ///
  /// The look is the web's menu rebuilt (Ruling 12): the notice's material, a 13-point corner, a 1-pixel border in the
  /// separator colour, a soft shadow; the rows are the system's plain list cells, no separators.
  @MainActor
  final class CaretList: UIView, UICollectionViewDelegate {
    struct Row: Hashable, Sendable {
      let title: String
      /// The trailing text of a row (`@`'s badge, 1f.3b); nil for every `/` row.
      let secondary: String?
      let pickable: Bool
    }

    /// A row where it stands, so two rows alike are two items.
    private struct Item: Hashable, Sendable {
      let index: Int
      let row: Row
    }

    /// The list's own collection view; accessibility identifier `caretList` (Ruling 13).
    let list: UICollectionView
    /// A tap on a row that can be picked: its index in `rows`.
    var onPick: ((Int) -> Void)?
    private(set) var rows: [Row] = []
    /// The highlighted row's index in `rows`; nil when no row can be picked.
    private(set) var highlighted: Int?
    /// Snapshot applies (tests).
    private(set) var applies = 0

    private let material = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    private var dataSource: UICollectionViewDiffableDataSource<Int, Item>!
    /// One row's height by size category, measured once each.
    private var rowHeights: [UIContentSizeCategory: CGFloat] = [:]

    private static var listConfiguration: UICollectionLayoutListConfiguration {
      var configuration = UICollectionLayoutListConfiguration(appearance: .plain)
      // The web's menu has no separators; the panel is the background.
      configuration.showsSeparators = false
      configuration.backgroundColor = .clear
      return configuration
    }

    private static func makeRegistration() -> UICollectionView.CellRegistration<UICollectionViewListCell, Row> {
      UICollectionView.CellRegistration { cell, _, row in
        // Drawn here alone: the system's own update would draw a refused row enabled again.
        cell.automaticallyUpdatesContentConfiguration = false
        cell.automaticallyUpdatesBackgroundConfiguration = false
        draw(cell, row, for: cell.configurationState)
        cell.configurationUpdateHandler = { cell, state in
          guard let cell = cell as? UICollectionViewListCell else { return }
          draw(cell, row, for: state)
        }
      }
    }

    private static func draw(_ cell: UICollectionViewListCell, _ row: Row, for state: UICellConfigurationState) {
      var drawnState = state
      // A refused row is drawn as the system draws a disabled one (Ruling 5).
      if !row.pickable { drawnState.isDisabled = true }
      var content = row.secondary == nil ? UIListContentConfiguration.cell() : UIListContentConfiguration.valueCell()
      content.text = row.title
      content.secondaryText = row.secondary
      cell.contentConfiguration = content.updated(for: drawnState)
      // Clear on the panel's material, but the system's selected look for the highlighted row (Ruling 6).
      var background = UIBackgroundConfiguration.listPlainCell().updated(for: drawnState)
      if !drawnState.isSelected, !drawnState.isHighlighted { background.backgroundColor = .clear }
      cell.backgroundConfiguration = background
    }

    init() {
      list = UICollectionView(
        frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout.list(using: Self.listConfiguration))
      super.init(frame: .zero)
      layer.shadowColor = UIColor.black.cgColor
      layer.shadowOpacity = 0.15
      layer.shadowRadius = 12
      layer.shadowOffset = CGSize(width: 0, height: 4)
      material.frame = bounds
      material.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      material.layer.cornerRadius = 13
      material.layer.cornerCurve = .continuous
      material.clipsToBounds = true
      material.layer.borderWidth = 1 / max(1, traitCollection.displayScale)
      addSubview(material)
      list.frame = material.contentView.bounds
      list.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      list.backgroundColor = .clear
      list.accessibilityIdentifier = "caretList"
      // The line keeps the keyboard and its marked text: nothing here takes focus.
      list.allowsFocus = false
      list.selectionFollowsFocus = false
      list.delegate = self
      material.contentView.addSubview(list)
      let registration = Self.makeRegistration()
      dataSource = UICollectionViewDiffableDataSource(collectionView: list) { view, indexPath, item in
        view.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: item.row)
      }
      drawBorder()
      registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (self: Self, _) in
        self.drawBorder()
      }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// A layer's colour is not resolved by the traits on its own.
    private func drawBorder() {
      material.layer.borderColor = UIColor.separator.resolvedColor(with: traitCollection).cgColor
      material.layer.borderWidth = 1 / max(1, traitCollection.displayScale)
    }

    override var canBecomeFirstResponder: Bool { false }

    override func layoutSubviews() {
      super.layoutSubviews()
      layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 13).cgPath
    }

    /// Shows `rows`, applying a snapshot only when they changed; the highlight goes to the first row that can be
    /// picked.
    func show(_ rows: [Row]) {
      if rows != self.rows {
        self.rows = rows
        var snapshot = NSDiffableDataSourceSnapshot<Int, Item>()
        snapshot.appendSections([0])
        snapshot.appendItems(rows.enumerated().map { index, row in Item(index: index, row: row) })
        dataSource.apply(snapshot, animatingDifferences: false)
        applies += 1
      }
      highlighted = rows.firstIndex(where: \.pickable)
      drawHighlight()
    }

    /// The next row that can be picked that way, wrapping; the row scrolled into view as little as it can.
    func move(_ direction: LineTextView.Direction) {
      guard let current = highlighted else { return }
      let count = rows.count
      let step = direction == .down ? 1 : count - 1
      var index = current
      repeat {
        index = (index + step) % count
      } while !rows[index].pickable && index != current
      highlighted = index
      drawHighlight()
    }

    /// The highlighted row selected (the system's selected look) and in view; no row selected when none is.
    private func drawHighlight() {
      for selected in list.indexPathsForSelectedItems ?? [] { list.deselectItem(at: selected, animated: false) }
      guard let highlighted else { return }
      let indexPath = IndexPath(item: highlighted, section: 0)
      list.selectItem(at: indexPath, animated: false, scrollPosition: [])
      // Not placed yet: the first rows are in view once it is.
      guard list.bounds.height > 0 else { return }
      list.layoutIfNeeded()
      guard let row = list.layoutAttributesForItem(at: indexPath)?.frame else { return }
      let shown = list.bounds.inset(by: list.adjustedContentInset)
      var offset = list.contentOffset.y
      if row.minY < shown.minY {
        offset -= shown.minY - row.minY
      } else if row.maxY > shown.maxY {
        offset += row.maxY - shown.maxY
      }
      if abs(offset - list.contentOffset.y) > 0.5 { list.setContentOffset(CGPoint(x: 0, y: offset), animated: false) }
    }

    /// One row's height at the current traits: a system list cell holding one line, measured, cached per size
    /// category. Measured in a list of its own, as a cell outside a list takes no list row height.
    var rowHeight: CGFloat {
      let category = traitCollection.preferredContentSizeCategory
      if let known = rowHeights[category] { return known }
      let sizer = UICollectionView(
        frame: CGRect(x: 0, y: 0, width: max(bounds.width, CaretListPlacement.width), height: 400),
        collectionViewLayout: UICollectionViewCompositionalLayout.list(using: Self.listConfiguration))
      sizer.alpha = 0
      sizer.isUserInteractionEnabled = false
      sizer.accessibilityElementsHidden = true
      let registration = Self.makeRegistration()
      let source = UICollectionViewDiffableDataSource<Int, Row>(collectionView: sizer) { view, indexPath, row in
        view.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: row)
      }
      var snapshot = NSDiffableDataSourceSnapshot<Int, Row>()
      snapshot.appendSections([0])
      snapshot.appendItems([Row(title: "Task", secondary: nil, pickable: true)])
      source.apply(snapshot, animatingDifferences: false)
      insertSubview(sizer, at: 0)
      sizer.layoutIfNeeded()
      let measured = sizer.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame.height ?? 0
      sizer.removeFromSuperview()
      if measured > 0 { rowHeights[category] = measured }
      return measured
    }

    // MARK: the list's delegate

    func collectionView(_ collectionView: UICollectionView, shouldHighlightItemAt indexPath: IndexPath) -> Bool {
      takesTap(at: indexPath)
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
      takesTap(at: indexPath)
    }

    func collectionView(_ collectionView: UICollectionView, canFocusItemAt indexPath: IndexPath) -> Bool { false }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
      // The selection is the highlight's alone: the tapped row is handed on, the highlight drawn again.
      collectionView.deselectItem(at: indexPath, animated: false)
      drawHighlight()
      onPick?(indexPath.item)
    }

    private func takesTap(at indexPath: IndexPath) -> Bool {
      rows.indices.contains(indexPath.item) && rows[indexPath.item].pickable
    }
  }
#endif
