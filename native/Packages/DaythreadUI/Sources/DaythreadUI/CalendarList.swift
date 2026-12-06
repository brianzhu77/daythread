#if canImport(UIKit)
  import DaythreadCore
  import SwiftUI
  import UIKit

  /// The Calendar list (§16.3, §16.9): a plain list, no separators, nothing pinned. Its first section holds the three
  /// controls; then a section per day: its header, its card, its history row, its rows, each an item. Only a header or
  /// a card is tapped, and a tap is reported (`onSelect`) and leaves nothing selected; the rows are read-only.
  @MainActor
  final class CalendarList: NSObject, UICollectionViewDelegate {
    enum Section: Hashable { case controls, day(LocalDate) }

    /// A row's identity: its day and its to-do; `==` and `hash` read the task id's code units.
    struct RowID: Hashable {
      let date: LocalDate
      let taskId: String

      static func == (lhs: RowID, rhs: RowID) -> Bool {
        lhs.date == rhs.date && lhs.taskId.utf8.elementsEqual(rhs.taskId.utf8)
      }

      func hash(into hasher: inout Hasher) {
        hasher.combine(date)
        hasher.combine(taskId.utf8.count)
        for unit in taskId.utf8 { hasher.combine(unit) }
      }
    }

    enum Item: Hashable { case controls, header(LocalDate), card(LocalDate), history(LocalDate), row(RowID) }

    struct Controls: Equatable {
      var showsToday: Bool
      var canGoEarlier: Bool
      var canGoLater: Bool
    }

    let collectionView: UICollectionView
    private(set) var days: CalendarDays?
    /// Each row of `days` by its identity, with its day's quietness: a cell finds its row in one lookup. Replaced with
    /// `days` on every `apply`, so no cell is drawn from a row of days no longer held.
    private var shownRows: [RowID: (row: CalendarTasks.Row, quiet: Bool)] = [:]
    /// A change reconfigures the controls' item alone.
    var controls = Controls(showsToday: false, canGoEarlier: true, canGoLater: true) {
      didSet { if controls != oldValue { reconfigure([.controls]) } }
    }
    /// The items the last `apply` (or a change of `controls`) reconfigured in place (tests).
    private(set) var reconfigured: [Item] = []
    /// The items the last text size or Bold Text change redrew (tests).
    private(set) var reconfiguredForTraits: [Item] = []
    /// How many times `apply` built and applied a new snapshot (tests).
    private(set) var snapshotsApplied = 0
    /// How many row comparisons and row lookups `apply` has made, all told (tests: its work is linear in the rows).
    private(set) var rowsCompared = 0
    /// How many rows `look(of:)` has examined to find the rows it was asked for, all told (tests: one a look).
    private(set) var rowsExaminedForLooks = 0
    var onEarlier: (() -> Void)?
    var onLater: (() -> Void)?
    var onToday: (() -> Void)?
    /// A header or a card tapped: its item.
    var onSelect: ((Item) -> Void)?

    private(set) var dataSource: UICollectionViewDiffableDataSource<Section, Item>!

    override init() {
      collectionView = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
      super.init()
      collectionView.collectionViewLayout = makeLayout()
      collectionView.allowsSelection = true
      collectionView.delegate = self
      dataSource = makeDataSource()
      // A header's and a card's fonts and a row's look (where the tag goes) are read from the text size when an item
      // is configured, so every item is drawn again when it changes.
      collectionView.registerForTraitChanges([
        UITraitPreferredContentSizeCategory.self, UITraitLegibilityWeight.self,
      ]) { [weak self] (_: UICollectionView, _: UITraitCollection) in
        self?.reconfigureForTraits()
      }
    }

    /// Every item, in place; recorded apart from `apply`'s redraws (the first layout in a window is one).
    private func reconfigureForTraits() {
      var snapshot = dataSource.snapshot()
      let items = snapshot.itemIdentifiers
      reconfiguredForTraits = items
      guard !items.isEmpty else { return }
      snapshot.reconfigureItems(items)
      dataSource.apply(snapshot, animatingDifferences: false)
    }

    // MARK: Applying

    /// The controls' section, then a section per day: its header, its card, its history row, its rows. The same items in
    /// the same places: the shown snapshot reconfigures each item whose day's part changed (every header on another
    /// today) and builds no snapshot; otherwise one new snapshot.
    func apply(_ days: CalendarDays) {
      let previous = self.days
      self.days = days
      let (items, rows) = Self.items(of: days)
      shownRows = rows
      let shown = dataSource.snapshot()
      let changed = previous.map { Self.changedItems(from: $0, to: days, rowsCompared: &rowsCompared) } ?? []
      // The same items in the same places: no new snapshot is built; the shown one redraws the changed items alone.
      // UIKit refuses the collection view's own `reconfigureItems(at:)` under a diffable data source.
      if previous != nil, shown.sectionIdentifiers == items.map(\.section),
        zip(items, shown.sectionIdentifiers).allSatisfy({ shown.itemIdentifiers(inSection: $1) == $0.items })
      {
        reconfigure(changed)
        return
      }
      snapshotsApplied += 1
      var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
      for (section, sectionItems) in items {
        snapshot.appendSections([section])
        snapshot.appendItems(sectionItems, toSection: section)
      }
      let kept = Set(shown.itemIdentifiers)
      let redrawn = changed.filter { kept.contains($0) && snapshot.indexOfItem($0) != nil }
      snapshot.reconfigureItems(redrawn)
      reconfigured = redrawn
      dataSource.apply(snapshot, animatingDifferences: false)
    }

    /// The sections and their items, in the list's order; and each row by its identity, with its day's quietness.
    private static func items(
      of days: CalendarDays
    ) -> (items: [(section: Section, items: [Item])], rows: [RowID: (row: CalendarTasks.Row, quiet: Bool)]) {
      var rows: [RowID: (row: CalendarTasks.Row, quiet: Bool)] = [:]
      let items =
        [(section: Section.controls, items: [Item.controls])]
        + days.days.map { day in
          var items: [Item] = [.header(day.date)]
          if day.card != nil { items.append(.card(day.date)) }
          if day.history != nil { items.append(.history(day.date)) }
          for row in day.rows {
            let id = RowID(date: day.date, taskId: row.taskId)
            items.append(.row(id))
            // The first row of a to-do, as a search of its day from the first would find it.
            if rows[id] == nil { rows[id] = (row, day.unopened) }
          }
          return (section: Section.day(day.date), items: items)
        }
      return (items, rows)
    }

    /// The items of `new` whose day's part differs from `old`'s day of the same date: the header (every header when
    /// the days are of another today, §16.9), the card, the history row, and each row whose `Row` or quietness
    /// changed. A day that `old` did not hold has nothing to redraw (its items are new). In the list's order.
    private static func changedItems(from old: CalendarDays, to new: CalendarDays, rowsCompared: inout Int) -> [Item] {
      let anotherToday = old.today != new.today
      var before: [LocalDate: CalendarDays.Day] = [:]
      for day in old.days { before[day.date] = day }
      var changed: [Item] = []
      for day in new.days {
        guard let was = before[day.date] else { continue }
        if anotherToday || was.monthDay != day.monthDay || was.relative != day.relative || was.weekday != day.weekday
          || was.unopened != day.unopened
        {
          changed.append(.header(day.date))
        }
        if day.card != nil, was.card != day.card { changed.append(.card(day.date)) }
        if day.history != nil, was.history != day.history { changed.append(.history(day.date)) }
        let quietnessChanged = was.unopened != day.unopened
        for compared in comparedRows(from: was, to: day, rowsCompared: &rowsCompared)
        where quietnessChanged || compared.changed {
          changed.append(.row(compared.id))
        }
      }
      return changed
    }

    /// Each row of `day`, in its order, and whether it differs from the row of its to-do on `was` (the same date), a
    /// row `was` did not hold counting as changed. Linear in the rows (Task 5 measured 2.4 seconds on the main actor
    /// for a search from the first per row on a day of 2,910): when the two hold the same to-dos in the same places
    /// (the in-place apply) the rows are compared pairwise by place; otherwise `was`'s rows are looked up through one
    /// dictionary built for the day. `rowsCompared` counts each pair compared, each row put in the dictionary and each
    /// lookup.
    private static func comparedRows(
      from was: CalendarDays.Day, to day: CalendarDays.Day, rowsCompared: inout Int
    ) -> [(id: RowID, changed: Bool)] {
      if was.rows.count == day.rows.count {
        var compared: [(id: RowID, changed: Bool)] = []
        compared.reserveCapacity(day.rows.count)
        var inPlace = true
        for (before, after) in zip(was.rows, day.rows) {
          rowsCompared += 1
          guard before.taskId.utf8.elementsEqual(after.taskId.utf8) else {
            inPlace = false
            break
          }
          compared.append((RowID(date: day.date, taskId: after.taskId), before != after))
        }
        if inPlace { return compared }
      }
      var before: [RowID: CalendarTasks.Row] = [:]
      before.reserveCapacity(was.rows.count)
      for row in was.rows {
        rowsCompared += 1
        // The first row of a to-do, as the search from the first found it.
        let id = RowID(date: day.date, taskId: row.taskId)
        if before[id] == nil { before[id] = row }
      }
      return day.rows.map { row in
        rowsCompared += 1
        let id = RowID(date: day.date, taskId: row.taskId)
        return (id, before[id] != row)
      }
    }

    /// Redraws `items` that are in the shown snapshot, in place.
    private func reconfigure(_ items: [Item]) {
      var snapshot = dataSource.snapshot()
      let present = items.filter { snapshot.indexOfItem($0) != nil }
      reconfigured = present
      guard !present.isEmpty else { return }
      snapshot.reconfigureItems(present)
      dataSource.apply(snapshot, animatingDifferences: false)
    }

    // MARK: Reading

    func day(of date: LocalDate) -> CalendarDays.Day? {
      days?.days.first { $0.date == date }
    }

    func look(of row: RowID) -> CalendarTaskRowLook? {
      rowsExaminedForLooks += 1
      guard let shown = shownRows[row] else { return nil }
      return CalendarTaskRowLook(
        row: shown.row, quiet: shown.quiet,
        accessibilitySize: collectionView.traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
    }

    /// Whether an item highlights and selects: headers and cards only.
    func selects(_ item: Item) -> Bool {
      switch item {
      case .header, .card: true
      case .controls, .history, .row: false
      }
    }

    // MARK: The list

    private func makeLayout() -> UICollectionViewLayout {
      UICollectionViewCompositionalLayout { _, environment in
        var configuration = UICollectionLayoutListConfiguration(appearance: .plain)
        configuration.showsSeparators = false
        return NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
      }
    }

    private func makeDataSource() -> UICollectionViewDiffableDataSource<Section, Item> {
      let controlsCell = UICollectionView.CellRegistration<UICollectionViewListCell, Item> { [weak self] cell, _, _ in
        guard let self else { return }
        cell.contentConfiguration = UIHostingConfiguration {
          CalendarControlsView(
            controls: controls, earlier: { [weak self] in self?.onEarlier?() },
            later: { [weak self] in self?.onLater?() }, today: { [weak self] in self?.onToday?() })
        }
      }
      let headerCell = UICollectionView.CellRegistration<UICollectionViewListCell, LocalDate> {
        [weak self] cell, _, date in
        guard let self, let shown = day(of: date) else {
          cell.contentConfiguration = nil
          Self.clearAccessibility(of: cell)
          return
        }
        cell.contentConfiguration = Self.header(of: shown, traits: collectionView.traitCollection)
        cell.isAccessibilityElement = true
        cell.accessibilityLabel = shown.spokenHeader
        cell.accessibilityTraits = [.header, .button]
      }
      let cardCell = UICollectionView.CellRegistration<CalendarCardCell, LocalDate> {
        [weak self] cell, _, date in
        guard let self, let card = day(of: date)?.card else {
          cell.content = nil
          Self.clearAccessibility(of: cell)
          return
        }
        let traits = collectionView.traitCollection
        var content = UIListContentConfiguration.subtitleCell()
        content.text = card.title
        content.textProperties.font = Self.semibold(.body, traits: traits)
        content.textProperties.numberOfLines = 0
        content.secondaryText = card.preview
        content.secondaryTextProperties.font = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traits)
        content.secondaryTextProperties.color = .secondaryLabel
        content.secondaryTextProperties.numberOfLines = 0
        cell.content = content
        cell.isAccessibilityElement = true
        cell.accessibilityLabel = CalendarDayLook.spokenCard(card)
        cell.accessibilityTraits = [.button]
      }
      let historyCell = UICollectionView.CellRegistration<UICollectionViewListCell, LocalDate> {
        [weak self] cell, _, date in
        var content = UIListContentConfiguration.cell()
        content.text = self?.day(of: date)?.history
        // The web's `.day-empty` is 15 pixels (`--text-ui`): the subheadline, not the cell's body.
        content.textProperties.font = UIFont.preferredFont(
          forTextStyle: .subheadline, compatibleWith: self?.collectionView.traitCollection)
        content.textProperties.color = .secondaryLabel
        content.textProperties.numberOfLines = 0
        cell.contentConfiguration = content
      }
      let rowCell = UICollectionView.CellRegistration<UICollectionViewListCell, RowID> { [weak self] cell, _, row in
        guard let drawn = self?.look(of: row) else {
          cell.contentConfiguration = nil
          return
        }
        cell.contentConfiguration = UIHostingConfiguration { CalendarTaskRowView(look: drawn) }
          .margins(.vertical, 0)
          .minSize(height: 44)
      }
      return UICollectionViewDiffableDataSource<Section, Item>(collectionView: collectionView) { list, path, item in
        switch item {
        case .controls: list.dequeueConfiguredReusableCell(using: controlsCell, for: path, item: item)
        case .header(let date): list.dequeueConfiguredReusableCell(using: headerCell, for: path, item: date)
        case .card(let date): list.dequeueConfiguredReusableCell(using: cardCell, for: path, item: date)
        case .history(let date): list.dequeueConfiguredReusableCell(using: historyCell, for: path, item: date)
        case .row(let id): list.dequeueConfiguredReusableCell(using: rowCell, for: path, item: id)
        }
      }
    }

    /// The system's header content, its text the day's parts: the date at the header's own weight, the relative word
    /// semibold, the weekday at the body's regular weight, each in its ink. Wraps, never cut.
    private static func header(of day: CalendarDays.Day, traits: UITraitCollection) -> UIListContentConfiguration {
      var content = UIListContentConfiguration.header()
      // The header's own text style (measured: the emphasized body, already semibold), at the list's text size.
      let ownFont = content.textProperties.font
      let font =
        (ownFont.fontDescriptor.object(forKey: .textStyle) as? UIFont.TextStyle).map {
          UIFont.preferredFont(forTextStyle: $0, compatibleWith: traits)
        } ?? ownFont
      // The regular weight is the body style's own font, not a weight trait added to the emphasized header font, which
      // its text style may override.
      func partFont(_ weight: CalendarDayLook.Weight) -> UIFont {
        switch weight {
        case .header: font
        case .semibold: semibold(font)
        case .regular: UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
        }
      }
      let text = NSMutableAttributedString()
      for part in CalendarDayLook.header(of: day) {
        text.append(
          NSAttributedString(
            string: part.text,
            attributes: [.font: partFont(part.weight), .foregroundColor: color(part.ink)]))
      }
      content.attributedText = text
      content.textProperties.numberOfLines = 0
      return content
    }

    /// A reused cell whose day is gone says nothing of the day it last showed.
    private static func clearAccessibility(of cell: UICollectionViewCell) {
      cell.isAccessibilityElement = false
      cell.accessibilityLabel = nil
      cell.accessibilityTraits = []
    }

    private static func color(_ ink: CalendarDayLook.Ink) -> UIColor {
      switch ink {
      case .label: .label
      case .tint: .tintColor
      case .secondary: .secondaryLabel
      }
    }

    private static func semibold(_ font: UIFont) -> UIFont {
      let descriptor = font.fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold]])
      return UIFont(descriptor: descriptor, size: 0)
    }

    private static func semibold(_ style: UIFont.TextStyle, traits: UITraitCollection) -> UIFont {
      semibold(UIFont.preferredFont(forTextStyle: style, compatibleWith: traits))
    }

    // MARK: UICollectionViewDelegate

    func collectionView(_ collectionView: UICollectionView, shouldHighlightItemAt indexPath: IndexPath) -> Bool {
      dataSource.itemIdentifier(for: indexPath).map(selects) ?? false
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
      dataSource.itemIdentifier(for: indexPath).map(selects) ?? false
    }

    /// Reported, then let go of at once, animated (1d.3a's rule): nothing stays selected.
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
      guard let item = dataSource.itemIdentifier(for: indexPath) else { return }
      onSelect?(item)
      collectionView.deselectItem(at: indexPath, animated: true)
    }
  }

  /// A day's card (§16.3, D28): the web's grey card (`.note-card`, `styles.css:843`), its words padded inside it. The
  /// system's list cell background in the secondary system background colour (pressed, the system's own highlight),
  /// rounded 12 points and inset by the cell's horizontal margins, the list's; the content's margins are those margins
  /// and the web's padding inside them (14 points above and below, 16 each side). Both read the cell's margins, so they
  /// are set again whenever the margins change (a wider window has wider margins).
  final class CalendarCardCell: UICollectionViewListCell {
    /// The card's words and fonts; nil draws nothing.
    var content: UIListContentConfiguration? {
      didSet { setNeedsUpdateConfiguration() }
    }

    private static let padding = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)

    override func layoutMarginsDidChange() {
      super.layoutMarginsDidChange()
      setNeedsUpdateConfiguration()
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
      guard var drawn = content else {
        contentConfiguration = nil
        backgroundConfiguration = nil
        return
      }
      let margins = directionalLayoutMargins
      drawn.directionalLayoutMargins = NSDirectionalEdgeInsets(
        top: Self.padding.top, leading: margins.leading + Self.padding.leading, bottom: Self.padding.bottom,
        trailing: margins.trailing + Self.padding.trailing)
      contentConfiguration = drawn
      var background = UIBackgroundConfiguration.listCell().updated(for: state)
      if !state.isHighlighted, !state.isSelected { background.backgroundColor = .secondarySystemBackground }
      background.cornerRadius = 12
      background.backgroundInsets = NSDirectionalEdgeInsets(
        top: 0, leading: margins.leading, bottom: 0, trailing: margins.trailing)
      backgroundConfiguration = background
    }
  }
#endif
