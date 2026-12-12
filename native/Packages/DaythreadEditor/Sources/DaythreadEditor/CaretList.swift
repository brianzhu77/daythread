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
      /// The line under the title (the hint row's); drawn as the system's subtitle cell, read as the row's value.
      var subtitle: String? = nil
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
    /// Times the scroll indicators were flashed (tests).
    private(set) var indicatorFlashes = 0
    /// A flash asked for, made at the next layout, once the list has its frame and its rows.
    private var flashWanted = false
    /// Measuring lists built in the process (tests).
    private(set) static var measuringListsBuilt = 0
    /// Measures run in the process, in a list built for them or kept from before (tests).
    private(set) static var measuresRun = 0

    /// The measuring list kept between measures, for the traits and width it was built at: building one is most of a
    /// measure's cost, and a date he types is measured on its keystroke (P18, P19).
    @MainActor
    private final class MeasuringList {
      let list: UICollectionView
      let source: UICollectionViewDiffableDataSource<Int, Item>
      let traits: Traits
      let width: CGFloat

      init(traits: Traits, width: CGFloat) {
        list = UICollectionView(
          frame: CGRect(x: 0, y: 0, width: width, height: 1000),
          collectionViewLayout: UICollectionViewCompositionalLayout.list(using: CaretList.listConfiguration))
        list.alpha = 0
        list.isUserInteractionEnabled = false
        list.accessibilityElementsHidden = true
        let registration = CaretList.makeRegistration()
        source = UICollectionViewDiffableDataSource<Int, Item>(collectionView: list) { view, indexPath, item in
          view.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: item.row)
        }
        self.traits = traits
        self.width = width
      }
    }

    private static var keptMeasuringList: MeasuringList?

    /// Lets the kept measuring list go: no list at the caret is shown, or the heights were forgotten.
    static func dropMeasuringList() {
      keptMeasuringList = nil
    }

    private let material = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    private var dataSource: UICollectionViewDiffableDataSource<Int, Item>!
    /// The shown rows' height as laid out, for the traits and width it was summed at; nil when the rows change.
    private var shownRowsHeight: (traits: Traits, width: CGFloat, height: CGFloat)?

    /// What a row's measured height depends on besides its width and words (a list cell's margins differ by
    /// horizontal size class; a height is rounded to the display's pixels).
    private struct Traits: Hashable {
      let category: UIContentSizeCategory
      let legibilityWeight: UILegibilityWeight
      let horizontalSizeClass: UIUserInterfaceSizeClass
      let displayScale: CGFloat
    }

    private struct LaidOut: Hashable {
      let traits: Traits
      let width: CGFloat
      let title: String
      let secondary: String?
      let subtitle: String?
    }

    /// Each row's height as laid out, measured once for the process: every screen's list shares them (R19), so a
    /// new screen's first `/` builds no measuring list for a size, weight, size class, scale and width already
    /// measured, and a date he typed before builds none when it shows again. Every row is measured as itself (P18:
    /// no sizing row's wrap matches every real row's), so the `@` list's dates would grow it without end: it is
    /// capped at `measuredHeightsCap` (`remember`).
    private static var laidOutHeights: [LaidOut: CGFloat] = [:]

    /// The most heights kept. Far above what one size's `/` list and a day's dates need (ten rows and the unit, a
    /// few dozen dates), and a dictionary that size costs nothing to keep or to drop.
    static let measuredHeightsCap = 256

    /// The measured heights kept for the process (tests).
    static var measuredHeightsCount: Int { laidOutHeights.count }

    /// Keeps `heights`: when they would take the store past its cap, the whole store is forgotten first and only
    /// `heights` kept (the shown rows and the unit; other rows shown again are measured again, once).
    private static func remember(_ heights: [LaidOut: CGFloat]) {
      let added = heights.keys.filter { laidOutHeights[$0] == nil }.count
      if laidOutHeights.count + added > measuredHeightsCap { laidOutHeights = [:] }
      laidOutHeights.merge(heights) { _, new in new }
    }

    /// Empties the shared heights (tests that count the measuring lists).
    static func forgetMeasuredHeights() {
      laidOutHeights = [:]
      keptMeasuringList = nil
    }

    private var traits: Traits {
      Traits(
        category: traitCollection.preferredContentSizeCategory, legibilityWeight: traitCollection.legibilityWeight,
        horizontalSizeClass: traitCollection.horizontalSizeClass, displayScale: traitCollection.displayScale)
    }

    private static var listConfiguration: UICollectionLayoutListConfiguration {
      var configuration = UICollectionLayoutListConfiguration(appearance: .plain)
      // The web's menu has no separators; the panel is the background.
      configuration.showsSeparators = false
      configuration.backgroundColor = .clear
      return configuration
    }

    /// A row for VoiceOver: its title, a button, not enabled when refused, selected when highlighted (Rulings 5 and 6),
    /// read off the cell's state whenever VoiceOver asks. The `@` list's hint is no choice but words to read: static
    /// text, its subtitle the value (1f.3b's Ruling 4).
    private final class RowCell: UICollectionViewListCell {
      var row: Row?

      override var accessibilityLabel: String? {
        get { row?.title }
        set {}
      }

      override var accessibilityValue: String? {
        get { row?.secondary ?? row?.subtitle }
        set {}
      }

      override var accessibilityTraits: UIAccessibilityTraits {
        get {
          if row?.subtitle != nil { return .staticText }
          var traits: UIAccessibilityTraits = .button
          if row?.pickable == false { traits.insert(.notEnabled) }
          if isSelected { traits.insert(.selected) }
          return traits
        }
        set {}
      }
    }

    private static func makeRegistration() -> UICollectionView.CellRegistration<RowCell, Row> {
      UICollectionView.CellRegistration { cell, _, row in
        cell.row = row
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
      var content: UIListContentConfiguration
      if let subtitle = row.subtitle {
        // The hint (Ruling 4): the system's subtitle cell, drawn disabled as a row that cannot be picked is.
        content = .subtitleCell()
        content.secondaryText = subtitle
      } else {
        content = row.secondary == nil ? .cell() : .valueCell()
        content.secondaryText = row.secondary
      }
      content.text = row.title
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
      addSubview(material)
      list.frame = material.contentView.bounds
      list.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      list.backgroundColor = .clear
      list.accessibilityIdentifier = "caretList"
      // The line keeps the keyboard and its marked text: nothing here takes focus.
      list.allowsFocus = false
      list.selectionFollowsFocus = false
      // A tap on the status bar scrolls only when one scroll view on screen asks for it: the page's, never the panel's.
      list.scrollsToTop = false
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
      if flashWanted {
        flashWanted = false
        guard !isHidden else { return }
        list.layoutIfNeeded()
        list.flashScrollIndicators()
        indicatorFlashes += 1
      }
    }

    /// The scroll indicators flashed once at the next layout (R22): the system's hint that the list holds rows it
    /// does not show.
    func flashIndicators() {
      flashWanted = true
      setNeedsLayout()
    }

    /// How `show` places the highlight.
    enum Highlight: Equatable {
      /// The first row that can be picked (Ruling 6 of 1f.2: a new query).
      case first
      /// Kept while the rows' words are the same (a redraw of the same query).
      case kept
      /// Kept while the rows' titles are the same, in order (the width crossed 900 points: only the badges changed).
      case keptByTitle
    }

    /// Shows `rows`, applying a snapshot only when they changed, and places the highlight as `highlight` says; a kept
    /// highlight stays where he moved it only while that row can still be picked.
    func show(_ rows: [Row], highlight: Highlight = .first) {
      let same =
        switch highlight {
        case .first: false
        case .kept: Self.sameWords(rows, self.rows)
        case .keptByTitle: rows.map(\.title) == self.rows.map(\.title)
        }
      let kept = same && highlighted.map { rows[$0].pickable } == true
      if rows != self.rows {
        self.rows = rows
        shownRowsHeight = nil
        var snapshot = NSDiffableDataSourceSnapshot<Int, Item>()
        snapshot.appendSections([0])
        snapshot.appendItems(rows.enumerated().map { index, row in Item(index: index, row: row) })
        dataSource.apply(snapshot, animatingDifferences: false)
        applies += 1
      }
      if !kept { highlighted = rows.firstIndex(where: \.pickable) }
      drawHighlight()
    }

    private static func sameWords(_ one: [Row], _ other: [Row]) -> Bool {
      one.count == other.count
        && zip(one, other).allSatisfy {
          $0.title == $1.title && $0.secondary == $1.secondary && $0.subtitle == $1.subtitle
        }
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

    /// One row's height at the current traits: a system list cell holding one short word, measured once per size
    /// category and weight for the process. The unit of the caps (two and a half rows at the accessibility sizes).
    var rowHeight: CGFloat {
      let unit = unitKey
      if let known = Self.laidOutHeights[unit] { return known }
      let measured = measure([Self.unitRow], width: CaretListPlacement.width).first ?? 0
      if measured > 0 { Self.remember([unit: measured]) }
      return measured
    }

    private static let unitRow = Row(title: "Task", secondary: nil, pickable: true)

    private var unitKey: LaidOut {
      LaidOut(
        traits: traits, width: CaretListPlacement.width, title: Self.unitRow.title, secondary: Self.unitRow.secondary,
        subtitle: nil)
    }

    /// The shown rows' height laid out `width` wide at the current traits: at the accessibility sizes a title can wrap
    /// (`Numbered List` measured two lines from the third of them in 280 points) and make its row taller than
    /// `rowHeight`. Each row is measured once per size category, weight, scale and width for the process (while the
    /// store keeps it); the sum is kept while the rows stay.
    func rowsHeight(width: CGFloat) -> CGFloat {
      let traits = traits
      if let shown = shownRowsHeight, shown.traits == traits, shown.width == width { return shown.height }
      func key(_ row: Row) -> LaidOut {
        LaidOut(traits: traits, width: width, title: row.title, secondary: row.secondary, subtitle: row.subtitle)
      }
      var missing: [Row] = []
      for row in rows
      where Self.laidOutHeights[key(row)] == nil && !missing.contains(where: { key($0) == key(row) }) {
        missing.append(row)
      }
      // The unit row is measured 280 wide: at that width, with rows to measure anyway, in the same list (a new size or
      // scale builds one measuring list, not two).
      if !missing.isEmpty, width == CaretListPlacement.width, Self.laidOutHeights[unitKey] == nil,
        !missing.contains(where: { key($0) == unitKey })
      {
        missing.append(Self.unitRow)
      }
      // The shown rows' heights, those stored and those measured now, are read before the batch is kept and kept with
      // it: past the cap the store is forgotten, and these rows must be neither lost nor summed at the unit's height.
      var heights: [LaidOut: CGFloat] = [:]
      for row in rows { heights[key(row)] = Self.laidOutHeights[key(row)] }
      if !missing.isEmpty {
        if let unit = Self.laidOutHeights[unitKey] { heights[unitKey] = unit }
        for (row, height) in zip(missing, measure(missing, width: width)) where height > 0 { heights[key(row)] = height }
        Self.remember(heights)
      }
      let height = rows.reduce(0) { $0 + (heights[key($1)] ?? rowHeight) }
      shownRowsHeight = (traits, width, height)
      return height
    }

    /// `rows` laid out by the system in a list of their own `width` wide (a lone cell fits to a meaningless height),
    /// tall enough that every row is laid out rather than estimated. The list is kept for the next measure at the same
    /// traits and width, and its rows are loaded afresh each time, so no height is carried from the rows before.
    private func measure(_ rows: [Row], width: CGFloat) -> [CGFloat] {
      let traits = traits
      let sizer: MeasuringList
      if let kept = Self.keptMeasuringList, kept.traits == traits, kept.width == width {
        sizer = kept
      } else {
        sizer = MeasuringList(traits: traits, width: width)
        Self.keptMeasuringList = sizer
        Self.measuringListsBuilt += 1
      }
      Self.measuresRun += 1
      sizer.list.frame = CGRect(x: 0, y: 0, width: width, height: CGFloat(rows.count) * 1000)
      var snapshot = NSDiffableDataSourceSnapshot<Int, Item>()
      snapshot.appendSections([0])
      snapshot.appendItems(rows.enumerated().map { index, row in Item(index: index, row: row) })
      sizer.source.applySnapshotUsingReloadData(snapshot)
      insertSubview(sizer.list, at: 0)
      sizer.list.layoutIfNeeded()
      let heights = rows.indices.map { index in
        sizer.list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame.height ?? 0
      }
      sizer.list.removeFromSuperview()
      return heights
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
