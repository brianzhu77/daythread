#if canImport(UIKit)
  import DaythreadCore
  import SwiftUI
  import UIKit

  /// The Tasks list (§15.3, §15.4): a plain list, its control's section, the selected view's sections or its empty row.
  /// Each row's content is `TaskRowView` in a `UIHostingConfiguration`; the list owns the swipe, the context menu and
  /// the one entry point every way of choosing a row's item goes through (`perform(_:on:)`).
  @MainActor
  final class TasksList: NSObject, UICollectionViewDelegate {
    enum Section: Hashable { case control, day(LocalDate), list, empty }
    enum Item: Hashable { case control, empty, row(TaskLists.ItemID) }

    struct State: Equatable {
      /// The to-dos whose tick is held, each with the status read at the tap.
      var held: [String: TodoTask.Status] = [:]
      /// The to-do whose action (or Undo) is out on this screen.
      var acting: String?
      /// False while any action is out, here or on the day screen.
      var actionsEnabled = true
      /// The rows whose `Blocked by` line went and is kept, drawn empty, until he scrolls (D23), each with the words
      /// it had, which hold its height (two lines or more where it wraps, from the accessibility sizes).
      var keptBlocked: [TaskLists.ItemID: String] = [:]
    }

    let collectionView: UICollectionView
    /// Drawn by the control; set by the screen.
    var selectedView: TaskLists.View = .today {
      didSet { if selectedView != oldValue { reconfigureControl() } }
    }
    /// A change reconfigures the rows whose look it changes, no others.
    var state = State() {
      didSet { if state != oldValue { reconfigureLooks(changedFrom: oldValue) } }
    }
    private(set) var lists: TaskLists?
    /// The items the last `apply` or state change reconfigured (tests read it).
    private(set) var reconfigured: [TaskLists.ItemID] = []
    /// How many times `apply` built a new snapshot of every item and applied it (tests read it): lists with the same
    /// rows in the same places build none.
    private(set) var snapshotsApplied = 0
    var onSelectView: ((TaskLists.View) -> Void)?
    var onTick: ((String) -> Void)?
    /// A menu's, a swipe's, a context menu's or a custom action's item, with the today of the lists it was drawn from.
    var onChoose: ((TaskLists.ItemID, RowMenu.Item, LocalDate) -> Void)?
    var onMore: ((TaskLists.ItemID) -> Void)?
    var onDragBegan: (() -> Void)?
    /// A row's `Blocked by` line (or an item of its menu) tapped: the blocker's day and line. Not an action: not gated,
    /// and offered while the row is held.
    var onOpenLine: ((LocalDate, String) -> Void)?

    private(set) var dataSource: UICollectionViewDiffableDataSource<Section, Item>!

    /// Each side of the circle's glyph inside its target: the gap kept before the words at every text size (at the
    /// accessibility sizes the glyph alone is wider than 44 points, and the words would start at its edge).
    static let circleInset: CGFloat = 8

    override init() {
      collectionView = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
      super.init()
      collectionView.collectionViewLayout = makeLayout()
      collectionView.allowsSelection = false
      collectionView.delegate = self
      dataSource = makeDataSource()
      // The text size and Bold Text change the step (and the size, where the tag goes and which control the first row
      // holds); the width class changes only how wide the control is. Nothing else of a row's look reads the traits.
      collectionView.registerForTraitChanges([
        UITraitPreferredContentSizeCategory.self, UITraitLegibilityWeight.self,
      ]) { [weak self] (_: UICollectionView, _: UITraitCollection) in
        self?.reconfigureForTraits(everything: true)
      }
      collectionView.registerForTraitChanges([UITraitHorizontalSizeClass.self]) {
        [weak self] (_: UICollectionView, _: UITraitCollection) in
        self?.reconfigureForTraits(everything: false)
      }
    }

    /// The items the last trait change reconfigured (tests read it).
    private(set) var reconfiguredForTraits: [Item] = []

    // MARK: Applying

    /// The control's section, then the lists' sections, or the empty row; every row whose `Row` changed reconfigured.
    func apply(_ lists: TaskLists) {
      let previous = self.lists
      self.lists = lists
      // The same rows in the same places: no new snapshot of every item is built (31 ms on a list of 2,760 rows, Debug);
      // the shown one reconfigures the changed rows alone, and nothing when none changed. UIKit refuses the
      // collection view's own `reconfigureItems(at:)` under a diffable data source.
      if let previous, let changed = Self.rowsChangedInPlace(from: previous, to: lists) {
        reconfigured = changed
        guard !changed.isEmpty else { return }
        var snapshot = dataSource.snapshot()
        snapshot.reconfigureItems(changed.map(Item.row))
        dataSource.apply(snapshot, animatingDifferences: false)
        return
      }
      snapshotsApplied += 1
      var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
      snapshot.appendSections([.control])
      snapshot.appendItems([.control], toSection: .control)
      if lists.sections.isEmpty {
        snapshot.appendSections([.empty])
        snapshot.appendItems([.empty], toSection: .empty)
      } else {
        for section in lists.sections {
          let identifier: Section = section.date.map { .day($0) } ?? .list
          snapshot.appendSections([identifier])
          snapshot.appendItems(section.rows.map { .row($0.id) }, toSection: identifier)
        }
      }
      // A row kept from the last lists is redrawn when its row changed, or when the lists are of another today (its
      // menu's days are).
      let kept = Set(dataSource.snapshot().itemIdentifiers)
      let changed: [TaskLists.ItemID] = lists.sections.flatMap(\.rows).compactMap { row in
        guard kept.contains(.row(row.id)) else { return nil }
        return previous?.row(row.id) != row || previous?.today != lists.today ? row.id : nil
      }
      var redrawn = changed.map(Item.row)
      if kept.contains(.empty), snapshot.indexOfItem(.empty) != nil, previous?.empty != lists.empty {
        redrawn.append(.empty)
      }
      snapshot.reconfigureItems(redrawn)
      reconfigured = changed
      dataSource.apply(snapshot, animatingDifferences: false)
    }

    /// When `new` holds the rows of `old`, in the same sections in the same places, the rows to redraw: each whose
    /// `Row` changed, or every row when the lists are of another today (its menu's days are). Nil when any section or
    /// row differs, and for lists with no rows (the empty row). Read pairwise, with no lookup by id.
    private static func rowsChangedInPlace(from old: TaskLists, to new: TaskLists) -> [TaskLists.ItemID]? {
      guard !old.sections.isEmpty, old.sections.count == new.sections.count else { return nil }
      let anotherToday = old.today != new.today
      var changed: [TaskLists.ItemID] = []
      for (was, now) in zip(old.sections, new.sections) {
        guard was.date == now.date, was.rows.count == now.rows.count else { return nil }
        for (before, after) in zip(was.rows, now.rows) {
          guard before.id == after.id else { return nil }
          if anotherToday || before != after { changed.append(after.id) }
        }
      }
      return changed
    }

    /// Every item of a to-do, reconfigured (a tick).
    func reconfigure(taskId: String) {
      reconfigureRows(lists?.rows(of: taskId) ?? [])
    }

    private func reconfigureRows(_ items: [TaskLists.ItemID]) {
      var snapshot = dataSource.snapshot()
      let present = items.filter { snapshot.indexOfItem(.row($0)) != nil }
      reconfigured = present
      guard !present.isEmpty else { return }
      snapshot.reconfigureItems(present.map(Item.row))
      dataSource.apply(snapshot, animatingDifferences: false)
    }

    private func reconfigureLooks(changedFrom old: State) {
      let items = lists?.sections.flatMap(\.rows).map(\.id) ?? []
      reconfigureRows(items.filter { look(of: $0, in: old) != look(of: $0, in: state) })
    }

    /// The control's section is reconfigured, never diffed: its one item.
    private func reconfigureControl() {
      var snapshot = dataSource.snapshot()
      guard snapshot.indexOfItem(.control) != nil else { return }
      snapshot.reconfigureItems([.control])
      dataSource.apply(snapshot, animatingDifferences: false)
    }

    /// Every item, or only the control's.
    private func reconfigureForTraits(everything: Bool) {
      var snapshot = dataSource.snapshot()
      let items = everything ? snapshot.itemIdentifiers : snapshot.itemIdentifiers.filter { $0 == .control }
      reconfiguredForTraits = items
      guard !items.isEmpty else { return }
      snapshot.reconfigureItems(items)
      dataSource.apply(snapshot, animatingDifferences: false)
    }

    // MARK: A row

    func look(of item: TaskLists.ItemID) -> TaskRowLook? { look(of: item, in: state) }

    private func look(of item: TaskLists.ItemID, in state: State) -> TaskRowLook? {
      guard let row = lists?.row(item) else { return nil }
      let held = state.held[row.taskId]
      let traits = collectionView.traitCollection
      return TaskRowLook(
        row: row, drawnDone: held == .done, acting: state.acting == row.taskId,
        actionsEnabled: state.actionsEnabled && held == nil, keptBlockedLine: state.keptBlocked[item],
        accessibilitySize: traits.preferredContentSizeCategory.isAccessibilityCategory, step: step(for: traits))
    }

    /// The step for the last text size asked about: a state change reads every row's look twice.
    private var stepOfSize: (size: UIContentSizeCategory, weight: UILegibilityWeight, step: CGFloat)?

    /// The circle symbol's width at the body style for the text size and Bold Text (the day page's configuration),
    /// with the gap on each side.
    private func step(for traits: UITraitCollection) -> CGFloat {
      let size = traits.preferredContentSizeCategory
      let weight = traits.legibilityWeight
      if let stepOfSize, stepOfSize.size == size, stepOfSize.weight == weight { return stepOfSize.step }
      let configuration = UIImage.SymbolConfiguration(textStyle: .body, scale: .medium).withTraitCollection(traits)
      let glyph = UIImage(systemName: "circle", withConfiguration: configuration)?.size.width ?? 0
      let step = TaskRowLook.step(circleWidth: glyph + 2 * Self.circleInset)
      stepOfSize = (size, weight, step)
      return step
    }

    /// The menu `row`'s actions come from, with its third group, when they are offered now; built when asked (a lookup
    /// of its key's menu and one group appended), never stored per row.
    private func offeredMenu(of item: TaskLists.ItemID) -> RowMenu? {
      guard let lists, let row = lists.row(item), look(of: item)?.actionsEnabled == true else { return nil }
      return lists.menu(of: row)
    }

    /// The one entry point that runs a row's item, whichever way it was chosen (the row's `⋯`, the swipe, the context
    /// menu, VoiceOver's custom actions, `More`'s sheet, the repeat mark): `onChoose(itemID, item, lists.today)`. Nothing only while an
    /// action is out (the gate, which the rows draw held, as on the day page); a row gone, held, or whose menu no longer
    /// holds the item is the screen's to refuse, with words, since a menu left open keeps its items through a redraw.
    func perform(_ item: RowMenu.Item, on itemID: TaskLists.ItemID) {
      closeOpenSwipe()
      guard state.actionsEnabled, let lists else { return }
      onChoose?(itemID, item, lists.today)
    }

    private func tick(_ itemID: TaskLists.ItemID) {
      closeOpenSwipe()
      guard let row = lists?.row(itemID) else { return }
      onTick?(row.taskId)
    }

    /// With one row's swipe open, a tap on another row's circle reaches the SwiftUI button and leaves the swipe open
    /// (Task 6): so whenever a row's circle or `⋯` acts, the list ends any open swipe first, and no two rows are in
    /// action at once. UIKit has no call that closes a list's swipe; leaving editing ends it (checked on the
    /// simulator, as reloading the swiped row does, which would rebuild the row's cell). Only when a cell is swiped, so
    /// a tap never toggles editing for nothing.
    private func closeOpenSwipe() {
      guard collectionView.visibleCells.contains(where: { $0.configurationState.isSwiped }) else { return }
      collectionView.isEditing = true
      collectionView.isEditing = false
    }

    /// The context menu of a row: the menu's groups (`Another day` titled, the third group inline), nil when held or not
    /// enabled.
    func contextMenu(of item: TaskLists.ItemID) -> UIMenu? {
      guard let menu = offeredMenu(of: item) else { return nil }
      return UIMenu(
        children: menu.groups.map { group in
          let actions = group.items.map { choice in
            UIAction(title: choice.title, attributes: choice.destructive ? .destructive : []) { [weak self] _ in
              self?.perform(choice, on: item)
            }
          }
          return group.title.map { UIMenu(title: $0, children: actions) }
            ?? UIMenu(options: .displayInline, children: actions)
        })
    }

    /// The swipe of a row: the first item (short title), then `More`; no full swipe; nil when held or not enabled.
    func swipe(of item: TaskLists.ItemID) -> UISwipeActionsConfiguration? {
      guard let menu = offeredMenu(of: item), let short = menu.swipe.first,
        let first = menu.groups.first?.items.first
      else { return nil }
      let run = UIContextualAction(style: .normal, title: short.title) { [weak self] _, _, done in
        self?.perform(first, on: item)
        done(true)
      }
      let more = UIContextualAction(style: .normal, title: "More") { [weak self] _, _, done in
        self?.onMore?(item)
        done(true)
      }
      let configuration = UISwipeActionsConfiguration(actions: [run, more])
      configuration.performsFirstActionWithFullSwipe = false
      return configuration
    }

    /// The row's trailing `⋯` target level with its first line, 44 points tall and `TaskRowLook.moreWidth` wide (44
    /// below the accessibility sizes), in the list's coordinates, where the row rests; nil when not drawn. Its x is the
    /// list's own trailing edge: a row rests across the list's full width, and while its swipe is open the swipe slides
    /// the row's layout attributes and its cell left together (measured on the simulator: both at x -205 with `More`
    /// tapped), so only the row's y and height are read from the layout. The sheet shows once the row is back.
    func sourceRect(of item: TaskLists.ItemID) -> CGRect? {
      guard let path = dataSource.indexPath(for: .row(item)),
        collectionView.indexPathsForVisibleItems.contains(path),
        let cell = collectionView.cellForItem(at: path), let drawn = look(of: item),
        let slid = collectionView.layoutAttributesForItem(at: path)?.frame
      else { return nil }
      let frame = CGRect(
        x: collectionView.bounds.minX, y: slid.minY, width: collectionView.bounds.width, height: slid.height)
      let traits = collectionView.traitCollection
      let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
      let footnote = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits)
      // The middle of the words' first line, from the row's top: their padding, the parent line above them, then half
      // the cap height above the baseline. The 44-point controls are centred there, never above the row's top.
      var middle = 9 + body.ascender - body.capHeight / 2
      if drawn.parentLine != nil { middle += footnote.lineHeight + 2 }
      let centre = frame.minY + max(22, middle)
      let trailing = frame.maxX - cell.directionalLayoutMargins.trailing
      // `⋯`'s target, as wide as the view draws it (wider than 44 from the accessibility sizes), so a popover's
      // arrow points at the glyph.
      let symbol = UIImage.SymbolConfiguration(textStyle: .body).withTraitCollection(traits)
      let glyph = UIImage(systemName: "ellipsis", withConfiguration: symbol)?.size.width ?? 0
      let width = TaskRowLook.moreWidth(glyph: glyph)
      return CGRect(x: trailing - width, y: centre - 22, width: width, height: 44)
    }

    // MARK: The list

    private func makeLayout() -> UICollectionViewLayout {
      UICollectionViewCompositionalLayout { [weak self] index, environment in
        var configuration = UICollectionLayoutListConfiguration(appearance: .plain)
        configuration.showsSeparators = false
        if case .day = self?.dataSource?.sectionIdentifier(for: index) {
          configuration.headerMode = .supplementary
        }
        configuration.trailingSwipeActionsConfigurationProvider = { [weak self] path in
          guard case .row(let item) = self?.dataSource.itemIdentifier(for: path) else { return nil }
          return self?.swipe(of: item)
        }
        let section = NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
        // A plain list pins its headers; the web's day headers are in the page's flow and scroll away (D20).
        for header in section.boundarySupplementaryItems { header.pinToVisibleBounds = false }
        return section
      }
    }

    private func makeDataSource() -> UICollectionViewDiffableDataSource<Section, Item> {
      let control = UICollectionView.CellRegistration<TasksControlCell, Item> { [weak self] cell, _, _ in
        guard let self else { return }
        let traits = collectionView.traitCollection
        cell.show(
          selected: selectedView, accessibilitySize: traits.preferredContentSizeCategory.isAccessibilityCategory,
          fillsWidth: traits.horizontalSizeClass != .regular)
        cell.onSelect = { [weak self] view in self?.onSelectView?(view) }
      }
      let empty = UICollectionView.CellRegistration<UICollectionViewListCell, Item> { [weak self] cell, _, _ in
        var content = UIContentUnavailableConfiguration.empty()
        // The web's quiet empty line: the sentence as the secondary text alone, not the configuration's bold title.
        content.secondaryText = self?.lists?.empty
        cell.contentConfiguration = content
      }
      let rows = UICollectionView.CellRegistration<UICollectionViewListCell, TaskLists.ItemID> {
        [weak self] cell, _, item in
        // The row's menu with its third group, built as the cell is configured (one lookup and one group), so the
        // lists keep at most four menus and nothing per row.
        guard let self, let drawn = look(of: item), let menu = lists?.menu(of: drawn.row) else {
          cell.contentConfiguration = nil
          return
        }
        cell.contentConfiguration = UIHostingConfiguration {
          TaskRowView(
            look: drawn, menu: menu, tick: { [weak self] in self?.tick(item) },
            choose: { [weak self] choice in self?.perform(choice, on: item) },
            openLine: { [weak self] day, blockId in self?.onOpenLine?(day, blockId) })
        }
        .margins(.vertical, 0)
        .minSize(height: 44)
      }
      let header = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(
        elementKind: UICollectionView.elementKindSectionHeader
      ) { [weak self] view, _, path in
        var content = UIListContentConfiguration.header()
        if case .day(let date) = self?.dataSource.sectionIdentifier(for: path.section) {
          content.text = self?.lists?.sections.first { $0.date == date }?.title
        }
        view.contentConfiguration = content
        view.accessibilityTraits.insert(.header)
      }
      let source = UICollectionViewDiffableDataSource<Section, Item>(collectionView: collectionView) {
        list, path, item in
        switch item {
        case .control: list.dequeueConfiguredReusableCell(using: control, for: path, item: item)
        case .empty: list.dequeueConfiguredReusableCell(using: empty, for: path, item: item)
        case .row(let id): list.dequeueConfiguredReusableCell(using: rows, for: path, item: id)
        }
      }
      source.supplementaryViewProvider = { list, _, path in
        list.dequeueConfiguredReusableSupplementary(using: header, for: path)
      }
      return source
    }

    // MARK: UICollectionViewDelegate

    func collectionView(
      _ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath], point: CGPoint
    ) -> UIContextMenuConfiguration? {
      guard let path = indexPaths.first, case .row(let item) = dataSource.itemIdentifier(for: path),
        let menu = contextMenu(of: item)
      else { return nil }
      return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in menu }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
      onDragBegan?()
    }
  }

  /// The list's first row: the four lists' segmented control, or from the accessibility sizes a pop-up button whose
  /// menu holds them (D1, D19).
  private final class TasksControlCell: UICollectionViewListCell {
    private static let views = TaskLists.View.allCases
    private let segments = UISegmentedControl(items: TaskLists.View.allCases.map(TaskLists.label))
    private let button = UIButton(configuration: .plain())
    private var shown: UIView?
    /// The segmented control's trailing edge on the margin: compact width fills the row; regular keeps its own width
    /// at the leading edge, as the web's pills.
    private var fill: NSLayoutConstraint?
    var onSelect: ((TaskLists.View) -> Void)?

    override init(frame: CGRect) {
      super.init(frame: frame)
      segments.addAction(
        UIAction { [weak self] _ in
          guard let self, Self.views.indices.contains(segments.selectedSegmentIndex) else { return }
          onSelect?(Self.views[segments.selectedSegmentIndex])
        }, for: .valueChanged)
      var configuration = UIButton.Configuration.plain()
      configuration.indicator = .popup
      // Its title starts at the rows' leading margin, where the segmented control does.
      configuration.contentInsets.leading = 0
      button.configuration = configuration
      button.showsMenuAsPrimaryAction = true
      button.changesSelectionAsPrimaryAction = true
      button.contentHorizontalAlignment = .leading
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(selected: TaskLists.View, accessibilitySize: Bool, fillsWidth: Bool) {
      let control: UIView = accessibilitySize ? button : segments
      if shown !== control {
        shown?.removeFromSuperview()
        control.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(control)
        let margins = contentView.layoutMarginsGuide
        let bottom = control.bottomAnchor.constraint(equalTo: margins.bottomAnchor)
        // The cell's height comes from the control while the list sizes it.
        bottom.priority = .defaultHigh
        fill = control.trailingAnchor.constraint(equalTo: margins.trailingAnchor)
        NSLayoutConstraint.activate([
          control.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
          control.trailingAnchor.constraint(lessThanOrEqualTo: margins.trailingAnchor),
          control.topAnchor.constraint(equalTo: margins.topAnchor), bottom,
        ])
        shown = control
      }
      fill?.isActive = fillsWidth && !accessibilitySize
      segments.selectedSegmentIndex = Self.views.firstIndex(of: selected) ?? 0
      button.menu = UIMenu(
        children: Self.views.map { view in
          UIAction(title: TaskLists.label(view), state: view == selected ? .on : .off) { [weak self] _ in
            self?.onSelect?(view)
          }
        })
    }
  }
#endif
