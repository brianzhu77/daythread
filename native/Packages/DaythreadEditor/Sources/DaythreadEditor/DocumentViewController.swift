#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// A page drawn from its document: one list row per block. A page that is only shown (`show`) edits nothing; a
  /// to-do's circle reports a tick (`onTick`). A page being edited (`edit`) is held here as an `EditablePage`, the
  /// truth while it is open: a line's words are typed into one row at a time, each change goes through the page, and
  /// `onChange` reports it.
  @MainActor
  public final class DocumentViewController: UIViewController {
    /// How far each level of nesting moves a row in.
    static let indentationWidth: CGFloat = 20

    private enum Section { case main }

    /// Which cell registration draws a row. The one place a row kind is mapped to a cell, so the cell
    /// provider and the choice between reconfiguring and reloading cannot disagree.
    private enum CellKind {
      case text, todo, separator, placeholder

      init(_ kind: BlockRow.Kind) {
        switch kind {
        case .text: self = .text
        case .todo: self = .todo
        case .separator: self = .separator
        case .placeholder: self = .placeholder
        }
      }
    }

    /// Called when a to-do's circle is tapped, with the to-do's id. The caller draws the result by calling `show`
    /// (or, for a page being edited, `replace`) before it returns, and the circle is then drawn in the same turn of
    /// the run loop. A tick does not take the caret from the line being typed.
    public var onTick: ((_ taskId: String) -> Void)?

    /// The one callback for a row's actions: a swipe action, `More`, an item of the circle's menu, ⌘/'s menu (the
    /// same), a VoiceOver custom action, the `Plan for today` button. The list presents nothing itself.
    public var onRowAction: ((RowRequest) -> Void)?

    /// A blocker's line asked from a row's `Blocked by` line: not a row action, never held.
    public var onLineRequested: ((_ rowID: String, _ line: Blocker.Line) -> Void)?

    /// A chip's day asked for: a tap on its pill, or VoiceOver's action. The host opens it; the list does nothing else.
    public var onDateTapped: ((LocalDate) -> Void)?

    /// The row an action is out for: drawn dimmed (its words and marks in `.tertiaryLabel`), and every row's actions
    /// report nothing until it is nil again. Typing and ticking go on. A guest's id dims that guest (its words, small
    /// text, mark and buttons), and while it is set every guest's actions report nothing too, and their buttons are
    /// disabled; a guest dimmed is still no line of the page.
    public var actingRow: String? {
      didSet {
        guard actingRow != oldValue else { return }
        let heldChanged = (oldValue != nil || pausesRowActions) != actionsHeld
        let changed = [oldValue, actingRow].compactMap { $0 }
        let ids = changed.filter { rowsByID[$0] != nil }
        // A row being composed in is never reconfigured from outside: its cell takes the look in place, and its words
        // are drawn in it once the composition ends (`applyWords` leaves marked text alone).
        for id in ids where id == composingRow { (cell(for: id) as? TodoBlockCell)?.setDimmed(id == actingRow) }
        // The others are reconfigured, which keeps each cell (and its caret and keyboard), and reaches a cell the list
        // made ahead of time off screen, which `cellForItem` does not return. Every guest when the actions are held or
        // let go (its buttons), else the guest that is dimmed or no longer is.
        let guestIDs = heldChanged ? guests.map(\.id) : changed.filter { guestsByID[$0] != nil }
        let reconfigured = ids.filter { $0 != composingRow }.map(ListItem.line) + guestIDs.map(ListItem.guest)
        var snapshot = dataSource.snapshot()
        let listed = reconfigured.filter { snapshot.indexOfItem($0) != nil }
        guard !listed.isEmpty else { return }
        snapshot.reconfigureItems(listed)
        dataSource.apply(snapshot, animatingDifferences: false)
        snapshotApplied()
      }
    }

    // MARK: guest rows

    /// Which action of which guest he used, by its button or its custom action, or the guest's tap (`GuestRow.Tap.id`)
    /// when he tapped the row or VoiceOver activated it.
    public var onGuestAction: ((_ guestID: String, _ actionID: String) -> Void)?

    /// The guests the host gave last, in its order, each id once; one whose line is not in the list is not drawn.
    private var guests: [GuestRow] = []
    private var guestsByID: [String: GuestRow] = [:]
    /// Each guest as the list last drew it, to tell which changed.
    private var drawnGuests: [String: GuestRow] = [:]
    /// The list's items in order (tests read it): the page's lines (`orderedIDs`) but those a guest is in the place of
    /// (`hiddenLines`), each guest after its line or in its place.
    private(set) var orderedItems: [ListItem] = []
    /// The guests the last snapshot reconfigured.
    private(set) var redrawnGuests: [String] = []
    /// The lines of the page not in the list now because a guest is in their place (tests read it).
    private(set) var hiddenLines: Set<String> = []
    /// A line a guest is in the place of, listed for the draw that lists it again to take the caret.
    private var revealedLine: String?
    /// How many times the draw deferred after the caret left a line a guest names has run (tests read it).
    private(set) var deferredHidingDraws = 0

    /// Only the guests changed; the page's lines are not touched.
    public func setGuestRows(_ guests: [GuestRow]) {
      take(guests)
      guard let workspace, let pageID = shownPageID else { return }
      if editedPage != nil {
        // A line's resign is under way: its draw, once the line has let the keyboard go, draws them.
        guard redrawAfterResign == nil else { return }
        redraw(pageID: pageID, pageDate: pageDate, in: workspace)
      } else if let shownPage {
        show(page: shownPage, in: workspace)
      }
    }

    /// The host's guests from now on; a repeated id is drawn once, as the first that has it (the list holds each item
    /// once).
    private func take(_ guests: [GuestRow]) {
      var byID: [String: GuestRow] = [:]
      self.guests = guests.filter { guest in
        guard byID[guest.id] == nil else { return false }
        byID[guest.id] = guest
        return true
      }
      guestsByID = byID
    }

    /// Hands a guest's action, its tap or an item of its menu to the host, unless an action is out or the guest is no
    /// longer drawn with it. True when it was handed on.
    private func reportGuestAction(_ actionID: String, of guestID: String) -> Bool {
      guard !actionsHeld, let onGuestAction, let guest = guestsByID[guestID],
        guest.actions.contains(where: { $0.id == actionID }) || guest.tap?.id == actionID
          || guest.menu?.items.contains(where: { $0.id == actionID }) == true,
        dataSource.indexPath(for: .guest(guestID)) != nil
      else { return false }
      onGuestAction(guestID, actionID)
      return true
    }

    /// Where line `id`'s row is in the list now.
    private func indexPath(ofLine id: String) -> IndexPath? {
      dataSource.indexPath(for: .line(id))
    }

    /// How far below the top of what the list shows line `id`'s row lies, as the layout has it now.
    private func onScreen(ofLine id: String) -> CGFloat? {
      let list = collectionView
      guard let indexPath = indexPath(ofLine: id), let row = list.layoutAttributesForItem(at: indexPath) else {
        return nil
      }
      return row.frame.minY - list.contentOffset.y
    }

    /// After a snapshot applied without animation: the list's offset moves by as much as line `id` moved, so it stays
    /// `before` points under the top of what the list shows (within the list's top and bottom), as for the header
    /// (`headerDidChange`). Rows measured only once laid out can move it again, so it is read again, a few times.
    private func keep(line id: String, at before: CGFloat) {
      let list = collectionView
      for _ in 0..<3 {
        list.layoutIfNeeded()
        guard let now = onScreen(ofLine: id), abs(now - before) > 0.5 else { return }
        let offset = list.contentOffset.y
        setContentOffset(clamped: offset + now - before, animated: false)
        guard abs(list.contentOffset.y - offset) > 0.5 else { return }
      }
    }

    /// While true (the host has an action out that is not a row's), no row offers its swipe and no row's action is
    /// reported, as while `actingRow` is set; no row is dimmed. Typing and ticking go on. Setting it reconfigures no
    /// line: the swipe is asked for when it begins, and a row being composed in must not be touched. The guests are
    /// reconfigured, so that their buttons are disabled while it holds them.
    public var pausesRowActions = false {
      didSet {
        guard pausesRowActions != oldValue, actingRow == nil else { return }
        reconfigureGuests()
      }
    }

    /// Every guest the list holds draws again whether the actions are held. A snapshot that reconfigures them alone
    /// (never a line): it reaches the cells the list made ahead of time off screen too, which `cellForItem` does not
    /// return, and it keeps each cell.
    private func reconfigureGuests() {
      guard !guests.isEmpty else { return }
      var snapshot = dataSource.snapshot()
      let listed = guests.map { ListItem.guest($0.id) }.filter { snapshot.indexOfItem($0) != nil }
      guard !listed.isEmpty else { return }
      snapshot.reconfigureItems(listed)
      dataSource.apply(snapshot, animatingDifferences: false)
      snapshotApplied()
    }

    /// Every row's actions are held: one is out for a row, or the host paused them.
    private var actionsHeld: Bool { actingRow != nil || pausesRowActions }

    /// The row's frame in the list's coordinates, for a popover; nil when it is not drawn.
    public func sourceRect(ofRow rowID: String) -> CGRect? {
      cell(for: rowID)?.frame
    }

    /// Where the guest's menu button draws its title, in the list's coordinates (not its larger touch area, so a
    /// popover points at the title), else its cell's frame; nil when the list does not draw it.
    public func sourceRect(ofGuest guestID: String) -> CGRect? {
      guard let indexPath = dataSource.indexPath(for: .guest(guestID)), let cell = shownCell(at: indexPath) else {
        return nil
      }
      guard let guestCell = cell as? GuestRowCell, let title = guestCell.shownMenuTitle else { return cell.frame }
      return guestCell.convert(title, to: collectionView)
    }

    /// Scrolls the list so the row's top is where `position` puts it (by default at the top of what the list shows,
    /// under its top inset), as far as its content allows. False, and nothing moves, when the list has no row of that
    /// id (a line a guest is in the place of among them). `rowID` is a row's id. After `.thirdDown`, the row is kept
    /// where it was put through the header's layouts (`headerDidChange`) until any scroll that is not the jump's own (a
    /// drag, the status bar's, the host's, the editor's for a caret), a line holding the keyboard, its row leaving the
    /// list, or another page. A `.thirdDown` jump is made without animation: an animated one's keep can outlive a
    /// host's scroll that interrupts it.
    ///
    /// It does not reveal or move the caret: a host that scrolls while a line holds the keyboard decides what to do
    /// about it. The animated form moves once, on the row heights known then, so a far row can land a little off;
    /// `animated: false` is exact.
    @discardableResult public func scroll(toRow rowID: String, animated: Bool, position: ScrollPosition = .top) -> Bool {
      scroll(to: .line(rowID), animated: animated, position: position)
    }

    /// The same for a guest row, by its id. False, and nothing moves, when the list does not draw it.
    @discardableResult public func scroll(toGuest guestID: String, animated: Bool, position: ScrollPosition = .top)
      -> Bool
    {
      scroll(to: .guest(guestID), animated: animated, position: position)
    }

    private func scroll(to item: ListItem, animated: Bool, position: ScrollPosition) -> Bool {
      guard let indexPath = dataSource.indexPath(for: item) else { return false }
      let list = collectionView
      list.layoutIfNeeded()
      guard var row = list.layoutAttributesForItem(at: indexPath)?.frame else { return false }
      let place = place(of: position)
      // The rows between are measured only once they are laid out, so a row far off reads where their estimates put
      // it: after the move it is read again, and the list moved again by what the measuring changed.
      for _ in 0..<(animated ? 1 : 3) {
        let before = list.contentOffset.y
        let moved = setContentOffset(clamped: row.minY - place, animated: animated, keepsJump: true)
        jumpAnimating = animated && moved && position == .thirdDown
        guard !animated else { break }
        list.layoutIfNeeded()
        guard abs(list.contentOffset.y - before) > 0.5, let measured = list.layoutAttributesForItem(at: indexPath)
        else { break }
        row = measured.frame
      }
      // Where it lands: the animated form is still on its way there.
      jumpKept = position == .thirdDown ? (item, row.minY - clamped(row.minY - place)) : nil
      return true
    }

    /// How far under the top of the list's frame `position` puts a row's top.
    private func place(of position: ScrollPosition) -> CGFloat {
      let list = collectionView
      let top = list.adjustedContentInset.top
      switch position {
      case .top: return top
      // Above the bottom safe area, not the keyboard: the place does not change as the keyboard comes and goes.
      case .thirdDown: return top + (list.bounds.height - top - list.safeAreaInsets.bottom) / 3
      }
    }

    /// Called on the main actor after each change he makes, with the page's document and the rows he removed one at a
    /// time. Never for `edit` or `replace`.
    public var onChange: ((_ document: String, _ singleDeleteIds: [String]) -> Void)?

    /// A drop's move was saved: the notice's words (`Moved '…'`), the page as stored before and after. Called after the
    /// move's `report()`.
    public var onMoved: ((_ label: String, _ before: String, _ after: String) -> Void)?

    /// Called on the main actor each time he types in a line: a character, a deletion, a paste, a dictation, marked text
    /// changing or committed (every `lineTextDidChange`), and a key the page takes (Return, Tab, Shift-Tab, a Backspace
    /// that joins lines: `line(_:didPress:)` when it is taken) or an arrow that leaves the line (`moveCaret`). Never for
    /// `show`, `edit`, `replace`, a tap or a selection made by touch. On the keystroke path: the host notes the time and
    /// does nothing more.
    ///
    /// A system undo or redo of his words (a shake, ⌘Z) changes a line's text, and is typing too. Marked text committed
    /// by anything but his input method is not: `commitComposition`, a line giving up the keyboard, a tap under the last
    /// line, another page.
    public var onTyped: (() -> Void)?

    /// Set while the list commits marked text itself (`commitComposition`, a tap under the last line): what that
    /// commits was typed before, and is not told as typing now.
    private var committingFromOutside = false

    /// The page as it is on screen now; nil while a page is only shown.
    public var document: String? { editedPage?.document }

    /// Called on the main actor when `isComposing` changes, after the committed words (if any) were reported through
    /// `onChange`. A composition cancelled with nothing typed, or ended by its line losing the keyboard, ends too.
    public var onComposingChange: ((Bool) -> Void)?

    /// True while some line holds marked text.
    public var isComposing: Bool { composingRow != nil }

    /// The page being edited. Nil while a page is only shown.
    private var editedPage: EditablePage?
    /// What the rows are drawn with: the page's day, and the workspace its to-dos and page titles come from.
    private var pageDate: LocalDate?
    private var workspace: Workspace?
    /// The page drawn by `show`, so a new today can draw it again; nil while a page is edited.
    private var shownPage: Page?
    /// The index the rows' facts were last read with, and the workspace it is of: a draw in the same workspace (a key
    /// that restructures the page, a composition that ends) reads no page again.
    private var factsIndex: (workspace: Workspace, index: TodoIndex)?
    /// How many indexes this list has built itself: none while its host hands it the index of every workspace (tests
    /// read it).
    public private(set) var indexesBuilt = 0
    /// How many times the rows' frames were read into a `LandingRows` (tests read it: a count of work bounds the cost).
    private(set) var landingRowsRead = 0
    /// Where the finger was at the drop session's last update, from the top of the list's frame; nil before the first.
    private var fingerOnList: CGFloat?

    /// Whether lines drag: false on the Mac (D76). Sets the list's `dragInteractionEnabled`. Tests set it.
    var dragsLines: Bool = dragsLinesByDefault(
      isMacCatalystApp: ProcessInfo.processInfo.isMacCatalystApp, isiOSAppOnMac: ProcessInfo.processInfo.isiOSAppOnMac)
    {
      didSet { collectionView.dragInteractionEnabled = dragsLines }
    }

    /// Lines drag except on the Mac, as a Mac Catalyst app or as the iPhone app running there (D76).
    nonisolated static func dragsLinesByDefault(isMacCatalystApp: Bool, isiOSAppOnMac: Bool) -> Bool {
      !isMacCatalystApp && !isiOSAppOnMac
    }
    /// What is held while a drag is out; empty otherwise.
    private(set) var heldIDs: [String] = []
    /// The row the drag lifted: the system dims it, so the list leaves it alone.
    private var liftedItem: ListItem?
    /// The rows that move with what is held but the lifted one (their nested rows included), by code units.
    private var dimmedIDs: Set<[UInt8]> = []
    /// The cells dimmed while a drag is out, to undim at its end (a cell the list keeps off screen among them).
    private var dimmedCells: [BlockCell] = []
    /// How the lift's words are spoken (tests replace it).
    var announce: @MainActor (String) -> Void = { UIAccessibility.post(notification: .announcement, argument: $0) }
    lazy var lineDrag = LineDrag(self)
    /// The 2-pt line that shows where a held line lands (D71): the tint, over every cell, in the list's content so it
    /// scrolls with the rows. Hidden unless a landing shows (`showDropLine`).
    private(set) lazy var dropLine: UIView = {
      let line = UIView()
      line.backgroundColor = collectionView.tintColor
      line.layer.zPosition = 1000
      line.isUserInteractionEnabled = false
      line.isHidden = true
      collectionView.addSubview(line)
      return line
    }()

    /// The app's today, for the rows' facts; a change redraws the rows whose facts change. Nil: no facts.
    public var today: LocalDate? {
      didSet {
        guard today != oldValue, shownPageID != nil else { return }
        drawAgainForToday()
      }
    }
    /// The rows as drawn last, by id (tests read them).
    private(set) var rowsByID: [String: BlockRow] = [:]
    private var orderedIDs: [String] = []
    private var drawn: [String: AttributedString] = [:]
    /// The rows whose words can be typed into.
    private var editableIDs: Set<String> = []
    /// The id of the page drawn last; nil before the first.
    private var shownPageID: String?
    /// The row whose text view holds marked text. What is being composed is not the document yet.
    private var composingRow: String?
    /// Today changed while he composed: the row composed in still shows the facts it had (`drawStaleFacts`).
    private var composingRowFactsAreStale = false
    /// The last change from outside that arrived while he composed, with the page as it was when the first did. The
    /// rest of it is on screen already; the composing row's part waits for the composition to end.
    private var heldReplace: (base: String, document: String, workspace: Workspace)?
    /// Whether each snapshot applied was animated, in order; a call that changes nothing applies none.
    private(set) var appliedAnimated: [Bool] = []
    var appliedSnapshots: Int { appliedAnimated.count }
    /// The rows the last snapshot redrew, reconfigured or reloaded, in page order.
    private(set) var redrawnRows: [String] = []
    /// Space kept between the caret and the edge of what the list shows when the list scrolls to it.
    private static let caretMargin: CGFloat = 8
    /// A view held at the top of the keyboard layout guide, so the list is laid out again when the keyboard moves.
    private let keyboardEdge = UIView()
    private lazy var lineInput = LineInput(self)
    private lazy var tapsUnderLines = TapsUnderLines(self)
    private lazy var listTouches = ListTouches(self)
    /// The row the last jump put a third of the way down, and how far under the top of the list's frame: kept there
    /// through the header's layouts until a scroll that is not the jump's own, a line holding the keyboard, its row
    /// leaving the list, or another page (`scroll(toRow:animated:position:)`).
    private var jumpKept: (item: ListItem, onScreen: CGFloat)?
    /// The list is on its way to a jump's place, animated: the end of that animation is the jump's own and ends nothing.
    private var jumpAnimating = false
    /// Whether Reduce Motion is on (tests replace it).
    var reducesMotion: () -> Bool = { UIAccessibility.isReduceMotionEnabled }
    /// How the list tells assistive technology what changed (tests read what it posted).
    var postsAccessibilityNotification: (UIAccessibility.Notification, Any?) -> Void = {
      UIAccessibility.post(notification: $0, argument: $1)
    }
    /// How a tint waits its time out, off the main actor (tests hold it).
    var tintSleep: @Sendable (Duration) async throws -> Void = { duration in
      let (seconds, attoseconds) = duration.components
      let nanoseconds = UInt64(max(0, seconds)) * 1_000_000_000 + UInt64(max(0, attoseconds) / 1_000_000_000)
      try await Task.sleep(nanoseconds: nanoseconds)
    }
    /// The tint over a row, while it lasts (tests read it).
    private(set) var tintView: UIView?
    /// The row the tint is over.
    private var tinted: ListItem?
    private var tintWait: Task<Void, Never>?
    /// Counts the tints, so a wait that returns late takes away only its own.
    private var tints = 0
    /// How a composition's words and the changes held meanwhile are put together: base, his page, the latest outside
    /// page. Tests replace it to stand in for a merge the app does not make.
    var mergeAfterComposing: (_ base: String, _ mine: String, _ theirs: String) -> String = {
      PageMerge.merge(base: $0, mine: $1, theirs: $2).document
    }
    /// Set while `finishEditing` commits: the page is about to be left, so nothing of it is drawn or given the keyboard.
    private var leavingPage = false
    /// What a commit during a line's resign left to draw, once the line no longer has the keyboard; and, should the
    /// resign be refused, where the caret follows his words.
    private struct AfterResign {
      var workspace: Workspace
      /// The row he composed in.
      let row: String
      /// After what he committed, in the row that holds it; nil when he committed nothing or no row holds it.
      let caret: EditablePage.Caret?
    }

    private var redrawAfterResign: AfterResign?
    /// While set, a change is not reported but noted (`holdingReports`).
    private var reportsHeld = false
    private var reportWasHeld = false

    /// A view the host puts above the rows, as the page's first line: it scrolls with them and is not a row, so the
    /// rows keep their indices.
    public var headerView: UIView? {
      didSet {
        guard headerView !== oldValue else { return }
        oldValue?.removeFromSuperview()
        collectionView.setCollectionViewLayout(Self.layout(using: listConfiguration), animated: false)
      }
    }

    private lazy var collectionView: UICollectionView = {
      let view = UICollectionView(frame: .zero, collectionViewLayout: Self.layout(using: listConfiguration))
      view.backgroundColor = .systemBackground
      // Only a guest tapped as a whole is ever highlighted or selected (`ListTouches`), so its press is the list's own;
      // nothing stays selected.
      view.allowsSelection = true
      view.alwaysBounceVertical = true
      // Dragging the page down puts the keyboard away.
      view.keyboardDismissMode = .interactive
      return view
    }()

    /// The list as the system lays it out, the rows' trailing swipe included.
    var listConfiguration: UICollectionLayoutListConfiguration {
      var configuration = UICollectionLayoutListConfiguration(appearance: .plain)
      configuration.showsSeparators = false
      // The section's own background lies over the list's background view, where a day without a page says so; the
      // list itself is the page's background.
      configuration.backgroundColor = .clear
      configuration.headerMode = headerView != nil ? .supplementary : .none
      // The header is the page's first line, not a section title: no gap above it beyond its own margins.
      configuration.headerTopPadding = 0
      configuration.trailingSwipeActionsConfigurationProvider = { [weak self] indexPath in
        self?.trailingSwipeActions(at: indexPath)
      }
      return configuration
    }

    private static func layout(using configuration: UICollectionLayoutListConfiguration) -> UICollectionViewLayout {
      UICollectionViewCompositionalLayout { _, environment in
        let section = NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
        // A plain list pins its header to the top; this one is the page's first line and scrolls away with it.
        for header in section.boundarySupplementaryItems { header.pinToVisibleBounds = false }
        return section
      }
    }

    /// Lays the header out again after its host changed what it holds or its height changed. While a line holds the
    /// keyboard, the list's offset moves by as much as that line moved, so it stays where it is on the screen (within
    /// the list's top and bottom), and a jump is no longer kept; else after a jump a third of the way down
    /// (`scroll(toRow:animated:position:)`), while it is kept, the row jumped to stays where the jump put it on the
    /// screen; otherwise the rows move with the header.
    /// Never animated; never reconfigures a row. A tint goes with its row.
    ///
    /// It lays the list out, so it is called outside the list's own layout pass and outside a snapshot's apply (the
    /// host gathers its calls into one on the run loop's next turn). The offset is set without animation, which ends a
    /// scroll animation or a deceleration under way.
    public func headerDidChange() {
      guard headerView != nil else { return }
      let list = collectionView
      // The list itself keeps the rows it shows when a header scrolled off above them changes height, but not when the
      // header is on screen above them: the line is read on the screen, so either way it is moved by what is left. Its
      // place is the layout's, which has it wherever the header pushes it, shown or not.
      func onScreen(_ item: IndexPath) -> CGFloat? {
        list.layoutAttributesForItem(at: item).map { $0.frame.minY - list.contentOffset.y }
      }
      // The line he types in wins: a kept jump is honoured only while no line has the keyboard, and ends once one has.
      if focusedLine != nil { jumpKept = nil }
      let jumped = jumpKept.flatMap { kept in
        dataSource.indexPath(for: kept.item).map { (indexPath: $0, onScreen: kept.onScreen) }
      }
      // A row no longer listed is not kept, nor kept again should it come back.
      if jumped == nil { jumpKept = nil }
      let typed = focusedLine?.rowID.flatMap { indexPath(ofLine: $0) }.flatMap { indexPath in
        onScreen(indexPath).map { (indexPath: indexPath, onScreen: $0) }
      }
      list.collectionViewLayout.invalidateLayout()
      defer { placeTint() }
      guard let kept = jumped ?? typed else { return }
      list.layoutIfNeeded()
      guard let now = onScreen(kept.indexPath) else { return }
      setContentOffset(clamped: list.contentOffset.y + now - kept.onScreen, animated: false, keepsJump: jumped != nil)
    }

    private lazy var dataSource = makeDataSource()

    public init() {
      super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    public override func loadView() {
      view = collectionView
    }

    public override func viewDidLoad() {
      super.viewDidLoad()
      barPlacement = Self.barPlacement(for: UIDevice.current.userInterfaceIdiom)
      keyboardEdge.isHidden = true
      keyboardEdge.isUserInteractionEnabled = false
      keyboardEdge.translatesAutoresizingMaskIntoConstraints = false
      collectionView.addSubview(keyboardEdge)
      NSLayoutConstraint.activate([
        keyboardEdge.topAnchor.constraint(equalTo: collectionView.keyboardLayoutGuide.topAnchor),
        keyboardEdge.leadingAnchor.constraint(equalTo: collectionView.frameLayoutGuide.leadingAnchor),
        keyboardEdge.widthAnchor.constraint(equalToConstant: 0),
        keyboardEdge.heightAnchor.constraint(equalToConstant: 0),
      ])
      let tap = UITapGestureRecognizer(target: tapsUnderLines, action: #selector(TapsUnderLines.tapped(_:)))
      tap.delegate = tapsUnderLines
      tap.cancelsTouchesInView = false
      collectionView.addGestureRecognizer(tap)
      collectionView.delegate = listTouches
      // The list's own drag and drop moves lines (D69); off by default on the iPhone.
      collectionView.dragDelegate = lineDrag
      collectionView.dropDelegate = lineDrag
      collectionView.dragInteractionEnabled = dragsLines
      // A larger text size grows the rows above the line being typed and pushes it down, under the keyboard. The
      // rows are measured again in the layout after the cells take the new size, so the caret is looked for then.
      registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
        // The run loop's next turn, as a line's deferred paste (`LineTextView.replaceSoon`).
        self.perform(#selector(self.revealCaretAfterTextSizeChange), with: nil, afterDelay: 0, inModes: [.common])
      }
    }

    @objc private func revealCaretAfterTextSizeChange() {
      // The list at the caret: its rows measured again at the new size, and placed again by them.
      if caretListAnchor != nil {
        collectionView.layoutIfNeeded()
        placeCaretList()
      }
      guard let line = focusedLine else { return }
      collectionView.layoutIfNeeded()
      revealCaret(of: line, animated: false)
    }

    public override func viewDidLayoutSubviews() {
      super.viewDidLayoutSubviews()
      followKeyboard()
      // The width crossed the badge's with the list open (an iPad turned, a Mac window resized): the rows say so now,
      // not at the next keystroke.
      if let state = dateList, isWideForBadges != dateRowsShownWide, let line = lineView(for: state.row) {
        showDateRows(state, in: line, highlight: .keptByTitle)
      }
      guard caretListAnchor != nil, let caretList else { return }
      // Hit-testing follows the subviews' order, not `zPosition`: cells the layout added go under the panel.
      if collectionView.subviews.last !== caretList { collectionView.bringSubviewToFront(caretList) }
      // A scroll lays the list out after its `scrollViewDidScroll` placed the panel: one placement a frame, so the
      // layout places it only when something it is placed by changed (rows added above the line, the width, the
      // keyboard, the text size).
      guard let inputs = caretListInputs(), inputs != placedWith else { return }
      place(caretList, by: inputs)
    }

    // MARK: the list at the caret

    /// The list at the caret, made at its first show (Ruling 14); nil until then.
    private(set) var caretList: CaretList?
    /// How many times the list was placed (tests bound it).
    private(set) var caretListPlacements = 0

    // MARK: the formatting bar

    /// Where the bar's items go (Ruling 9): set from the idiom at load; tests set it.
    var barPlacement: BarPlacement = .none {
      didSet { if barPlacement != oldValue { barPlacementChanged(from: oldValue) } }
    }
    /// What the bar shows; nil while no line has the keyboard.
    private(set) var barState: BarState?
    /// How many times the bar's row facts were read (Correction 3: at a new row and after a redraw only).
    private(set) var barRowReads = 0
    /// How many times the bar was refreshed (once per keystroke).
    private(set) var barRefreshes = 0
    /// The row facts read last; nil once a redraw may have changed them.
    fileprivate var barRow: BarRowFacts?
    /// While a restructure redraws and places the caret, the bar is not refreshed: its one refresh comes at the end,
    /// with the caret placed on its row, so the row facts are read once and are that row's (Ruling P25).
    private var barHeldForRestructure = false
    /// The line the bar was refreshed for last, and the undo manager it hears (each line has its own).
    fileprivate weak var barLine: LineTextView?
    fileprivate weak var heardUndoManager: UndoManager?
    /// The bar, made when it is first shown (never on the Mac's placement).
    var formattingBar: FormattingBar {
      if let madeFormattingBar { return madeFormattingBar }
      let made = makeFormattingBar()
      madeFormattingBar = made
      return made
    }
    private var madeFormattingBar: FormattingBar?
    /// Whether the bar was made (tests: the Mac's placement makes none).
    var hasFormattingBar: Bool { madeFormattingBar != nil }
    /// What the shown list is placed against: the line and its words from the `/` to the caret (UTF-16). Nil while the
    /// list is hidden.
    private var caretListAnchor: (line: LineTextView, range: NSRange)?
    /// What the list was last placed by.
    private var placedWith: CaretListInputs?

    /// The last change `absorb` gave the page from a line, for the `/` check, which consumes it.
    struct TypedRead: Equatable {
      let row: String
      /// UTF-16, in the line's words before the change.
      let start: Int
      let inserted: String
      var endsComposition: Bool
    }

    /// The `/` list open in a row: where its query starts (the `/`'s offset when typed; the caret's when the bar's `+`
    /// opened it, Ruling 1), the query read last, the UTF-16 length of the last query that listed an item, the items
    /// listed, and how it was opened.
    struct SlashState: Equatable {
      let row: String
      let trigger: Int
      var query: String
      var usefulLength: Int
      var items: [SlashList.Item]
      var opener: EditablePage.SlashOpener = .typed
      /// Opened by `+`: the line's words before `trigger` (UTF-16, a chip one unit), its anchor, as the `/` is a typed
      /// list's. Nil for a typed list.
      var prefix: String? = nil

      /// The offset the query starts at: after the `/`, or at `trigger` itself when no `/` was typed.
      var queryStart: Int { opener == .typed ? trigger + 1 : trigger }

      /// Whether the list still stands where it was opened in `words`: its `/` at `trigger`, or, opened by `+`, the
      /// words before `trigger` the same. Otherwise the query would be words he did not type there, and it closes.
      func isAnchored(in words: NSString) -> Bool {
        switch opener {
        case .typed: trigger < words.length && words.character(at: trigger) == 0x2F
        case .button: trigger <= words.length && prefix == words.substring(to: trigger)
        }
      }
    }

    /// The `/` list open, shown or hidden (Ruling 3); nil while it is closed.
    private(set) var slash: SlashState?
    /// Times the filter ran (tests).
    private(set) var slashFilterRuns = 0
    /// Set by `absorb`, taken by `lineTextDidChange`.
    private var lastRead: TypedRead?

    /// The `@` list open in a row: its `@`'s offset, the query read last, the rows listed.
    struct DateListState: Equatable {
      let row: String
      let trigger: Int
      var query: String
      var items: [DateList.Item]
      /// Whether the query was last read while text was marked: a commit leaves the words the same and still reads
      /// them again.
      var composing = false
    }

    /// The `@` list open; nil while it is closed (it closes rather than hides when nothing could be a date).
    private(set) var dateList: DateListState?
    /// Whether the date rows shown were made at the badge's width: a width that crosses it shows them again.
    private var dateRowsShownWide = false
    /// Times `DateList.items` ran (tests).
    private(set) var dateReadRuns = 0
    /// Makes a chip's event id (tests set it).
    var makeEventID: () -> String = { UUID().uuidString.lowercased() }

    /// What the line's list actions were made for: the list, its row and the rows it showed.
    private struct ListActionsKey: Equatable {
      let row: String
      let list: OpenList
      let rows: [CaretList.Row]
    }

    /// The line's list actions made last (Ruling 15); let go when the list hides.
    private var listActionsMade: (key: ListActionsKey, actions: [UIAccessibilityCustomAction])?

    /// Everything the panel's frame is worked from, in the visible bounds' coordinates, with the offset that turns it
    /// into the list's content coordinates.
    private struct CaretListInputs: Equatable {
      let rows: Int
      let rowHeight: CGFloat
      /// The rows as laid out at the panel's width.
      let rowsHeight: CGFloat
      let accessibilitySizes: Bool
      let anchor: CGRect
      let bounds: CGRect
      let keyboardTop: CGFloat
      let rightToLeft: Bool
      let offset: CGPoint
    }

    /// Shows `rows` at `anchor` (UTF-16, from the `/` to the caret) of `line`; no rows hides the view, which stays made.
    /// `highlight`: where the highlight goes (`CaretList.show`). `opening`: the list just opened; its scroll
    /// indicators are flashed when its rows are taller than the panel (R22), never at a later show.
    func showCaretList(
      _ rows: [CaretList.Row], anchor: NSRange, in line: LineTextView, highlight: CaretList.Highlight = .first,
      opening: Bool = false, onPick: @escaping (Int) -> Void
    ) {
      guard !rows.isEmpty else {
        hideCaretList()
        return
      }
      let host = caretList ?? makeCaretList()
      host.onPick = onPick
      host.show(rows, highlight: highlight)
      host.isHidden = false
      caretListAnchor = (line, anchor)
      placeCaretList()
      if opening, let placed = placedWith, placed.rowsHeight > host.bounds.height + 0.5 { host.flashIndicators() }
    }

    func hideCaretList() {
      caretListAnchor = nil
      placedWith = nil
      caretList?.isHidden = true
      // A pick handed on after the list is gone would act on a query no longer there.
      caretList?.onPick = nil
      listActionsMade = nil
      // Nothing is measured while no list shows: the measuring list is not kept for it.
      CaretList.dropMeasuringList()
    }

    private func makeCaretList() -> CaretList {
      let host = CaretList()
      // Above the tint and the drop line (`zPosition` 1000), which the rows' cells hold too (Ruling 14).
      host.layer.zPosition = 1001
      collectionView.addSubview(host)
      caretList = host
      return host
    }

    /// Whether `point` (the page list's coordinates) lies on the shown list at the caret: a touch there is the panel's,
    /// never the page's (no tap under the last line, no lift of the row under it).
    func caretListHolds(_ point: CGPoint) -> Bool {
      guard caretListAnchor != nil, let caretList else { return false }
      return caretList.frame.contains(point)
    }

    /// A scroll of the page: the panel, laid out in its content, moved with its line; it is placed again (below or
    /// above, its height) as the web's `autoUpdate` does. No scroll closes it (Correction 14).
    fileprivate func pageDidScroll() {
      guard caretListAnchor != nil else { return }
      placeCaretList()
    }

    private func placeCaretList() {
      guard let caretList, let inputs = caretListInputs() else { return }
      place(caretList, by: inputs)
    }

    /// The web's placement (`CaretListPlacement`) in the visible bounds: the collection view's frame under its top
    /// inset (Ruling 11), the origin at the frame's top. The panel is a subview in the list's content coordinates, so
    /// the frame is offset by `contentOffset` and moves with its line between placements. No inset or offset of the
    /// page changes: the panel floats over the rows, as the web's menu does.
    private func place(_ caretList: CaretList, by inputs: CaretListInputs) {
      caretListPlacements += 1
      placedWith = inputs
      let placed = CaretListPlacement.frame(
        rows: inputs.rows, rowHeight: inputs.rowHeight, rowsHeight: inputs.rowsHeight,
        accessibilitySizes: inputs.accessibilitySizes,
        anchor: inputs.anchor, bounds: inputs.bounds, keyboardTop: inputs.keyboardTop, rightToLeft: inputs.rightToLeft)
      caretList.frame = placed.offsetBy(dx: inputs.offset.x, dy: inputs.offset.y)
    }

    /// The shown list's inputs read off the screen now; nil while it is hidden.
    private func caretListInputs() -> CaretListInputs? {
      guard let caretList, let shownAt = caretListAnchor else { return nil }
      let line = shownAt.line
      let list = collectionView
      let offset = list.contentOffset
      let top = list.adjustedContentInset.top
      let accessibilitySizes = list.traitCollection.preferredContentSizeCategory.isAccessibilityCategory
      let bounds = CGRect(x: 0, y: top, width: list.bounds.width, height: list.bounds.height - top)
      let width = CaretListPlacement.panelWidth(accessibilitySizes: accessibilitySizes, in: bounds)
      // The rows first: at the unit row's width they measure it in the same list (`rowsHeight`).
      let rowsHeight = caretList.rowsHeight(width: width)
      // The guide's frame is in the list's bounds, which move with the offset at once (measured, Task 4).
      return CaretListInputs(
        rows: caretList.rows.count, rowHeight: caretList.rowHeight, rowsHeight: rowsHeight,
        accessibilitySizes: accessibilitySizes,
        anchor: line.convert(rect(of: shownAt.range, in: line), to: list).offsetBy(dx: -offset.x, dy: -offset.y),
        bounds: bounds,
        keyboardTop: list.keyboardLayoutGuide.layoutFrame.minY - offset.y,
        rightToLeft: line.effectiveUserInterfaceLayoutDirection == .rightToLeft, offset: offset)
    }

    /// The union of `range`'s rects in `line` (the caret's rect when it has none).
    private func rect(of range: NSRange, in line: LineTextView) -> CGRect {
      let length = (line.text as NSString).length
      let location = min(range.location, length)
      guard let start = line.position(from: line.beginningOfDocument, offset: location),
        let end = line.position(from: start, offset: min(range.length, length - location)),
        let span = line.textRange(from: start, to: end)
      else { return line.caretRect(for: line.endOfDocument) }
      let union = line.selectionRects(for: span).map(\.rect).filter { !$0.isNull && !$0.isInfinite }
        .reduce(CGRect.null) { $0.union($1) }
      return union.isNull ? line.caretRect(for: start) : union
    }

    /// Draws a page that is not edited. A row that is the same as before is left alone, one whose content or status
    /// changed is reconfigured in place, and the scroll position is kept. The first call, and the first for another
    /// page, do not animate.
    ///
    /// `index` is of `workspace` (the caller's to keep true) and is what every row's facts are read with, here and in
    /// each later draw of that workspace (a new today, a key that restructures the page): the list builds none of its
    /// own. Nil builds one, for a host that has none.
    ///
    /// `guests`: the rows drawn among the page's that are not its lines (`GuestRow`); [] removes them, and nil keeps
    /// those shown while the page is the same one (a host draws every state it has) but gives another page none, so
    /// no guest of one page is drawn on the next. The page and its guests in one call, so a guest can leave in the
    /// update that brings the row it became. The same in `edit` and `replace`.
    public func show(page: Page, in workspace: Workspace, index: TodoIndex? = nil, guests: [GuestRow]? = nil) {
      if slash != nil { closeSlash() }
      if dateList != nil { closeDateList() }
      finishEditing()
      adopt(index, of: workspace)
      take(guests, for: page.id, afresh: false)
      editedPage = nil
      heldReplace = nil
      shownPage = page
      let rows = BlockRows.rows(
        for: Document.blocks(page.document), in: workspace, facts: factsSource(in: workspace, pageDate: page.date))
      draw(rows, pageID: page.id, pageDate: page.date, in: workspace, editable: [])
    }

    /// The guests for page `pageID` about to be drawn: those given, else the ones shown while it is the page shown now
    /// (`afresh`: another page with the same id), else none.
    private func take(_ guests: [GuestRow]?, for pageID: String, afresh: Bool) {
      if let guests {
        take(guests)
      } else if afresh || pageID != shownPageID {
        take([])
      }
    }

    /// Keeps the index its host handed with `workspace`, for the draws that follow.
    private func adopt(_ index: TodoIndex?, of workspace: Workspace) {
      if let index { factsIndex = (workspace, index) }
    }

    /// The index of `workspace` the list holds, if it holds one: a keystroke finds each row's to-do through it. Nil when
    /// the host handed none of this workspace and nothing has drawn facts for it yet (no today, or a workspace value
    /// the last draw did not see); the rows then search the workspace's list, as they did, since a keystroke must not
    /// build an index.
    private func heldIndex(of workspace: Workspace) -> TodoIndex? {
      guard let cached = factsIndex, cached.workspace == workspace else { return nil }
      return cached.index
    }

    /// What the rows' facts are read with now: nil without a today. An index is built only for a workspace the host
    /// handed none of; a workspace value handed on unchanged compares by its storage, at no cost.
    private func factsSource(in workspace: Workspace, pageDate: LocalDate?) -> BlockRows.FactsSource? {
      guard let today else { return nil }
      let index: TodoIndex
      if let cached = factsIndex, cached.workspace == workspace {
        index = cached.index
      } else {
        index = TodoIndex(workspace)
        indexesBuilt += 1
        factsIndex = (workspace, index)
      }
      return BlockRows.FactsSource(today: today, pageDate: pageDate, index: index)
    }

    /// Today changed: the page is drawn again in the workspace it was drawn in, and only the rows whose facts changed
    /// are redrawn, in place (`draw`).
    private func drawAgainForToday() {
      guard let workspace, let pageID = shownPageID else { return }
      if editedPage != nil {
        // A line's resign is under way: its draw, once the line has let the keyboard go, reads the new today.
        guard redrawAfterResign == nil else { return }
        // The row being composed in is pinned with the facts it had: they are drawn when the composition ends.
        if isComposing { composingRowFactsAreStale = true }
        redraw(pageID: pageID, pageDate: pageDate, in: workspace)
      } else if let shownPage {
        show(page: shownPage, in: workspace)
      }
    }

    /// Shows a page for editing. `page` is the workspace's (the draft's document when it has one). The page that is
    /// being edited, given again, is a change from outside, as `replace`; unless `afresh`: then it is another page with
    /// the same id (another account's), and what he composed is committed into the one before first.
    /// `index` and `guests` as in `show`.
    public func edit(
      page: Page, in workspace: Workspace, index: TodoIndex? = nil, afresh: Bool = false, guests: [GuestRow]? = nil
    ) {
      if !afresh, editedPage != nil, page.id == shownPageID {
        replace(document: page.document, in: workspace, index: index, guests: guests)
        return
      }
      if slash != nil { closeSlash() }
      if dateList != nil { closeDateList() }
      finishEditing()
      // Another account's page, even with the same id: nothing of a jump on the one before is kept or tinted.
      if afresh { endJump() }
      adopt(index, of: workspace)
      take(guests, for: page.id, afresh: afresh)
      editedPage = EditablePage(document: page.document, pageDate: page.date)
      shownPage = nil
      heldReplace = nil
      redraw(pageID: page.id, pageDate: page.date, in: workspace)
    }

    /// Before another page: what he composed is committed into the page it was composed in, and reported for it,
    /// nothing deferred lands in a line afterwards, and the keyboard is put away, so nothing of this page is read into
    /// the next.
    private func finishEditing() {
      guard editedPage != nil else { return }
      leavingPage = true
      for line in lines where line.markedTextRange != nil { line.unmarkText() }
      leavingPage = false
      for line in lines { line.cancelPendingReplacement() }
      // The next page is drawn by the caller; this one is not drawn again as the keyboard goes.
      redrawAfterResign = nil
      collectionView.endEditing(true)
      redrawAfterResign = nil
      // The line given up just now may have asked to be taken out for its guest (`lineDidEndEditing`): that was this
      // page's, and the next is drawn by the caller.
      NSObject.cancelPreviousPerformRequests(
        withTarget: self, selector: #selector(hideLinesTheCaretLeft), object: nil)
      // The next page is drawn afresh, with every row's facts.
      composingRowFactsAreStale = false
      // Its line was not found to commit (its cell had gone): the composition ends with nothing read.
      if composingRow != nil {
        composingRow = nil
        onComposingChange?(false)
      }
    }

    /// Commits the marked text of the line that holds it, in place: the caret and the keyboard stay, the committed
    /// words are reported through `onChange` once. Nothing when no line composes.
    ///
    /// The host calls it before it sends a change the page must not be under while words are only composed (a row
    /// action, §11.4 step 1). The commit takes the keyboard's own path (`unmarkText`), so a change held meanwhile is
    /// merged as it would be then.
    public func commitComposition() {
      guard isComposing else { return }
      committingFromOutside = true
      for line in lines where line.markedTextRange != nil { line.unmarkText() }
      committingFromOutside = false
      // The marked text can end without the line being told (an edit of its text outside the input system): the
      // composing row's line is read as a commit is. With no line to read, the composition ends with nothing read,
      // as in `finishEditing`. Either way the host never sends a change over a page still composing.
      if let id = composingRow, let line = lineView(for: id), line.markedTextRange == nil {
        read(line)
        // No report of the line follows to take what it read: it opens no list later.
        lastRead = nil
      }
      if composingRow != nil {
        composingRow = nil
        // The page already is the latest from outside; drawn again, the row that was pinned is drawn from it.
        if let held = heldReplace, let pageID = shownPageID {
          heldReplace = nil
          redraw(pageID: pageID, pageDate: pageDate, in: held.workspace)
        } else {
          drawStaleFactsNow()
        }
        onComposingChange?(false)
      }
    }

    /// Replaces the page from outside (a merge, a load) keeping the caret where its line still exists. When its row is
    /// not in the new page, the caret goes to the end of the nearest line above that is (or to the start of the first
    /// line), and the keyboard stays up (`draw`). While he composes, every row but the composing one is drawn from it at once; that row's part waits until the
    /// composition ends, when his composed words and this page are merged (`commitHeld`).
    ///
    /// `index` and `guests` as in `show`.
    public func replace(document: String, in workspace: Workspace, index: TodoIndex? = nil, guests: [GuestRow]? = nil) {
      guard let editedPage, let pageID = shownPageID else { return }
      adopt(index, of: workspace)
      if let guests { take(guests) }
      // A line's resign is under way and its merge is drawn once the line has let the keyboard go: drawn now, this
      // page would be drawn over by that draw's older workspace. It is that draw's page and workspace instead.
      if redrawAfterResign != nil {
        self.editedPage = replacing(editedPage, with: document)
        redrawAfterResign?.workspace = workspace
        return
      }
      if isComposing {
        heldReplace = (heldReplace?.base ?? editedPage.document, document, workspace)
      }
      self.editedPage = replacing(editedPage, with: document)
      redraw(pageID: pageID, pageDate: pageDate, in: workspace)
    }

    /// The page made from `document` in place of `page`. It still names the rows he removed one at a time that it
    /// does not hold, so a redraw that is not about his words (a tick) does not take them out of the next save.
    private func replacing(_ page: EditablePage, with document: String) -> EditablePage {
      var next = EditablePage(document: document, pageDate: pageDate)
      next.carryRemovedRows(page.singleDeleteIds)
      return next
    }

    /// Draws the page being edited from its blocks. The row being composed in stays as it is on screen, where it was,
    /// whatever the page now holds for it.
    private func redraw(pageID: String, pageDate: LocalDate?, in workspace: Workspace) {
      guard let editedPage else { return }
      // The page's structure may have changed: the bar reads its row facts again, at the end of this redraw.
      barRow = nil
      var rows = BlockRows.rows(
        for: editedPage.blocks, in: workspace, facts: factsSource(in: workspace, pageDate: pageDate))
      var editable = editedPage.isReadable ? Set(editedPage.textBlocks) : []
      let pinned = composingRow.flatMap { id in rowsByID[id].map { (id: id, row: $0) } }
      if let pinned {
        if let index = rows.firstIndex(where: { $0.id == pinned.id }) {
          rows[index] = pinned.row
        } else {
          // After the nearest row above it that is still there.
          let above = orderedIDs.prefix { $0 != pinned.id }.reversed().first { id in rows.contains { $0.id == id } }
          let index = above.flatMap { id in rows.firstIndex { $0.id == id } }.map { $0 + 1 } ?? 0
          rows.insert(pinned.row, at: index)
        }
        editable.insert(pinned.id)
      }
      // Every row, the one composed in included, is drawn from this page and today.
      if pinned == nil { composingRowFactsAreStale = false }
      draw(rows, pageID: pageID, pageDate: pageDate, in: workspace, editable: editable, pinned: pinned?.id)
      // Ruling 8: an open list is read again after every redraw, and closes when its `/` is no longer where it was.
      if slash != nil { readSlashAfterRedraw() }
      if dateList != nil { readDateListAfterRedraw() }
      // Correction 3: the row facts are read again after every redraw, one from outside included, with no keystroke.
      if focusedLine != nil { refreshBar() }
    }

    /// `pinned`: a row that is not redrawn, however the page or the workspace draws it now.
    private func draw(
      _ rows: [BlockRow], pageID: String, pageDate: LocalDate?, in workspace: Workspace, editable: Set<String>,
      pinned: String? = nil
    ) {
      var newRows: [String: BlockRow] = [:]
      var newDrawn: [String: AttributedString] = [:]
      var depths: [String: Int] = [:]
      for row in rows {
        newRows[row.id] = row
        depths[row.id] = row.depth
        switch row.kind {
        case .text, .todo:
          // A line that is edited is drawn by its runs, a chip one position wide; one that is only shown as 1a drew it,
          // but for its chips, each one position wide too. Either way each chip carries its face, read against today.
          newDrawn[row.id] =
            row.id == pinned
            ? drawn[row.id]
            : editable.contains(row.id)
              ? InlineAttributedText.make(InlineContent(row.content), pageDate: pageDate, today: today, in: workspace)
              : InlineAttributedText.make(row.content, pageDate: pageDate, today: today, in: workspace)
        case .separator, .placeholder: break
        }
      }
      let ids = rows.map(\.id)
      let changed = ids.filter {
        $0 != pinned && rowsByID[$0] != nil
          && (rowsByID[$0] != newRows[$0] || drawn[$0] != newDrawn[$0]
            || editableIDs.contains($0) != editable.contains($0))
      }
      // Read before the items are made: the line he is in is never taken out of the list.
      let focus = focusedLine.flatMap { line in line.rowID.map { (id: $0, selection: line.selectedRange) } }
      let inUse = Set([focus?.id, pinned, revealedLine].compactMap { $0 })
      let (items, hidden) = ListItem.items(lines: ids, guests: guests, depths: depths) { id in
        !inUse.contains(id) && Self.isEmptyLeaf(id, in: rows)
      }
      let listedBefore = Set(orderedItems)
      let listedNow = Set(items)
      // A guest drawn before and now whose look changed; one that comes or goes is an item inserted or deleted.
      let changedGuests = guests.map(\.id).filter { id in
        drawnGuests[id] != guestsByID[id] && listedBefore.contains(.guest(id)) && listedNow.contains(.guest(id))
      }
      self.pageDate = pageDate
      self.workspace = workspace
      editableIDs = editable
      if pageID == shownPageID, changed.isEmpty, ids == orderedIDs, changedGuests.isEmpty, items == orderedItems {
        return
      }
      // Guests came, went, changed or follow another line, or a line was taken out for one or put back.
      let guestsMoved =
        !changedGuests.isEmpty || Self.guestPlaces(items) != Self.guestPlaces(orderedItems) || hidden != hiddenLines

      // The row holding the caret is not in the new page (the server moved its to-do to another day): where the
      // caret goes instead, among the lines the list shows now, and that line's text view while the list still shows
      // the rows as they were.
      let leaving = focus.flatMap { newRows[$0.id] == nil ? $0.id : nil }
      let successor = leaving.flatMap {
        Self.caret(afterLeaving: $0, from: orderedIDs, to: ids, editable: editable.subtracting(hidden))
      }
      let successorLine = successor.flatMap { lineView(for: $0.row) }
      // Only a row listed before and now is redrawn in place: one put back is inserted, one taken out deleted, and a
      // reconfigure or reload of either would throw.
      let redrawn = changed.filter { listedBefore.contains(.line($0)) && listedNow.contains(.line($0)) }
      let oldRows = rowsByID
      rowsByID = newRows
      drawn = newDrawn
      orderedIDs = ids
      orderedItems = items
      hiddenLines = hidden
      drawnGuests = guestsByID
      var snapshot = NSDiffableDataSourceSnapshot<Section, ListItem>()
      snapshot.appendSections([.main])
      snapshot.appendItems(items)
      // A reconfigure must get the same kind of cell back; a row that now needs another gets a fresh one.
      let (reloaded, reconfigured) = redrawn.reduce(into: ([String](), [String]())) { split, id in
        let sameCell = oldRows[id].map { CellKind($0.kind) } == newRows[id].map { CellKind($0.kind) }
        if sameCell { split.1.append(id) } else { split.0.append(id) }
      }
      snapshot.reconfigureItems(reconfigured.map(ListItem.line) + changedGuests.map(ListItem.guest))
      snapshot.reloadItems(reloaded.map(ListItem.line))
      // Another page (another day) is not a diff of the one before: animated, its rows would slide in as the old
      // ones slide out. Redraws of the same page animate, so a tick's symbol transition plays.
      let animated = pageID == shownPageID
      if !animated { endJump() }
      shownPageID = pageID
      redrawnRows = redrawn
      redrawnGuests = changedGuests
      // A reconfigured row keeps its cell, and its text view the caret; a reloaded one has a new cell to give it to,
      // and the keyboard is held meanwhile.
      let rebuilt = focus.map { reloaded.contains($0.id) } == true
      if rebuilt, let line = focusedLine { holdKeyboard(from: line) }
      // The list resigns a first responder in a cell it takes away, and with no other the keyboard goes down: the
      // keyboard leaves the row before the row leaves the list. Straight to the caret's line when the list shows it
      // and keeps its cell, else held until that line is in the list; with no line left, given up first.
      if leaving != nil, let line = focusedLine {
        if let successor {
          let handed =
            !reloaded.contains(successor.row) && successorLine.map { $0.isEditable && $0.becomeFirstResponder() } == true
          if !handed { holdKeyboard(from: line) }
        } else {
          line.resignFirstResponder()
        }
      }
      // Guests that come, go or change while a line holds the keyboard do not move it: the change is drawn at once and
      // the list moved by as much as the line was (§13.6); animated, the line would slide away and back. Not when the
      // line itself leaves or is rebuilt: then the caret's landing on a line is what is kept, not its place.
      let kept = focus.flatMap { focus in
        guestsMoved && animated && leaving == nil && !rebuilt
          ? onScreen(ofLine: focus.id).map { (id: focus.id, onScreen: $0) } : nil
      }
      appliedAnimated.append(animated && kept == nil)
      if let kept {
        dataSource.apply(snapshot, animatingDifferences: false)
        keep(line: kept.id, at: kept.onScreen)
      } else {
        dataSource.apply(snapshot, animatingDifferences: animated)
      }
      snapshotApplied()
      if let focus, rebuilt {
        place(caretIn: focus.id, selection: focus.selection)
        releaseKeyboardHold()
      }
      if let successor {
        place(caretIn: successor.row, selection: successor.selection)
        releaseKeyboardHold()
      }
    }

    /// Each drawn guest with the line it follows (nil: before the first), in order.
    private static func guestPlaces(_ items: [ListItem]) -> [GuestPlace] {
      var places: [GuestPlace] = []
      var line: String?
      for item in items {
        switch item {
        case .line(let id): line = id
        case .guest(let id): places.append(GuestPlace(guest: id, line: line))
        }
      }
      return places
    }

    private struct GuestPlace: Equatable {
      let guest: String
      let line: String?
    }

    /// Whether row `id` holds nothing of his that a guest in its place would hide: a line (a text row or a to-do) with
    /// no words and no inline item, and no row nested under it. Whether he is in it is the caller's.
    private static func isEmptyLeaf(_ id: String, in rows: [BlockRow]) -> Bool {
      guard let index = rows.firstIndex(where: { $0.id == id }) else { return false }
      let row = rows[index]
      switch row.kind {
      case .text, .todo: break
      case .separator, .placeholder: return false
      }
      // A link with no words is an inline item still.
      let holdsNothing = InlineContent(row.content).items.allSatisfy { item in
        if case .text(let text, _) = item { text.isEmpty } else { false }
      }
      guard holdsNothing else { return false }
      return index + 1 == rows.count || rows[index + 1].depth <= row.depth
    }

    /// Where the caret goes when its row `id` leaves the page: the end of the nearest line above it in the order on
    /// screen before (as for the pinned row in `redraw`) that is still on the page and takes a caret, wherever the new
    /// page puts it; with none, the start of the new page's first line that takes one; nil when no line takes a caret.
    /// `editable` holds only the lines the new list shows, so the arrows' way and this one pass a line a guest is in
    /// the place of.
    private static func caret(
      afterLeaving id: String, from before: [String], to after: [String], editable: Set<String>
    ) -> (row: String, selection: NSRange)? {
      let remaining = Set(after).intersection(editable)
      if let line = before.prefix(while: { $0 != id }).reversed().first(where: remaining.contains) {
        return (line, NSRange(location: Int.max, length: 0))
      }
      return after.first(where: remaining.contains).map { ($0, NSRange(location: 0, length: 0)) }
    }

    /// A text view of the screen's own, out of sight, that holds the keyboard while the row that had it is rebuilt or
    /// removed: the list resigns a first responder in a cell it takes away, and with no other the keyboard goes down
    /// and comes up again. Moving it straight from line to line keeps it up.
    private lazy var keyboardHolder: UITextView = {
      let holder = UITextView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
      holder.alpha = 0
      holder.isScrollEnabled = false
      holder.isAccessibilityElement = false
      holder.accessibilityElementsHidden = true
      collectionView.addSubview(holder)
      return holder
    }()

    func holdKeyboard(from line: LineTextView) {
      guard line.isFirstResponder else { return }
      // Where the line is, so a list that scrolls its first responder into view has nothing to scroll to.
      keyboardHolder.frame = line.convert(line.bounds, to: collectionView)
      Self.takeKeyboard(of: line, to: keyboardHolder)
      // iPad's shortcuts bar keeps Aa and `+` while the holder has the keyboard, as the phone's accessory is kept; the
      // line that takes the keyboard back takes them back.
      if barPlacement == .assistantItem { formattingBar.placeGroups(in: keyboardHolder.inputAssistantItem) }
      keyboardHolder.becomeFirstResponder()
    }

    /// Everything that decides which keyboard a text view shows, from `line` to `holder`, so the keyboard does not
    /// change while it is held.
    private static func takeKeyboard(of line: UITextView, to holder: UITextView) {
      holder.autocapitalizationType = line.autocapitalizationType
      holder.autocorrectionType = line.autocorrectionType
      holder.spellCheckingType = line.spellCheckingType
      holder.smartQuotesType = line.smartQuotesType
      holder.smartDashesType = line.smartDashesType
      holder.smartInsertDeleteType = line.smartInsertDeleteType
      holder.inlinePredictionType = line.inlinePredictionType
      holder.mathExpressionCompletionType = line.mathExpressionCompletionType
      holder.writingToolsBehavior = line.writingToolsBehavior
      holder.allowedWritingToolsResultOptions = line.allowedWritingToolsResultOptions
      holder.keyboardType = line.keyboardType
      holder.keyboardAppearance = line.keyboardAppearance
      holder.returnKeyType = line.returnKeyType
      holder.enablesReturnKeyAutomatically = line.enablesReturnKeyAutomatically
      holder.isSecureTextEntry = line.isSecureTextEntry
      holder.textContentType = line.textContentType
      holder.passwordRules = line.passwordRules
      holder.inputView = line.inputView
      holder.inputAccessoryView = line.inputAccessoryView
    }

    /// The hold ends: a line has taken the keyboard, or, when none could, it goes down.
    func releaseKeyboardHold() {
      if keyboardHolder.isFirstResponder { keyboardHolder.resignFirstResponder() }
    }

    /// The number of rows the list holds, guests among them (tests and accessibility use it; nothing else does).
    var itemCount: Int { collectionView.numberOfItems(inSection: 0) }

    private func makeDataSource() -> UICollectionViewDiffableDataSource<Section, ListItem> {
      let text = UICollectionView.CellRegistration<TextBlockCell, String> { [weak self] cell, _, id in
        guard let self, let row = self.rowsByID[id], case .text(let style) = row.kind else { return }
        cell.configure(
          style: style, depth: row.depth, text: self.drawn[id] ?? AttributedString(),
          editable: self.editableIDs.contains(id), rowID: id, delegate: self.lineInput)
      }
      let todo = UICollectionView.CellRegistration<TodoBlockCell, String> { [weak self] cell, _, id in
        guard let self, let row = self.rowsByID[id], case .todo(let taskId, let status, _, let facts) = row.kind else {
          return
        }
        cell.configure(
          status: status, facts: facts, canBeTicked: row.canBeTicked, dimmed: id == self.actingRow, depth: row.depth,
          text: self.drawn[id] ?? AttributedString(),
          editable: self.editableIDs.contains(id), rowID: id, taskId: taskId, delegate: self.lineInput,
          onTick: { [weak self] in self?.onTick?(taskId) },
          onRowAction: { [weak self] kind in self?.reportRowAction(kind, row: id, taskId: taskId) ?? false },
          onLineRequested: { [weak self] line in self?.onLineRequested?(id, line) })
      }
      let separator = UICollectionView.CellRegistration<SeparatorBlockCell, String> { [weak self] cell, _, id in
        cell.configure(depth: self?.rowsByID[id]?.depth ?? 0)
      }
      let placeholder = UICollectionView.CellRegistration<PlaceholderBlockCell, String> { [weak self] cell, _, id in
        guard let self, let row = self.rowsByID[id], case .placeholder(let name) = row.kind else { return }
        cell.configure(name: name, depth: row.depth)
      }
      let guest = UICollectionView.CellRegistration<GuestRowCell, String> { [weak self] cell, _, id in
        guard let self, let guest = self.guestsByID[id] else { return }
        cell.configure(guest, dimmed: id == self.actingRow, held: self.actionsHeld) { [weak self] action in
          self?.reportGuestAction(action, of: id) ?? false
        }
      }
      let dataSource = UICollectionViewDiffableDataSource<Section, ListItem>(collectionView: collectionView) {
        [weak self] collectionView, indexPath, item in
        let id: String
        switch item {
        case .guest(let guestID):
          return collectionView.dequeueConfiguredReusableCell(using: guest, for: indexPath, item: guestID)
        case .line(let lineID): id = lineID
        }
        return switch self?.rowsByID[id].map({ CellKind($0.kind) }) {
        case .text: collectionView.dequeueConfiguredReusableCell(using: text, for: indexPath, item: id)
        case .todo: collectionView.dequeueConfiguredReusableCell(using: todo, for: indexPath, item: id)
        case .placeholder: collectionView.dequeueConfiguredReusableCell(using: placeholder, for: indexPath, item: id)
        case .separator, nil: collectionView.dequeueConfiguredReusableCell(using: separator, for: indexPath, item: id)
        }
      }
      let header = UICollectionView.SupplementaryRegistration<HeaderContainer>(
        elementKind: UICollectionView.elementKindSectionHeader
      ) { [weak self] container, _, _ in
        container.hold(self?.headerView)
      }
      dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
        collectionView.dequeueConfiguredReusableSupplementary(using: header, for: indexPath)
      }
      return dataSource
    }
  }

  // MARK: - Typing

  /// Hears the lines' text views for the screen, so their delegate methods are not part of its public face.
  @MainActor
  private final class LineInput: NSObject, LineTextViewDelegate {
    weak var screen: DocumentViewController?

    init(_ screen: DocumentViewController) {
      self.screen = screen
    }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
      guard let line = textView as? LineTextView else { return true }
      return screen?.line(line, shouldReplace: range, with: text) ?? true
    }

    func textViewDidChange(_ textView: UITextView) {
      guard let line = textView as? LineTextView else { return }
      screen?.lineTextDidChange(line)
    }

    func lineTextViewMarkedTextDidChange(_ line: LineTextView) {
      screen?.lineTextDidChange(line)
    }

    func lineTextViewDidGiveUpKeyboard(_ line: LineTextView) {
      screen?.lineDidGiveUpKeyboard(line)
    }

    func lineTextViewKeptKeyboard(_ line: LineTextView) {
      screen?.lineKeptKeyboard(line)
    }

    /// iPad's groups go on the line before it is first responder, so the keyboard reads them as it comes.
    func textViewShouldBeginEditing(_ textView: UITextView) -> Bool {
      if let line = textView as? LineTextView { screen?.placeBarGroups(on: line) }
      return true
    }

    func textViewDidBeginEditing(_ textView: UITextView) {
      guard let line = textView as? LineTextView else { return }
      // His line, not a row jumped to, is what the list keeps from now on.
      screen?.endJumpKeep()
      screen?.lineSelectionDidChange(line)
      // The caret's line shows its grip where lines drag (not the Mac, D76).
      (line.superview as? LineBlockCell)?.gripShown = screen?.dragsLines ?? false
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
      guard let line = textView as? LineTextView else { return }
      screen?.lineSelectionDidChange(line)
    }

    func textViewDidEndEditing(_ textView: UITextView) {
      guard let line = textView as? LineTextView else { return }
      (line.superview as? LineBlockCell)?.gripShown = false
      screen?.lineDidEndEditing(line)
    }

    func lineTextView(_ line: LineTextView, didPress key: EditablePage.Key) -> Bool {
      screen?.line(line, didPress: key) ?? false
    }

    func lineTextView(_ line: LineTextView, canMoveCaret direction: LineTextView.Direction) -> Bool {
      screen?.row(after: line, going: direction) != nil
    }

    func lineTextView(_ line: LineTextView, moveCaret direction: LineTextView.Direction, near point: CGPoint) {
      screen?.moveCaret(from: line, going: direction, near: point)
    }

    func lineTextViewHasRowMenu(_ line: LineTextView) -> Bool {
      screen?.hasRowMenu(line) ?? false
    }

    func lineTextViewShowRowMenu(_ line: LineTextView) {
      screen?.showRowMenu(line)
    }

    func lineTextView(_ line: LineTextView, asksForDay date: LocalDate) {
      screen?.dayAsked(date)
    }

    func lineTextViewListIsOpen(_ line: LineTextView) -> Bool {
      screen?.openList(at: line) != nil
    }

    func lineTextView(_ line: LineTextView, movesList direction: LineTextView.Direction) {
      switch screen?.openList(at: line) {
      case .slash: screen?.moveSlash(direction)
      case .date: screen?.moveDateList(direction)
      case nil: break
      }
    }

    func lineTextViewClosesList(_ line: LineTextView) {
      switch screen?.openList(at: line) {
      case .slash: screen?.closeSlash()
      case .date: screen?.closeDateList()
      case nil: break
      }
    }

    func lineTextViewListActions(_ line: LineTextView) -> [UIAccessibilityCustomAction] {
      screen?.listActions(at: line) ?? []
    }

    func lineTextView(_ line: LineTextView, toggles style: InlineStyle) {
      screen?.toggle(style, in: line)
    }

    func lineTextView(_ line: LineTextView, canSet style: LineStyle) -> Bool {
      screen?.canSetLineStyle(style, in: line) ?? false
    }

    func lineTextView(_ line: LineTextView, sets style: LineStyle) {
      screen?.setLineStyle(style, in: line)
    }

    func lineTextViewStyle(_ line: LineTextView) -> LineStyle? {
      screen?.lineStyle(of: line)
    }

    func lineTextViewAccessory(_ line: LineTextView) -> UIView? {
      screen?.accessory(for: line)
    }

    /// Over a selection the edit menu gains Strike and Code beside the system's Bold, Italic and Underline (Correction 1:
    /// `editMenu(for:suggestedActions:)` is this delegate method).
    func textView(
      _ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
      guard let line = textView as? LineTextView else { return nil }
      return screen?.editMenu(for: line, suggested: suggestedActions)
    }

    /// A tap on a date chip's pill asks for its day; any other text item (a page reference's token) does what it did.
    func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
      guard let line = textView as? LineTextView, case .textAttachment = textItem.content,
        let action = screen?.chipAction(in: line, at: textItem.range)
      else { return defaultAction }
      return action
    }

    /// A long press on a pill offers no image's menu (Copy Image, Save to Camera Roll: measured, Task 7); other text
    /// items keep theirs.
    func textView(
      _ textView: UITextView, menuConfigurationFor textItem: UITextItem, defaultMenu: UIMenu
    ) -> UITextItem.MenuConfiguration? {
      guard let line = textView as? LineTextView, case .textAttachment = textItem.content,
        screen?.chipAction(in: line, at: textItem.range) != nil
      else { return UITextItem.MenuConfiguration(preview: .default, menu: defaultMenu) }
      return nil
    }
  }

  /// Hears taps on the list for the screen: only one in the empty space under the last row is its.
  @MainActor
  private final class TapsUnderLines: NSObject, UIGestureRecognizerDelegate {
    weak var screen: DocumentViewController?

    init(_ screen: DocumentViewController) {
      self.screen = screen
    }

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
      guard let screen, let list = recognizer.view else { return false }
      return screen.takesTapUnderTheLastLine(at: recognizer.location(in: list))
    }

    @objc func tapped(_ recognizer: UITapGestureRecognizer) {
      guard let screen, let list = recognizer.view, recognizer.state == .ended else { return }
      screen.tapUnderTheLastLine(at: recognizer.location(in: list))
    }
  }

  /// Hears the list's own touches for the screen: a press on a guest tapped as a whole is highlighted and selected as
  /// the system does it, then let go of at once, and is the guest's tap. The list's focus goes where its press goes.
  @MainActor
  private final class ListTouches: NSObject, UICollectionViewDelegate {
    weak var screen: DocumentViewController?
    /// Where the last press came down, and the item there then: a snapshot applied before the finger lifts can put
    /// another row at that place.
    private var pressed: (indexPath: IndexPath, item: ListItem)?

    init(_ screen: DocumentViewController) {
      self.screen = screen
    }

    func collectionView(_ collectionView: UICollectionView, shouldHighlightItemAt indexPath: IndexPath) -> Bool {
      guard let item = screen?.listItem(at: indexPath), screen?.takesPress(item) == true else {
        pressed = nil
        return false
      }
      pressed = (indexPath, item)
      return true
    }

    func collectionView(_ collectionView: UICollectionView, didUnhighlightItemAt indexPath: IndexPath) {
      // A press that ends without a tap (slid off, cancelled, a scroll) is forgotten, so a later selection with no
      // press (the keyboard's) is the row's. On a tap this comes after the selection: UICollectionView.h gives "the
      // sequence of calls leading to selection from a user touch" as shouldHighlight, didHighlight (the touch begins),
      // then shouldSelect, didSelect, didUnhighlight (the touch lifts).
      pressed = nil
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
      screen?.takesPress(at: indexPath) ?? false
    }

    func collectionView(_ collectionView: UICollectionView, canFocusItemAt indexPath: IndexPath) -> Bool {
      // A line's cell never: its text view is what takes the keyboard.
      screen?.takesPress(at: indexPath) ?? false
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
      // The page is his to move: a row a jump put in place is no longer kept there.
      screen?.endJumpKeep()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
      screen?.pageDidScroll()
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
      screen?.scrollAnimationEnded()
    }

    func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {
      // A tap on the status bar took the page to its top: the same.
      screen?.endJumpKeep()
    }

    func collectionView(
      _ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath
    ) {
      // A row the list draws again or brings on screen while a drag is out is dimmed as a held row is.
      screen?.dimIfHeld(cell, at: indexPath)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
      collectionView.deselectItem(at: indexPath, animated: true)
      let began = pressed
      pressed = nil
      // A press that came down on another row than the one there now is nobody's. A selection with no press at that
      // place (the keyboard's) is the row's.
      if let began, began.indexPath == indexPath, began.item != screen?.listItem(at: indexPath) { return }
      (screen?.shownCell(at: indexPath) as? GuestRowCell)?.rowWasTapped()
    }
  }

  extension DocumentViewController {
    /// The action a tap on the text item at `range` of `line` runs: the chip's day asked for. Nil when the character there
    /// is not a date chip. Makes the action only: the delegate is asked several times per tap (spike, item 11).
    func chipAction(in line: LineTextView, at range: NSRange) -> UIAction? {
      let text = line.textStorage
      guard range.location < text.length,
        let value = text.attribute(InlineTextStorage.chipDate, at: range.location, effectiveRange: nil) as? String,
        let date = LocalDate(value)
      else { return nil }
      return UIAction { [weak self] _ in self?.dayAsked(date) }
    }

    /// Hands `date` to `onDateTapped`.
    func dayAsked(_ date: LocalDate) {
      onDateTapped?(date)
    }

    /// Whether a press on `item` is the list's: a guest tapped as a whole, while the actions are not held; never a line,
    /// whose touches are its text view's.
    func takesPress(_ item: ListItem) -> Bool {
      guard !actionsHeld, case .guest(let id) = item else { return false }
      return guestsByID[id]?.tap != nil
    }

    fileprivate func takesPress(at indexPath: IndexPath) -> Bool {
      listItem(at: indexPath).map(takesPress) ?? false
    }

    fileprivate func listItem(at indexPath: IndexPath) -> ListItem? {
      dataSource.itemIdentifier(for: indexPath)
    }
  }

  // MARK: - The jump

  extension DocumentViewController {
    /// Where a scroll puts its row.
    public enum ScrollPosition: Hashable, Sendable {
      /// The row's top at the top of what the list shows, under its top inset (1d.1's, the default).
      case top
      /// The row's top a third of the way down the list's frame under its top inset and above its bottom safe area (the
      /// keyboard not counted), as the web's `jumpToBlock`; as far as the content allows.
      case thirdDown
    }

    /// 1.5 seconds (the web's `block-flash`).
    public static let tintDuration: Duration = .seconds(1.5)

    /// The row's background tinted the accent colour at 0.15 opacity, fading out over 1.5 seconds (ease out); with
    /// Reduce Motion, shown for 1.5 seconds and gone. On a view of the list's own over the row's frame, so a
    /// reconfigure or reload of the cell does not cut it short; a second tint replaces the first. False when the list
    /// does not draw it. On both paths the view is taken away when `tintSleep(tintDuration)` returns (the fade runs
    /// beside that wait), so the wait is the one clock tests hold.
    @discardableResult public func tint(row rowID: String) -> Bool {
      tint(.line(rowID))
    }

    /// The same for a guest row, by its id.
    @discardableResult public func tint(guest guestID: String) -> Bool {
      tint(.guest(guestID))
    }

    private func tint(_ item: ListItem) -> Bool {
      guard let indexPath = dataSource.indexPath(for: item) else { return false }
      let list = collectionView
      list.layoutIfNeeded()
      guard let row = list.layoutAttributesForItem(at: indexPath)?.frame else { return false }
      endTint()
      let view = UIView(frame: row)
      view.backgroundColor = list.tintColor.withAlphaComponent(0.15)
      view.isUserInteractionEnabled = false
      // Above the cells, which the list may add after it as it scrolls.
      view.layer.zPosition = 1
      list.addSubview(view)
      tintView = view
      tinted = item
      // VoiceOver goes to the row pointed at, so his next swipe goes on from there.
      if let cell = shownCell(at: indexPath) { postsAccessibilityNotification(.layoutChanged, cell) }
      if !reducesMotion() {
        UIView.animate(
          withDuration: Self.seconds(Self.tintDuration), delay: 0,
          options: [.curveEaseOut, .allowUserInteraction]
        ) { view.alpha = 0 }
      }
      tints += 1
      let tint = tints
      let sleep = tintSleep
      let duration = Self.tintDuration
      // The wait runs off the main actor, and its end comes back on the run loop: a test turns the run loop meanwhile.
      tintWait = Task.detached { [weak self] in
        do { try await sleep(duration) } catch { return }
        let screen = self
        RunLoop.main.perform(inModes: [.common]) {
          MainActor.assumeIsolated { screen?.endTint(ifStill: tint) }
        }
      }
      return true
    }

    private static func seconds(_ duration: Duration) -> TimeInterval {
      Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }

    private func endTint(ifStill tint: Int) {
      guard tint == tints else { return }
      endTint()
    }

    /// The tint goes at once, and its wait with it.
    private func endTint() {
      tintWait?.cancel()
      tintWait = nil
      tintView?.removeFromSuperview()
      tintView = nil
      tinted = nil
    }

    /// The tint over its row where the layout has the row now; gone with its row when the row leaves the list. Only
    /// while a tint is shown, so a redraw with none pays nothing.
    fileprivate func placeTint() {
      guard let tintView, let tinted else { return }
      guard let indexPath = dataSource.indexPath(for: tinted) else { return endTint() }
      let list = collectionView
      list.layoutIfNeeded()
      if let row = list.layoutAttributesForItem(at: indexPath)?.frame { tintView.frame = row }
    }

    fileprivate func endJumpKeep() {
      jumpKept = nil
      jumpAnimating = false
    }

    /// After a snapshot applied: the tint over its row or gone with it, and the jump no longer kept when its row is not
    /// listed (nor kept again should it come back).
    fileprivate func snapshotApplied() {
      placeTint()
      if let kept = jumpKept, dataSource.indexPath(for: kept.item) == nil { endJumpKeep() }
      // Only while a line is held, so a redraw with none pays nothing.
      if !heldIDs.isEmpty { heldListRedrawn() }
    }

    /// A scroll animation ended (`scrollViewDidEndScrollingAnimation`): the jump's own leaves its keep; any other (the
    /// host's, the Today tab tapped again; VoiceOver's or the keyboard's scroll) ends it.
    fileprivate func scrollAnimationEnded() {
      if jumpAnimating {
        jumpAnimating = false
      } else {
        jumpKept = nil
      }
    }

    /// Another page: nothing of the jump on the one before is kept.
    fileprivate func endJump() {
      endJumpKeep()
      endTint()
    }
  }

  // MARK: - Moving lines

  extension DocumentViewController {
    /// The listed line rows (guests skipped; separators and placeholders included) with their frames from the list's
    /// layout, `held` marked; counts `landingRowsRead`. A row whose id the page holds more than once is left out.
    ///
    /// Read as the layout has them now, without laying the list out (a read must stay cheap while a line is held); a
    /// row far off reads where its estimate puts it until the list measures it.
    func landingRows(holding held: [String]) -> LandingRows {
      readLandingRows(holding: held).rows
    }

    /// `landingRows(holding:)`, and whether the page holds every held id exactly once (so `move` can move them).
    private func readLandingRows(holding held: [String]) -> (rows: LandingRows, holdsWhatIsHeld: Bool) {
      landingRowsRead += 1
      let list = collectionView
      // Ids are compared by code units, as the page compares them.
      let heldIDs = Set(held.map { Array($0.utf8) })
      // A row is a landing only when the page holds its id once: `move` refuses an id the page repeats, and the
      // editor's own name for a repeat (`x#2`) is no id of the page's. A page only shown holds none.
      var idCounts: [[UInt8]: Int] = [:]
      var blocks = editedPage?.blocks ?? []
      while let block = blocks.popLast() {
        idCounts[Array(block.id.utf8), default: 0] += 1
        blocks.append(contentsOf: block.children)
      }
      var rows: [LandingRow] = []
      rows.reserveCapacity(orderedItems.count)
      for (index, item) in orderedItems.enumerated() {
        guard case .line(let id) = item, let row = rowsByID[id], idCounts[Array(id.utf8)] == 1,
          let frame = list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
        else { continue }
        rows.append(
          LandingRow(
            id: id, depth: row.depth, minY: Double(frame.minY), maxY: Double(frame.maxY),
            isHeld: heldIDs.contains(Array(id.utf8))))
      }
      let holdsWhatIsHeld = !held.isEmpty && heldIDs.allSatisfy { idCounts[$0] == 1 }
      return (LandingRows(rows), holdsWhatIsHeld)
    }

    /// The landing at a finger's height `y` (the list's coordinates) while held, from the rows as laid out now; nil
    /// when nothing is held, or the page no longer holds what is (D93: the drop would be refused).
    ///
    /// Read live on every call: a cache saved about 0.5 ms per update on 300 rows only while the list stood still, and
    /// nothing during the autoscroll (the controller's ruling). The list self-sizes, and a scroll measures the rows it
    /// brings on screen with no snapshot (the autoscroll's), so it is laid out first: the work its next pass would do
    /// anyway, and the rows under a finger at the edge are measured, not estimated.
    func landing(atY y: CGFloat) -> Landing? {
      guard !heldIDs.isEmpty else { return nil }
      collectionView.layoutIfNeeded()
      let read = readLandingRows(holding: heldIDs)
      guard read.holdsWhatIsHeld else { return nil }
      return read.rows.landing(atY: Double(y))
    }

    /// A drop session's update at the finger's height `y` (the list's coordinates): the landing there, and the drop
    /// line put at it (hidden for none). The finger's place on the list's frame is kept, so a redraw while it is still
    /// places the line again (`heldListRedrawn`).
    func holdMoved(toY y: CGFloat) -> Landing? {
      guard !heldIDs.isEmpty else {
        holdLeft()
        return nil
      }
      fingerOnList = y - collectionView.contentOffset.y
      let landed = landing(atY: y)
      showDropLine(landed)
      return landed
    }

    /// The finger's height is no longer the drag's (it left the list, the session ended, the drop was taken): it is
    /// forgotten and the line hidden, so no redraw brings the line back before the next update.
    func holdLeft() {
      fingerOnList = nil
      showDropLine(nil)
    }

    /// A snapshot was applied while a line is held: the rows that move with it dimmed again from the new rows (the
    /// list's layout sets each cell's alpha as it applies its attributes), and the drop line placed again where the
    /// finger is, or hidden when there is no landing there now.
    fileprivate func heldListRedrawn() {
      let list = collectionView
      list.layoutIfNeeded()
      var moving = rowsMoving(with: heldIDs)
      if case .line(let id)? = liftedItem { moving.remove(Array(id.utf8)) }
      dimmedIDs = moving
      for shown in list.indexPathsForVisibleItems {
        if let cell = shownCell(at: shown) { dimIfHeld(cell, at: shown) }
      }
      if let fingerOnList { showDropLine(landing(atY: fingerOnList + list.contentOffset.y)) }
    }

    /// The drop: the page moved, drawn, reported; no caret, the keyboard as it is. Answers the moved first row's index
    /// path for `coordinator.drop(_:toItemAt:)`, or nil when the drop is refused (D93: nothing saved, nothing said).
    ///
    /// Not `restructure`: that ends in `place(caretIn:)`, whose first responder call would bring the keyboard back
    /// (D73). Drawn as a change from outside is (`replace`), reported as a key the page takes is (`pageTakes`).
    func moveHeld(_ held: [String], to target: MoveTarget) -> IndexPath? {
      // A resign's pending draw would draw its older workspace over the move (Question 14). While he composes, a change
      // held meanwhile is merged from the page before the move when the composition ends, which would undo it on screen.
      // A move is refused while an action is out, at the drop as at the lift: one may have gone out while it was held.
      guard !actionsHeld, let page = editedPage, page.isReadable, redrawAfterResign == nil, !isComposing, let workspace,
        let pageID = shownPageID,
        let moved = page.move(held, to: target)
      else { return nil }
      // Dropped where it was: the stored string is kept, so nothing is saved or said (Question 3).
      let before = page.document
      let after = moved.document
      guard !after.hasSameCodeUnits(as: before) else { return rowIndexPath(ofFirst: held) }
      let label = page.movedNotice(held)
      editedPage = moved
      redraw(pageID: pageID, pageDate: pageDate, in: workspace)
      forgetLinesUndo()
      report()
      onMoved?(label, before, after)
      return rowIndexPath(ofFirst: held)
    }

    /// The notice's Undo: when the page is, byte for byte, `after`, it becomes `before` again (with the rows removed one
    /// at a time kept), is drawn and reported; no caret. False, and nothing changes, otherwise.
    ///
    /// Also false while he composes: his marked words are not in the page yet, and a page put back under them would
    /// be read over by their commit.
    public func restoreMove(to before: String, ifStill after: String) -> Bool {
      guard let page = editedPage, !isComposing, let workspace, let pageID = shownPageID,
        page.document.hasSameCodeUnits(as: after)
      else { return false }
      editedPage = replacing(page, with: before)
      // A resign's pending draw draws the page as it is then, as for `replace`.
      if redrawAfterResign == nil { redraw(pageID: pageID, pageDate: pageDate, in: workspace) }
      forgetLinesUndo()
      report()
      return true
    }

    /// Where the first held line's row is listed now; when a guest is in its place, the guest's; else the first row.
    private func rowIndexPath(ofFirst held: [String]) -> IndexPath {
      guard let first = held.first else { return IndexPath(item: 0, section: 0) }
      if let row = indexPath(ofLine: first) { return row }
      let inItsPlace = guests.first { $0.place == .replacing(lineID: first) }
      return inItsPlace.flatMap { dataSource.indexPath(for: .guest($0.id)) } ?? IndexPath(item: 0, section: 0)
    }

    /// The text views' own undo no longer matches the rows after a move, so a shake or Command-Z cannot put a line's
    /// old words back over the moved page (as `restructure` empties it).
    private func forgetLinesUndo() {
      for line in lines { line.undoManager?.removeAllActions() }
      refreshBar()
    }

    // MARK: the lift

    /// The alpha of a held row other than the lifted one (Question 13); the lifted row is the system's to dim.
    static let heldRowAlpha: CGFloat = 0.35

    /// What a press at `point` (the list's coordinates) on the row at `indexPath` holds, or nil (no drag starts): none
    /// on the Mac (D76), on a page only shown, while an action is out, on a guest (D92), on a control of the row (the
    /// circle, a mark: their own press wins first anyway, this is the safeguard), in the caret's line (Correction 3),
    /// on the shown list at the caret (`caretListHolds`),
    /// or on a row whose id the page does not hold exactly once (`x#2`, a repeated id). Separators and placeholders
    /// lift (Correction 1). The grip is the one control that lifts, and the one way the caret's line does (Task 9).
    func heldForLift(at indexPath: IndexPath, point: CGPoint) -> [String]? {
      guard dragsLines, let page = editedPage, page.isReadable, !actionsHeld, !caretListHolds(point),
        case .line(let id)? = dataSource.itemIdentifier(for: indexPath), let cell = shownCell(at: indexPath)
      else { return nil }
      if let control = Self.control(at: cell.convert(point, from: collectionView), in: cell) {
        return control is LineGrip ? page.held(by: id) : nil
      }
      if (cell as? LineBlockCell)?.line.isFirstResponder == true { return nil }
      return page.held(by: id)
    }

    /// The control a touch at `point` (the cell's coordinates) goes to in `cell`, as the cell hit-tests it; nil when
    /// none.
    private static func control(at point: CGPoint, in cell: UICollectionViewCell) -> UIControl? {
      var view = cell.hitTest(point, with: nil)
      while let at = view, at !== cell {
        if let control = at as? UIControl { return control }
        view = at.superview
      }
      return nil
    }

    /// The press that may lift the row at `indexPath` (the list asked for its drag items, `heldForLift` having said
    /// yes): the row's item, read first, then what he composes committed into the page and reported, and editing ended
    /// (the keyboard goes). Answers the row's item and what it holds, read again from the page as the commit left it;
    /// nil when the commit's redraw listed another row at `indexPath` (the system would lift that row's cell) or the
    /// page no longer holds the row's line once. Nothing is held yet: a press let go without moving begins no drag
    /// (`beginHold` waits for the drag to begin).
    func prepareLift(at indexPath: IndexPath) -> (lifted: ListItem, held: [String])? {
      // Read before the commit: a change held while he composed is merged and drawn by it, which can move the rows
      // and add lines to a heading's section.
      guard case .line(let id)? = dataSource.itemIdentifier(for: indexPath) else { return nil }
      endEditingForLift()
      guard case .line(let listed)? = dataSource.itemIdentifier(for: indexPath), listed.utf16.elementsEqual(id.utf16),
        let held = editedPage?.held(by: id)
      else { return nil }
      return (.line(id), held)
    }

    /// The drag began: `held` is what is held, the rows that move with it but `lifted` (the system dims that one) are
    /// dimmed, and the held words are spoken. What he composes is committed and editing ended first, should the press
    /// not have done it.
    func beginHold(_ held: [String], lifting lifted: ListItem?) {
      endEditingForLift()
      // No height is known until the session's first update.
      fingerOnList = nil
      heldIDs = held
      liftedItem = lifted
      var moving = rowsMoving(with: held)
      if case .line(let id)? = liftedItem { moving.remove(Array(id.utf8)) }
      dimmedIDs = moving
      for shown in collectionView.indexPathsForVisibleItems {
        if let cell = shownCell(at: shown) { dimIfHeld(cell, at: shown) }
      }
      if let label = editedPage?.heldLabel(held), !label.isEmpty { announce(label) }
    }

    /// Before editing ends, so the drop is made over a page that holds his words: `moveHeld` refuses while he composes.
    private func endEditingForLift() {
      commitComposition()
      collectionView.endEditing(true)
    }

    /// The drag ended, dropped or not: nothing held, nothing dimmed.
    func endHold() {
      holdLeft()
      heldIDs = []
      liftedItem = nil
      dimmedIDs = []
      for cell in dimmedCells { cell.heldAlpha = nil }
      dimmedCells = []
    }

    /// The drop at a finger's height `y` (the list's coordinates): the landing among the rows as laid out now
    /// (`landing(atY:)`), then `moveHeld`. Nil when nothing is held, the page no longer holds it, there is no landing,
    /// or the move is refused.
    func dropHeld(atY y: CGFloat) -> IndexPath? {
      // Gone before the page is drawn again, accepted or refused, and not brought back by the move's redraw: once the
      // drop is taken the finger's height is no longer the drag's.
      holdLeft()
      guard let landing = landing(atY: y) else { return nil }
      return moveHeld(heldIDs, to: landing.target)
    }

    /// Puts the drop line at `landing`, hidden for nil. It lies `lineY` (the list's content coordinates) across 2
    /// points, from where a row at the landing's depth starts to the list's trailing layout margin. The start is read
    /// from a shown row, so it follows the text size and the safe area.
    ///
    /// A right-to-left list draws what is put in it mirrored (measured on the simulator: a frame worked out in
    /// physical points came out flipped, and `convert` between a row and the list answers in the same flipped space),
    /// so the line is worked out in that space, where its start is on the left whatever the direction; the leading and
    /// trailing margins are the ones of the side they are on.
    func showDropLine(_ landing: Landing?) {
      guard let landing else {
        dropLine.isHidden = true
        return
      }
      let list = collectionView
      let rightToLeft = list.effectiveUserInterfaceLayoutDirection == .rightToLeft
      let leading = rowContentLeadingEdge(atDepth: landing.depth, rightToLeft: rightToLeft)
      let trailing = list.bounds.width - (rightToLeft ? list.layoutMargins.left : list.layoutMargins.right)
      let thickness: CGFloat = 2
      // On the screen's pixel grid: a row at a large text size has a fractional edge, and a 2-point line on half a pixel
      // is drawn blurred.
      let scale = max(list.traitCollection.displayScale, 1)
      func onThePixel(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
      let left = onThePixel(leading)
      dropLine.frame = CGRect(
        x: left, y: onThePixel(CGFloat(landing.lineY) - thickness / 2),
        width: max(onThePixel(trailing) - left, 0), height: thickness)
      dropLine.backgroundColor = list.tintColor
      dropLine.isHidden = false
    }

    /// Where a row at `depth` starts its content, in the list's coordinates (Question 12): the content's leading
    /// layout margin of a cell the list shows, less that cell's own indentation, plus `depth` indentations.
    private func rowContentLeadingEdge(atDepth depth: Int, rightToLeft: Bool) -> CGFloat {
      let list = collectionView
      let shown = list.indexPathsForVisibleItems.lazy.compactMap { self.shownCell(at: $0) as? BlockCell }.first
      let moved = CGFloat(depth) * Self.indentationWidth
      guard let shown else {
        // No row on screen to read: the list's own margin.
        return (rightToLeft ? list.layoutMargins.right : list.layoutMargins.left) + moved
      }
      let content = shown.contentView
      let edge =
        rightToLeft
        ? CGPoint(x: content.bounds.maxX - content.layoutMargins.right, y: 0)
        : CGPoint(x: content.layoutMargins.left, y: 0)
      return content.convert(edge, to: list).x + moved - shown.indentation
    }

    /// The rows of the held blocks and of every row nested under them, by code units.
    private func rowsMoving(with held: [String]) -> Set<[UInt8]> {
      let heldKeys = Set(held.map { Array($0.utf8) })
      var moving: Set<[UInt8]> = []
      var heldDepth: Int?
      for id in orderedIDs {
        let depth = rowsByID[id]?.depth ?? 0
        if let at = heldDepth, depth > at {
          moving.insert(Array(id.utf8))
          continue
        }
        heldDepth = nil
        if heldKeys.contains(Array(id.utf8)) {
          moving.insert(Array(id.utf8))
          heldDepth = depth
        }
      }
      return moving
    }

    /// While a drag is out, the cell of the row at `indexPath` dimmed when it moves with what is held, and a cell this
    /// list dimmed undimmed when it shows another row (a cell reused, for the lifted row too); the lifted row's look is
    /// otherwise the system's. Nothing while none is out.
    fileprivate func dimIfHeld(_ cell: UICollectionViewCell, at indexPath: IndexPath) {
      guard !heldIDs.isEmpty, let cell = cell as? BlockCell, let item = dataSource.itemIdentifier(for: indexPath)
      else { return }
      let dimmed =
        if item != liftedItem, case .line(let id) = item { dimmedIDs.contains(Array(id.utf8)) } else { false }
      if dimmed {
        cell.heldAlpha = Self.heldRowAlpha
        if !dimmedCells.contains(where: { $0 === cell }) { dimmedCells.append(cell) }
      } else if let index = dimmedCells.firstIndex(where: { $0 === cell }) {
        cell.heldAlpha = nil
        dimmedCells.remove(at: index)
      }
    }
  }

  extension DocumentViewController {
    /// A newline never enters a line: Return is a key of the page's (`line(_:didPress:)`), and the line breaks of
    /// words that come in otherwise (pasted, dropped) become spaces.
    fileprivate func line(_ line: LineTextView, shouldReplace range: NSRange, with text: String) -> Bool {
      let key: EditablePage.Key? = LineTextView.isReturn(text) ? .returnKey : (text == "\t" ? .tab : nil)
      if let key {
        if line.markedTextRange == nil { _ = self.line(line, didPress: key) }
        return false
      }
      guard LineTextView.needsCleaning(text) else { return true }
      let words = LineTextView.cleaned(text)
      if !(words.isEmpty && range.length == 0) { line.replaceSoon(range, with: words) }
      return false
    }

    /// The text view's text changed, typed, composed or committed: the words are read when they are his, and then
    /// the row's height follows the text.
    fileprivate func lineTextDidChange(_ line: LineTextView) {
      read(line)
      (line.superview as? LineBlockCell)?.lineTextDidChange()
      if slash == nil {
        openSlashIfTyped(in: line)
      } else {
        readSlash(in: line)
      }
      if dateList != nil { readDateList(in: line) }
      openDateListIfTyped(in: line)
      // A read no list took is consumed here, unless the composition is still being committed: the second report of
      // the commit takes it.
      if !line.isMarkingText { lastRead = nil }
      // Marked text set or committed can come here twice, as a change of the text and then as marked text: told once.
      // A commit made by the line's resign, by leaving the page or by the list itself is not his typing.
      if !line.isMarkingText, !line.isGivingUpKeyboard, !leavingPage, !committingFromOutside { onTyped?() }
      refreshBar(for: line)
    }

    fileprivate func lineSelectionDidChange(_ line: LineTextView) {
      setTypingAttributes(of: line)
      revealCaret(of: line)
      // A typed change reports its selection before the page has read its words (whose report then reads the list):
      // read now, the rows would be refused against the page's line without them.
      if slash != nil, line.text == line.syncedText { readSlash(in: line) }
      if dateList != nil, line.text == line.syncedText { readDateList(in: line) }
      // A typed change reports its selection before its words are read: its own report refreshes the bar, once. While
      // text is marked the words are not read and no report follows a selection: one that turns `+` on or off
      // refreshes it now.
      if line.text == line.syncedText {
        refreshBar(for: line)
      } else if line.markedTextRange != nil, let shown = barState, line === barLine,
        Self.canInsert(style: shown.style, selection: line.selectedRange) != shown.canInsert
      {
        refreshBar(for: line)
      }
    }

    // MARK: the list open at a line

    /// The list at the caret whose keys and actions are a line's: one at most, since opening one closes the other
    /// (Ruling 10).
    enum OpenList {
      case slash, date
    }

    /// Which list is open at `line` with rows shown, if any: the `/` list while it lists something, the `@` list while
    /// it is open.
    func openList(at line: LineTextView) -> OpenList? {
      if slashListIsShown(at: line) { return .slash }
      if dateListIsShown(at: line) { return .date }
      return nil
    }

    // MARK: the `/` list

    /// After `read`, when no list is open: the change just read opens it when it was his typed `/`. Marked text
    /// committed is reported twice, inside the commit (still marking) and after it: the read waits for the second.
    private func openSlashIfTyped(in line: LineTextView) {
      // A `/` typed in the `@` list's query is the date's (`@11/20`): never both lists (Ruling 10).
      guard dateList == nil, let typed = lastRead, let trigger = slashOpening(in: line, after: typed) else { return }
      lastRead = nil
      let opened = SlashState(
        row: typed.row, trigger: trigger, query: "", usefulLength: 0, items: SlashList.all, opener: .typed)
      slash = opened
      showSlashRows(opened, in: line, opening: true)
      // VoiceOver hears the count once, at open (Ruling 15); its focus stays on the line.
      announce(Self.choices(opened.items.count))
    }

    /// The bar's `+` (§19.7, Rulings 1 to 3): his composition committed and the words waiting read first
    /// (`readyForChange`), any list open at the caret closed, then the `/` list opened at the caret with nothing typed
    /// and nothing inserted, its query starting there. Refused (false, nothing opened, what was read reported) in a
    /// to-do (D98) and over a selection (Ruling 2), read off the line after the commit, whatever the item showed.
    @discardableResult
    func openSlashFromButton(in line: LineTextView) -> Bool {
      guard let ready = readyForChange(line) else { return false }
      let caret = line.selectedRange
      guard caret.length == 0, let style = editedPage?.lineStyle(of: ready.id), Self.takesInsert(style) else {
        if ready.read { report() }
        return false
      }
      if dateList != nil { closeDateList() }
      if slash != nil { closeSlash() }
      let opened = SlashState(
        row: ready.id, trigger: caret.location, query: "", usefulLength: 0, items: SlashList.all, opener: .button,
        prefix: (line.text as NSString).substring(to: caret.location))
      slash = opened
      showSlashRows(opened, in: line, opening: true)
      announce(Self.choices(opened.items.count))
      if ready.read { report() }
      return true
    }

    /// Whether `+` may open the list in a line of `style`: not in a to-do (D98), whose line takes no other kind.
    static func takesInsert(_ style: LineStyle) -> Bool { style != .todo }

    /// The words VoiceOver hears when the list opens: the count of rows listed, refused ones included.
    static func choices(_ count: Int) -> String {
      count == 1 ? "1 choice" : "\(count) choices"
    }

    /// Where `read` opens the list in `line` (the `/`'s offset), or nil; no side effect, and no read of the page: the
    /// gates of Global Constraints' "keystroke path", in that order, the cheapest first, since nearly every keystroke
    /// is turned away by the first.
    func slashOpening(in line: LineTextView, after read: TypedRead) -> Int? {
      guard read.endsComposition ? read.inserted.last == "/" : read.inserted == "/" else { return nil }
      guard !line.isMarkingText, !line.isGivingUpKeyboard, !leavingPage, !committingFromOutside, !line.changeIsPasted,
        line.isFirstResponder, line.rowID == read.row, line.markedTextRange == nil,
        // A redo puts a typed `/` back with the caret after it; only his typing opens the list (Correction 4).
        line.undoManager.map({ !$0.isUndoing && !$0.isRedoing }) ?? true,
        editableIDs.contains(read.row)
      else { return nil }
      // A to-do's line takes no other kind (`canPick`): nothing to list.
      guard let row = rowsByID[read.row] else { return nil }
      if case .todo = row.kind { return nil }
      return SlashTrigger.trigger(
        inserted: read.inserted, at: read.start, endsComposition: read.endsComposition, words: line.text,
        caret: line.selectedRange)
    }

    /// Whether the `/` list is open at `line` with rows shown: its keys are the list's then (with nothing marked).
    /// Hidden (nothing listed, Ruling 3), its keys are the line's.
    func slashListIsShown(at line: LineTextView) -> Bool {
      guard let slash else { return false }
      return slash.row == line.rowID && !slash.items.isEmpty
    }

    /// The highlight moved (`CaretList.move`): to the next row that can be picked that way, wrapping (Rulings 5 and 6).
    func moveSlash(_ direction: LineTextView.Direction) {
      guard slash?.items.isEmpty == false else { return }
      caretList?.move(direction)
    }

    /// The order VoiceOver reads the panel in is the system's, by frame (above the line it comes before the rows it
    /// covers), so the line offers each row of the open list that can be picked as a custom action while the list
    /// shows rows there, named by its title (R18). VoiceOver asks for them at every read of the line: they are made
    /// once per rows shown (Ruling 15), so the same rows answer the same objects.
    func listActions(at line: LineTextView) -> [UIAccessibilityCustomAction] {
      guard let list = openList(at: line), let caretList, let row = line.rowID else { return [] }
      let key = ListActionsKey(row: row, list: list, rows: caretList.rows)
      if let made = listActionsMade, made.key == key { return made.actions }
      let actions =
        switch list {
        case .slash: slashListActions(at: line)
        case .date: dateListActions(at: line)
        }
      listActionsMade = (key, actions)
      return actions
    }

    /// The `/` list's actions: performed, one picks its item if it is still listed and can be picked.
    private func slashListActions(at line: LineTextView) -> [UIAccessibilityCustomAction] {
      guard slashListIsShown(at: line), let opened = slash, let caretList, caretList.rows.count == opened.items.count
      else { return [] }
      return zip(opened.items, caretList.rows).filter { $0.1.pickable }.map { item, _ in
        UIAccessibilityCustomAction(name: item.title) { [weak self] _ in
          self?.pickSlash(item, in: opened.row) ?? false
        }
      }
    }

    /// `item` picked as a tap on its row would, if the list still shows it in `row` and it can be picked; true when the
    /// pick happened.
    private func pickSlash(_ item: SlashList.Item, in row: String) -> Bool {
      guard let opened = slash, opened.row == row, let caretList, caretList.rows.count == opened.items.count,
        let index = opened.items.firstIndex(of: item), caretList.rows[index].pickable
      else { return false }
      return pickSlash(index)
    }

    /// Closes the list and hides the host (Ruling 9's rules call it).
    func closeSlash() {
      slash = nil
      hideCaretList()
    }

    /// The listed items at the `/`, each refused when the page would refuse its pick there (`canPick`).
    /// `highlight`: `.kept` when the query is the one shown, drawn again over a page that changed.
    private func showSlashRows(
      _ state: SlashState, in line: LineTextView, highlight: CaretList.Highlight = .first, opening: Bool = false
    ) {
      let caret = line.selectedRange.location
      let removing = state.trigger..<caret
      let rows = state.items.map { item in
        CaretList.Row(
          title: item.title, secondary: nil,
          pickable: editedPage?.canPick(item.kind, in: state.row, removing: removing, opener: state.opener) == true)
      }
      showCaretList(
        rows, anchor: NSRange(location: state.trigger, length: caret - state.trigger), in: line,
        highlight: highlight, opening: opening, onPick: { [weak self] index in self?.pickSlash(index) })
    }

    /// The row at `index` of the open list picked: his composition committed first (Ruling 10), the words waiting and on
    /// screen read into the page (as `pageTakes` does), then `pick(item.kind, in: row, removing: trigger..<caret)`; the
    /// list closed, the page drawn again with the caret where the pick put it (`restructure`, which clears the line's
    /// undo, D97), reported once, `onTyped`. Nothing when the page refuses it, the list stays.
    @discardableResult
    func pickSlash(_ index: Int) -> Bool {
      guard let opened = slash, opened.items.indices.contains(index) else { return false }
      // The row as he saw it: the commit below reads the query again and may list other rows.
      let kind = opened.items[index].kind
      // Unconditionally: it returns at once when nothing composes, and ends a composition whose marked text went
      // without the line being told (`composingRow` set, nothing marked). After it the `/` is picked from where it
      // was opened; a commit that moved or removed it leaves nothing there for the page to pick (`canPick`).
      commitComposition()
      guard let line = lineView(for: opened.row), line.isFirstResponder, line.markedTextRange == nil, line.isEditable,
        editableIDs.contains(opened.row)
      else { return false }
      let pasted = holdingReports { line.applyPendingReplacement() }
      guard line.rowID == opened.row, line.isFirstResponder else {
        if pasted { report() }
        return false
      }
      let read = absorb(line) != nil || pasted
      lastRead = nil
      guard var page = editedPage, let workspace, let pageID = shownPageID else { return false }
      let caret = line.selectedRange
      guard caret.length == 0, caret.location >= opened.queryStart, opened.isAnchored(in: line.text as NSString),
        let placed = page.pick(kind, in: opened.row, removing: opened.trigger..<caret.location, opener: opened.opener)
      else {
        if read { report() }
        return false
      }
      editedPage = page
      closeSlash()
      restructure(from: line, caret: placed, selectionLength: 0, pageID: pageID, workspace: workspace)
      report()
      onTyped?()
      return true
    }

    /// Ruling 9's rules, read off `line` as it is now: closed when the line is not the list's or has given the
    /// keyboard up, its selection is not empty, the caret is not after the `/` (or, opened by `+`, is before where it
    /// opened, Ruling 3), or the list lost its anchor (`isAnchored`: a typed `/` gone from its offset, or the words
    /// before where `+` opened it changed); else the query (the words from after the `/`, or from
    /// where `+` opened it, to the caret) is filtered, the rows shown, hidden while nothing is listed and closed once
    /// the query is more than 3 longer than the last that listed something (Ruling 3). While text is marked the rows
    /// stay as they are (Ruling 10). `afresh`: the rows are drawn again though the query is the same (the page under
    /// them changed).
    private func readSlash(in line: LineTextView, afresh: Bool = false) {
      guard var state = slash else { return }
      guard line.rowID == state.row, line.isFirstResponder else { return closeSlash() }
      guard line.markedTextRange == nil else { return }
      let words = line.text as NSString
      let caret = line.selectedRange
      guard caret.length == 0, caret.location >= state.queryStart, caret.location <= words.length,
        state.isAnchored(in: words)
      else { return closeSlash() }
      let query = words.substring(
        with: NSRange(location: state.queryStart, length: caret.location - state.queryStart))
      let queryChanged = query != state.query
      if queryChanged {
        state.query = query
        slashFilterRuns += 1
        let listed = SlashList.items(query: query)
        let length = (query as NSString).length
        if !listed.isEmpty {
          state.usefulLength = length
        } else if length > state.usefulLength + 3 {
          return closeSlash()
        }
        state.items = listed
        slash = state
      } else if !afresh {
        return
      }
      if state.items.isEmpty {
        hideCaretList()
      } else {
        // Ruling 6: the highlight goes back to the first row at a change of the query only.
        showSlashRows(state, in: line, highlight: queryChanged ? .first : .kept)
      }
    }

    /// The page was drawn again: the list's line is read again, and the list closed when that line is gone.
    private func readSlashAfterRedraw() {
      guard let state = slash else { return }
      guard let line = lineView(for: state.row) else { return closeSlash() }
      readSlash(in: line, afresh: true)
    }

    // MARK: the `@` list

    /// After `read`: the change just read opens the `@` list when it was his typed `@` (or a composition that ended in
    /// one, or in the web's `@word`, Ruling 11), the page has a day to read against, and the query lists something.
    /// Opening it closes the `/` list (Ruling 10).
    private func openDateListIfTyped(in line: LineTextView) {
      guard let typed = lastRead, let trigger = dateListOpening(in: line, after: typed) else { return }
      // `today` nil on a day page: the page's day is today too.
      guard let today = today ?? pageDate else { return }
      let words = line.text as NSString
      let caret = line.selectedRange.location
      let query = words.substring(with: NSRange(location: trigger + 1, length: caret - trigger - 1))
      dateReadRuns += 1
      guard let items = DateList.items(query: query, today: today, pageDate: pageDate, composing: false) else {
        return
      }
      lastRead = nil
      if slash != nil { closeSlash() }
      let opened = DateListState(row: typed.row, trigger: trigger, query: query, items: items)
      dateList = opened
      showDateRows(opened, in: line, opening: true)
      // VoiceOver hears the count of dates once, at open, or the hint's words when it opens on the hint alone (Ruling
      // 9); its focus stays on the line.
      let dates = items.count(where: { $0 != .hint })
      announce(dates == 0 ? DateList.hintTitle : Self.choices(dates))
    }

    /// Where `read` opens the `@` list in `line` (the `@`'s offset), or nil; no side effect, no read of the page: the
    /// gates of Global Constraints' "keystroke path", the cheapest first. No row kind is read: the list opens in a
    /// to-do too (Ruling 1).
    func dateListOpening(in line: LineTextView, after read: TypedRead) -> Int? {
      guard dateList == nil,
        read.endsComposition || read.inserted == "@" || read.inserted == "＠",
        !line.isMarkingText, !line.isGivingUpKeyboard, !leavingPage, !committingFromOutside, !line.changeIsPasted,
        line.isFirstResponder, line.rowID == read.row, line.markedTextRange == nil,
        // A redo puts a typed `@` back with the caret after it; only his typing opens the list.
        line.undoManager.map({ !$0.isUndoing && !$0.isRedoing }) ?? true,
        editableIDs.contains(read.row)
      else { return nil }
      let words: String = line.text
      let caret = line.selectedRange
      if let trigger = AtTrigger.trigger(
        inserted: read.inserted, at: read.start, endsComposition: read.endsComposition, words: words, caret: caret)
      {
        return trigger
      }
      // Only after a composition, so a list he closed is never opened again by typing on, and only with no list open
      // (Ruling 11; the web's `menu.shown()`): a typed `@` closes the `/` list (Ruling 10), a reopening does not.
      guard read.endsComposition, caret.length == 0, slash == nil else { return nil }
      return AtTrigger.reopening(words: words, caret: caret.location)?.trigger
    }

    /// Whether the `@` list is open at `line`: its keys are the list's then (with nothing marked). It closes rather than
    /// hides, so open is shown.
    func dateListIsShown(at line: LineTextView) -> Bool {
      guard let dateList else { return false }
      return dateList.row == line.rowID
    }

    /// The highlight moved (`CaretList.move`) among the date rows, wrapping; the hint is never highlighted.
    func moveDateList(_ direction: LineTextView.Direction) {
      guard dateList != nil else { return }
      caretList?.move(direction)
    }

    /// The `@` list's actions, one per date row (the hint is none, R18): performed, one picks its row
    /// (`pickDate`) only while the list still shows the rows it was made for, since an index names a row of those
    /// alone.
    private func dateListActions(at line: LineTextView) -> [UIAccessibilityCustomAction] {
      guard dateListIsShown(at: line), let opened = dateList, let caretList else { return [] }
      let shownRows = caretList.rows
      return shownRows.indices.filter { shownRows[$0].pickable }.map { index in
        UIAccessibilityCustomAction(name: shownRows[index].title) { [weak self] _ in
          guard let self, dateList?.row == opened.row, self.caretList?.rows == shownRows else { return false }
          return pickDate(index)
        }
      }
    }

    /// The web's wide figures, from which a date row shows its badge (Correction 10).
    private var isWideForBadges: Bool { collectionView.bounds.width >= CaretListPlacement.wideFrom }

    /// Closes the `@` list and hides the host.
    func closeDateList() {
      dateList = nil
      hideCaretList()
    }

    /// The listed items at the `@`: a date row its title (and its badge at the web's wide figures, Correction 10),
    /// measured as itself (P18); the hint a subtitle row that cannot be picked (Ruling 4).
    private func showDateRows(
      _ state: DateListState, in line: LineTextView, highlight: CaretList.Highlight = .first, opening: Bool = false
    ) {
      let caret = line.selectedRange.location
      let wide = isWideForBadges
      dateRowsShownWide = wide
      let rows = state.items.map { item in
        switch item {
        case .date(let title, let badge, _):
          CaretList.Row(
            title: title, secondary: wide ? badge : nil, pickable: true)
        case .hint:
          CaretList.Row(
            title: DateList.hintTitle, secondary: nil, pickable: false, subtitle: DateList.hintSubtext)
        }
      }
      showCaretList(
        rows, anchor: NSRange(location: state.trigger, length: caret - state.trigger), in: line,
        highlight: highlight, opening: opening, onPick: { [weak self] index in self?.pickDate(index) })
    }

    /// The row at `index` of the open `@` list picked (Ruling 6): his composition committed, the words read into the
    /// page, the list read again from the line, then `makeDateChip(in: row, replacing: trigger..<caret, reading:,
    /// eventId: makeEventID())`; the list closed, the line drawn again (Ruling 8), its undo emptied (D97), reported
    /// once, `onTyped`. False, no chip made, when the row is the hint, the words read list another row at `index`, or
    /// the page refuses; what was committed or read is reported, and the list stays on what the words list.
    @discardableResult
    func pickDate(_ index: Int) -> Bool {
      guard let opened = dateList, opened.items.indices.contains(index) else { return false }
      // The hint is no choice, and while he composes it is all the list shows: nothing can be picked then (Ruling 3).
      // A pick asked for while marked still commits, so the list shows what his words list.
      if case .hint = opened.items[index] {
        if opened.composing { commitComposition() }
        return false
      }
      // Unconditionally, as `pickSlash`: it returns at once when nothing composes. Its read may close the list.
      commitComposition()
      guard let line = lineView(for: opened.row), line.isFirstResponder, line.markedTextRange == nil, line.isEditable,
        editableIDs.contains(opened.row)
      else { return false }
      let pasted = holdingReports { line.applyPendingReplacement() }
      guard line.rowID == opened.row, line.isFirstResponder else {
        if pasted { report() }
        return false
      }
      let read = absorb(line) != nil || pasted
      lastRead = nil
      // The reading picked is the one the list shows for the words in the line now, never one kept from before.
      readDateList(in: line)
      // An index names a row of the rows he picked from: words that went in since (a paste waiting for the run loop)
      // may list others, and then nothing is picked; the list stays open on them.
      guard let shown = dateList, shown.row == opened.row, shown.items.indices.contains(index),
        shown.items[index] == opened.items[index],
        case .date(_, _, let reading) = shown.items[index], var page = editedPage
      else {
        if read { report() }
        return false
      }
      let caret = line.selectedRange
      let range = shown.trigger..<caret.location
      guard caret.length == 0, page.canMakeDateChip(in: shown.row, replacing: range),
        let placed = page.makeDateChip(in: shown.row, replacing: range, reading: reading, eventId: makeEventID())
      else {
        if read { report() }
        return false
      }
      editedPage = page
      closeDateList()
      drawMadeChip(in: line, caret: placed)
      report()
      onTyped?()
      return true
    }

    /// Ruling 8: a chip keeps its row and the row's kind, so only its line is drawn again from the page, the caret put
    /// after the chip and its words in the same turn (measured, Task 5 Step 1), and the text view's own undo emptied
    /// (D97): an undo would put `@query` back over a chip the page holds.
    private func drawMadeChip(in line: LineTextView, caret: EditablePage.Caret) {
      guard let page = editedPage, let workspace, let id = line.rowID, let words = page.content(of: id) else {
        // The page holds the chip but the line cannot be drawn from it alone: the page is drawn again, as a `/` pick
        // draws it, rather than left showing `@query` over a chip.
        assertionFailure("a chip made in a line the page cannot draw on its own")
        if let workspace, let pageID = shownPageID {
          restructure(from: line, caret: caret, selectionLength: 0, pageID: pageID, workspace: workspace)
        }
        return
      }
      drawWordsInPlace(of: line, id: id, words: words, page: page, workspace: workspace)
      line.selectedRange = NSRange(location: caret.offset, length: 0)
      setTypingAttributes(of: line)
      line.undoManager?.removeAllActions()
      refreshBar(for: line)
    }

    /// Only a line's words changed in the page, its row and kind kept: the row learns its words, as
    /// `typed(in:caret:)` does, and the line is drawn again from them, its height following (a pill, a style).
    private func drawWordsInPlace(
      of line: LineTextView, id: String, words: InlineContent, page: EditablePage, workspace: Workspace
    ) {
      if let before = rowsByID[id],
        let row = BlockRows.rows(for: page.blocks, in: workspace, index: heldIndex(of: workspace)).first(where: {
          $0.id == id
        })
      {
        rowsByID[id] = BlockRow(id: id, kind: before.kind, depth: row.depth, content: row.content)
      }
      redrawLine(line, from: words)
      (line.superview as? LineBlockCell)?.lineTextDidChange()
    }

    // MARK: styles

    /// The line he types in, ready for a style or kind change: his composition committed (it returns at once when
    /// nothing composes), then the words waiting and on screen read into the page, as `pageTakes` does. The row's id,
    /// and whether anything read must be reported with the change; nil when the line can take no change (it is not a
    /// line of the page he types in, or lost the keyboard), after reporting what was read.
    private func readyForChange(_ line: LineTextView) -> (id: String, read: Bool)? {
      commitComposition()
      guard line.isFirstResponder, line.markedTextRange == nil, line.isEditable, let id = line.rowID,
        editableIDs.contains(id)
      else { return nil }
      let pasted = holdingReports { line.applyPendingReplacement() }
      guard line.rowID == id, line.isFirstResponder else {
        if pasted { report() }
        return nil
      }
      let read = absorb(line) != nil || pasted
      lastRead = nil
      return (id, read)
    }

    /// `style` toggled over the line's selection, as the web's editor toggles it (`toggleStyle`, D89): the line drawn
    /// again from the page with the selection kept exactly and the typing attributes read again (Ruling 8), the line's
    /// undo emptied (D97), reported once (with what was read first), `onTyped`. False, nothing changed, at an empty
    /// caret or when the toggle changes no run (Ruling 5).
    @discardableResult
    func toggle(_ style: InlineStyle, in line: LineTextView) -> Bool {
      guard let ready = readyForChange(line) else { return false }
      let selection = line.selectedRange
      guard selection.length > 0, var page = editedPage, let workspace,
        page.toggleStyle(style, of: ready.id, in: selection.location..<NSMaxRange(selection)),
        let words = page.content(of: ready.id)
      else {
        if ready.read { report() }
        return false
      }
      editedPage = page
      drawWordsInPlace(of: line, id: ready.id, words: words, page: page, workspace: workspace)
      line.selectedRange = selection
      setTypingAttributes(of: line)
      line.undoManager?.removeAllActions()
      refreshBar(for: line)
      report()
      onTyped?()
      return true
    }

    /// Whether a line style's key or item is taken in the line: where the page would set the kind (`canSetKind`, D90,
    /// D94), and for the line's own style, which is taken and does nothing (Ruling 4).
    func canSetLineStyle(_ style: LineStyle, in line: LineTextView) -> Bool {
      guard let id = line.rowID, editableIDs.contains(id), let page = editedPage else { return false }
      return page.lineStyle(of: id) == style || page.canSetKind(style.kind, of: id)
    }

    /// The line's kind set to `style`'s by the page's rules (`setKind`): the page drawn again with the selection kept
    /// (`restructure`, which empties the line's undo, D97), reported once (with what was read first), `onTyped`. False,
    /// nothing changed, where the page refuses it or the line already has the style.
    @discardableResult
    func setLineStyle(_ style: LineStyle, in line: LineTextView) -> Bool {
      guard let ready = readyForChange(line) else { return false }
      // The line's own style as Aa reads it, clamped (a heading of level 5 reads as Heading 3): `setKind` compares the
      // exact level and would change it.
      guard var page = editedPage, let workspace, let pageID = shownPageID, page.lineStyle(of: ready.id) != style,
        page.setKind(style.kind, of: ready.id) != nil
      else {
        if ready.read { report() }
        return false
      }
      editedPage = page
      let selection = line.selectedRange
      restructure(
        from: line, caret: EditablePage.Caret(block: ready.id, offset: selection.location),
        selectionLength: selection.length, pageID: pageID, workspace: workspace)
      report()
      onTyped?()
      return true
    }

    /// The line's style, checked in a menu.
    func lineStyle(of line: LineTextView) -> LineStyle? {
      guard let id = line.rowID, editableIDs.contains(id) else { return nil }
      return editedPage?.lineStyle(of: id)
    }

    /// The edit menu over a selection with nothing marked (Ruling 14): the system's, with Strike and Code after its
    /// Underline in the group that holds its Bold (where Task 5's probe found it, in `Format`), or, when the system
    /// offers no Bold, all five text styles in one group at the end. Nil, the system's menu as it is, otherwise.
    func editMenu(for line: LineTextView, suggested: [UIMenuElement]) -> UIMenu? {
      guard line.isEditable, line.markedTextRange == nil, line.selectedRange.length > 0 else { return nil }
      // Actions on this line, through the line's own style actions (Ruling 15): the menu was made for its selection.
      func item(_ style: InlineStyle) -> UIAction {
        UIAction(title: style.title) { [weak line] _ in line?.perform(StyleKeys.action(style), with: nil) }
      }
      let added = [item(.strike), item(.code)]
      if let withStyles = Self.adding(added, besideBoldIn: suggested) { return UIMenu(children: withStyles) }
      return UIMenu(children: suggested + [UIMenu(options: .displayInline, children: InlineStyle.allCases.map(item))])
    }

    /// `elements` with `added` put after the system's Underline in the menu that holds its Bold (at that menu's end
    /// without an Underline); nil when no menu holds a Bold.
    private static func adding(_ added: [UIMenuElement], besideBoldIn elements: [UIMenuElement]) -> [UIMenuElement]? {
      let bold = StyleKeys.action(.bold)
      let underline = StyleKeys.action(.underline)
      if elements.contains(where: { ($0 as? UICommand)?.action == bold }) {
        var children = elements
        let after = children.lastIndex { ($0 as? UICommand)?.action == underline }.map { $0 + 1 } ?? children.endIndex
        children.insert(contentsOf: added, at: after)
        return children
      }
      for (index, element) in elements.enumerated() {
        guard let menu = element as? UIMenu, let inner = adding(added, besideBoldIn: menu.children) else { continue }
        var children = elements
        children[index] = menu.replacingChildren(inner)
        return children
      }
      return nil
    }

    /// 1f.2's close rules (Ruling 2), read off `line` as it is now: closed when the line is not the list's or has
    /// given the keyboard up, its selection is not empty, the caret is not after the `@`, or the `@` is gone from its
    /// offset; else the query (the words from after the `@` to the caret, marked words included) is read: while text
    /// is marked only the hint (Ruling 3), and closed once it can no longer become a date. `afresh`: the rows are
    /// read and drawn again though the query is the same (the page or today under them changed).
    private func readDateList(in line: LineTextView, afresh: Bool = false) {
      guard var state = dateList else { return }
      guard line.rowID == state.row, line.isFirstResponder else { return closeDateList() }
      let words = line.text as NSString
      let caret = line.selectedRange
      guard caret.length == 0, caret.location > state.trigger, state.trigger < words.length,
        AtTrigger.isAt(words.character(at: state.trigger))
      else { return closeDateList() }
      let query = words.substring(
        with: NSRange(location: state.trigger + 1, length: caret.location - state.trigger - 1))
      let composing = line.markedTextRange != nil
      let changed = query != state.query || composing != state.composing
      // After a redraw the same query is read again: a new today words the badges anew (1f.2's Ruling 8).
      if changed || afresh {
        guard let today = today ?? pageDate else { return closeDateList() }
        dateReadRuns += 1
        guard let items = DateList.items(query: query, today: today, pageDate: pageDate, composing: composing) else {
          return closeDateList()
        }
        state.query = query
        state.items = items
        state.composing = composing
        dateList = state
      } else {
        return
      }
      showDateRows(state, in: line, highlight: changed ? .first : .kept)
    }

    /// The page was drawn again: the list's line is read again, and the list closed when that line is gone.
    private func readDateListAfterRedraw() {
      guard let state = dateList else { return }
      guard let line = lineView(for: state.row) else { return closeDateList() }
      readDateList(in: line, afresh: true)
    }

    /// A key that changes the page's structure, at the caret in `line`: the page decides what it does (`press`), the
    /// rows that changed are drawn again, the caret goes where the page put it, and the change is reported once. While
    /// text is marked no key is the page's: Return only commits (`LineTextView.insertText`), Backspace edits the marked
    /// text, Tab does nothing. True when the key was taken; Return and Tab always are, so neither is typed. A key taken
    /// on a line he can type in is typing (`onTyped`); a Backspace not taken is told as the deletion it makes.
    fileprivate func line(_ line: LineTextView, didPress key: EditablePage.Key) -> Bool {
      // Return with the `/` list's rows shown and nothing marked picks the highlighted row, or nothing when every row
      // is refused (Ruling 5): the line takes no Return under a list he is looking at. `pickSlash` tells his typing.
      // At the `@` list, nothing marked (so `pickDate` commits nothing first): the highlighted date is picked and the
      // line takes no Return. The hint alone is never highlighted: the list closes and Return is the line's, splitting
      // the words as typed (Ruling 4, the web's `keepTyping`).
      if key == .returnKey, line.markedTextRange == nil {
        switch openList(at: line) {
        case .slash:
          if let highlighted = caretList?.highlighted { pickSlash(highlighted) }
          return true
        case .date:
          if let highlighted = caretList?.highlighted {
            pickDate(highlighted)
            return true
          }
          closeDateList()
        case nil:
          break
        }
      }
      let typedIn = line.isEditable
      let taken = pageTakes(key, in: line)
      if taken, typedIn { onTyped?() }
      return taken
    }

    private func pageTakes(_ key: EditablePage.Key, in line: LineTextView) -> Bool {
      let taken = key != .backspace
      guard line.markedTextRange == nil, line.isEditable, let id = line.rowID, editableIDs.contains(id) else {
        return taken
      }
      // Words pasted and waiting for the run loop's next turn, and words on screen the page has not read yet (an
      // autocorrection, say), are the page's before the key is; with it, they are one change.
      let hadKeyboard = line.isFirstResponder
      let pasted = holdingReports { line.applyPendingReplacement() }
      // The pasted words may have made a shortcut and drawn the rows again, the keyboard going to another line: the
      // key belonged to the line as it was, and does nothing more.
      guard line.rowID == id, editableIDs.contains(id), line.isFirstResponder || !hadKeyboard else {
        if pasted { report() }
        return true
      }
      let read = absorb(line) != nil || pasted
      // What the key took is no change typed: it opens no list.
      lastRead = nil
      guard var page = editedPage, let workspace, let pageID = shownPageID else { return taken }
      var selection = line.selectedRange
      if key == .returnKey, selection.length > 0 {
        // Return over a selection replaces it, as on the web: the selected words go, then the line splits.
        _ = page.replaceText(in: id, range: selection.location..<NSMaxRange(selection), with: "")
        selection.length = 0
      }
      guard let caret = page.press(key, at: EditablePage.Caret(block: id, offset: selection.location)) else {
        if read { report() }
        return taken
      }
      editedPage = page
      // Nesting keeps the selection in its words; the other keys leave a caret.
      let kept = key == .tab || key == .shiftTab ? selection.length : 0
      restructure(from: line, caret: caret, selectionLength: kept, pageID: pageID, workspace: workspace)
      report()
      return true
    }

    /// The page's rows changed under the line being typed in: the page is drawn again and the caret goes to `caret`.
    ///
    /// The keyboard stays up. The list resigns the first responder of a row it removes or reloads, and the keyboard
    /// goes down for want of another, so the line typed in never holds it when its row goes: the caret's row takes it
    /// first, before the list changes, when it has a cell already (a join); when the key made that row (a divider's
    /// new paragraph), the keyboard is held (`holdKeyboard`) until it is in the list. A row that stays (a split) keeps
    /// the keyboard until the new row takes it after the snapshot; one rebuilt as another kind is `draw`'s.
    ///
    /// The text views' own undo is emptied, so a shake or Command-Z cannot put a line's old words back over the new
    /// rows.
    private func restructure(
      from line: LineTextView, caret: EditablePage.Caret, selectionLength: Int, pageID: String, workspace: Workspace
    ) {
      let selection = NSRange(location: caret.offset, length: selectionLength)
      let held = heldIndex(of: workspace)
      barHeldForRestructure = true
      let leaving =
        line.rowID.map { id in
          editedPage.map { page in BlockRows.rows(for: page.blocks, in: workspace, index: held).contains { $0.id == id } }
            == false
        } ?? false
      if caret.block != line.rowID, let target = lineView(for: caret.block), target.isEditable {
        target.becomeFirstResponder()
      } else if leaving {
        holdKeyboard(from: line)
      }
      // The caret's line is listed in this draw, though a guest is in its place (no line holds the keyboard while it
      // is held): leaving it out would take a second draw to put it back.
      revealedLine = caret.block
      redraw(pageID: pageID, pageDate: pageDate, in: workspace)
      revealedLine = nil
      place(caretIn: caret.block, selection: selection)
      releaseKeyboardHold()
      line.undoManager?.removeAllActions()
      focusedLine?.undoManager?.removeAllActions()
      barHeldForRestructure = false
      refreshBar()
    }

    private func report() {
      guard let editedPage else { return }
      if reportsHeld {
        reportWasHeld = true
        return
      }
      onChange?(editedPage.document, editedPage.singleDeleteIds)
    }

    /// Runs `body` without reporting a change; true when it made one, for the caller to report with its own.
    private func holdingReports(_ body: () -> Void) -> Bool {
      reportsHeld = true
      reportWasHeld = false
      defer { reportsHeld = false }
      body()
      return reportWasHeld
    }

    /// A line that loses the keyboard is no longer composing. Its commit is read here when the text view did not
    /// report it otherwise.
    fileprivate func lineDidEndEditing(_ line: LineTextView) {
      if focusedLine == nil { barState = nil }
      if let id = line.rowID, id == composingRow, line.markedTextRange == nil { read(line) }
      lastRead = nil
      // Before the line's cell can be given to another row: the host holds the line it is placed at.
      if slash != nil { closeSlash() }
      if dateList != nil { closeDateList() }
      // A guest is in the place of the line the caret left, which was listed while he was in it. The resign is inside
      // the list's or the next line's own work: the list is drawn again on the run loop's next turn, as
      // `drawStaleFacts` defers.
      if !leavingPage, let id = line.rowID, guests.contains(where: { $0.place == .replacing(lineID: id) }) {
        perform(#selector(hideLinesTheCaretLeft), with: nil, afterDelay: 0, inModes: [.common])
      }
    }

    /// The page is drawn again, so a line a guest is in the place of and that the caret has left is taken out; the line
    /// that holds the keyboard now stays where it is on the screen (`draw`). Not while he composes or a resign's draw is
    /// pending, which draws it then.
    @objc private func hideLinesTheCaretLeft() {
      deferredHidingDraws += 1
      guard !isComposing, redrawAfterResign == nil, editedPage != nil, let workspace, let pageID = shownPageID else {
        return
      }
      redraw(pageID: pageID, pageDate: pageDate, in: workspace)
    }

    /// Reads a line's words into the page once they are his: not while text is marked, and once when the composition
    /// ends, merged then with what arrived from outside meanwhile. A change is reported.
    private func read(_ line: LineTextView) {
      guard let id = line.rowID, editableIDs.contains(id), editedPage != nil else { return }
      if line.markedTextRange != nil {
        let began = composingRow == nil
        composingRow = id
        if began { onComposingChange?(true) }
        return
      }
      guard composingRow == id else {
        if absorb(line) != nil { report() }
        return
      }
      composingRow = nil
      if let held = heldReplace {
        heldReplace = nil
        commitHeld(line, in: id, held: held)
      } else {
        if absorb(line) != nil {
          lastRead?.endsComposition = true
          report()
        }
        drawStaleFacts(after: line)
      }
      onComposingChange?(false)
    }

    /// Today changed while he composed, and the row he composed in kept the facts it had (`redraw`): now that the
    /// composition has ended, the page is drawn again, which reconfigures that row in place. A line its cell is giving
    /// up, or that is giving up the keyboard, is inside the list's own work: the draw waits for the next turn.
    private func drawStaleFacts(after line: LineTextView) {
      guard composingRowFactsAreStale, !leavingPage else { return }
      if line.isBeingReleased || line.isGivingUpKeyboard {
        perform(#selector(drawStaleFactsNow), with: nil, afterDelay: 0, inModes: [.common])
      } else {
        drawStaleFactsNow()
      }
    }

    @objc private func drawStaleFactsNow() {
      guard composingRowFactsAreStale, !isComposing, redrawAfterResign == nil, let workspace, let pageID = shownPageID
      else { return }
      redraw(pageID: pageID, pageDate: pageDate, in: workspace)
    }

    /// The line on screen is compared with what it was last synced with, around the caret, and the difference is the
    /// one change the page is given, so the page decides which run takes it; only while the page's line is still that
    /// text. When it has moved on, the screen was stale: the line is drawn again from the page and nothing is
    /// written. Returns the caret when the page changed; reports nothing.
    private func absorb(_ line: LineTextView) -> EditablePage.Caret? {
      guard let id = line.rowID, var page = editedPage, let words = page.content(of: id) else { return nil }
      let change = InlineTextStorage.change(
        from: line.syncedText, to: line.text, caret: NSMaxRange(line.selectedRange))
      if Array(words.plain.utf16) != Array(line.syncedText.utf16)
        || change.map({ LineTextView.holdsObjectReplacement($0.text) }) == true
      {
        // A token's character that came in by a way the line does not take one (a chip dragged within the line)
        // cannot be written as a chip: the line is drawn again from the page, as a stale one is.
        redrawLine(line, from: words)
        return nil
      }
      guard var change else { return nil }
      if LineTextView.needsCleaning(change.text) { change.text = flatten(change, in: line) }
      lastRead = TypedRead(row: id, start: change.range.lowerBound, inserted: change.text, endsComposition: false)
      let caret = page.replaceText(in: id, range: change.range, with: change.text)
      editedPage = page
      line.syncedText = line.text
      typed(in: line, caret: caret)
      return caret
    }

    /// The composition in `id` ended with changes from outside held (`replace`). What he committed goes into the page
    /// as it was when the first of them arrived, and that is merged with the latest: neither replaces the other. A
    /// row the outside change removed gets his words back by the merge's rule for a line deleted on the server and
    /// changed by him. Reported once, when he committed anything.
    ///
    /// The caret follows his words: after what he committed, in the row that holds them. That is his row when the
    /// merge kept his words there; when it put them in a row of their own (the server changed that row's words too,
    /// or deleted the to-do he wrote in), it is that row, and the keyboard goes with it.
    ///
    /// Only while the line keeps the keyboard. A composition that ends because the keyboard is going (swiped down,
    /// the host ending editing, a tap elsewhere, another page) is merged and reported, and nothing takes the keyboard
    /// back: the page is drawn once the line has let it go (`lineDidGiveUpKeyboard`), so a row that leaves the list
    /// never holds it, or not at all when another page follows.
    private func commitHeld(_ line: LineTextView, in id: String, held: (base: String, document: String, workspace: Workspace)) {
      var mine = EditablePage(document: held.base, pageDate: pageDate)
      var committed: EditablePage.Caret?
      if let change = InlineTextStorage.change(
        from: line.syncedText, to: line.text, caret: NSMaxRange(line.selectedRange)),
        let words = mine.content(of: id), Array(words.plain.utf16) == Array(line.syncedText.utf16),
        !LineTextView.holdsObjectReplacement(change.text)
      {
        committed = mine.replaceText(in: id, range: change.range, with: LineTextView.cleaned(change.text))
      }
      let merged = mergeAfterComposing(held.base, mine.document, held.document)
      // The page shown meanwhile carries the rows he removed; the merged one goes on naming them.
      editedPage = editedPage.map { replacing($0, with: merged) } ?? EditablePage(document: merged, pageDate: pageDate)
      defer { if committed != nil { report() } }
      guard shownPageID != nil, !leavingPage else { return }
      let caret = committed.flatMap { committed in
        rowHolding(wordsOf: id, in: mine, theirs: held.document).map {
          EditablePage.Caret(block: $0, offset: committed.offset)
        }
      }
      if line.isGivingUpKeyboard {
        redrawAfterResign = AfterResign(workspace: held.workspace, row: id, caret: caret)
        return
      }
      drawMerge(from: line, composedIn: id, caret: caret, in: held.workspace)
    }

    /// Draws the page after a merge his composition in `id` ended with, the caret following his words to `caret`
    /// while `line` keeps the keyboard.
    private func drawMerge(from line: LineTextView, composedIn id: String, caret: EditablePage.Caret?, in workspace: Workspace) {
      guard let pageID = shownPageID else { return }
      if line.isFirstResponder, let caret, caret.block != id {
        restructure(from: line, caret: caret, selectionLength: 0, pageID: pageID, workspace: workspace)
        return
      }
      // No row holds his words for the caret to go to and his row leaves the list: the caret goes as for any row that
      // leaves while it holds it (`draw`).
      redraw(pageID: pageID, pageDate: pageDate, in: workspace)
    }

    /// A line's resign is over: what a commit during it left to draw is drawn now that no line holds the keyboard.
    ///
    /// A line its cell is giving to another row resigns inside the list's reuse of that cell: the draw waits for the
    /// main actor's next turn. The line has the keyboard no more, so nothing he types comes between; a `replace`
    /// that does is that draw's page, as during the resign.
    fileprivate func lineDidGiveUpKeyboard(_ line: LineTextView) {
      guard redrawAfterResign != nil else { return }
      guard !line.isBeingReleased else {
        // The run loop's next turn, as a line's deferred paste (`LineTextView.replaceSoon`).
        perform(#selector(drawAfterResign), with: nil, afterDelay: 0, inModes: [.common])
        return
      }
      drawAfterResign()
    }

    @objc private func drawAfterResign() {
      guard let pending = redrawAfterResign, let pageID = shownPageID else { return }
      redrawAfterResign = nil
      redraw(pageID: pageID, pageDate: pageDate, in: pending.workspace)
    }

    /// A line's resign was refused: it still has the keyboard, so what a commit during the resign left to draw is
    /// drawn as for a line that keeps it, the caret following his words.
    fileprivate func lineKeptKeyboard(_ line: LineTextView) {
      guard let pending = redrawAfterResign else { return }
      redrawAfterResign = nil
      drawMerge(from: line, composedIn: pending.row, caret: pending.caret, in: pending.workspace)
    }

    /// The row of the page that holds `id`'s words as he has them in `mine`: `id` itself when it still does,
    /// otherwise a row the merge made for them (in neither `mine` nor `theirs`) with exactly those words.
    private func rowHolding(wordsOf id: String, in mine: EditablePage, theirs: String) -> String? {
      guard let page = editedPage, let words = mine.content(of: id)?.plain else { return nil }
      if page.content(of: id)?.plain == words { return id }
      var known: Set<String> = []
      func collect(_ blocks: [Block]) {
        for block in blocks {
          known.insert(block.id)
          collect(block.children)
        }
      }
      collect(mine.blocks)
      collect(Document.blocks(theirs))
      return page.textBlocks.first { !known.contains($0) && page.content(of: $0)?.plain == words }
    }

    /// Draws what the page made of a change typed in `line`. When only that line's words changed, the text view
    /// already shows them: nothing is redrawn, and the row only learns its words. Otherwise (a typed shortcut changed
    /// the row's kind, or made rows) the page is drawn again and the caret goes where the page put it.
    private func typed(in line: LineTextView, caret: EditablePage.Caret) {
      guard let page = editedPage, let workspace, let id = line.rowID, let pageID = shownPageID else { return }
      // Without facts: they are read from the rows' to-dos and the workspace, which a keystroke does not change, so a
      // keystroke reads no to-do's facts and the rows keep theirs.
      let rows = BlockRows.rows(for: page.blocks, in: workspace, index: heldIndex(of: workspace))
      let onlyItsWords =
        caret.block == id && rows.map(\.id) == orderedIDs
        && rows.allSatisfy { row in
          guard row.id == id else { return rowsByID[row.id]?.withoutFacts == row }
          return rowsByID[id].map { $0.withoutFacts.kind == row.kind && $0.depth == row.depth } ?? false
        }
      guard onlyItsWords, let row = rows.first(where: { $0.id == id }), let before = rowsByID[id] else {
        restructure(from: line, caret: caret, selectionLength: 0, pageID: pageID, workspace: workspace)
        return
      }
      rowsByID[id] = BlockRow(id: id, kind: before.kind, depth: row.depth, content: row.content)
      let words = InlineAttributedText.make(InlineContent(row.content), pageDate: pageDate, today: today, in: workspace)
      drawn[id] = words
      (line.superview as? LineBlockCell)?.wordsWereTyped(words)
      setTypingAttributes(of: line)
    }

    /// Typing takes the attributes of the run the page would put a character in at the caret, as `InlineContent`
    /// decides it: after a bold word at the end of a line it is bold, after a link it is not the link's.
    private func setTypingAttributes(of line: LineTextView) {
      guard
        line.markedTextRange == nil, let id = line.rowID, let workspace, let cell = line.superview as? LineBlockCell,
        var probe = editedPage?.content(of: id), Array(probe.plain.utf16) == Array(line.text.utf16)
      else { return }
      let offset = line.selectedRange.location
      probe.replace(offset..<offset, with: "x")
      let drawn = InlineAttributedText.make(probe, pageDate: pageDate, today: today, in: workspace)
      if let attributes = cell.typingAttributes(for: drawn, at: offset) { line.typingAttributes = attributes }
    }

    private func redrawLine(_ line: LineTextView, from words: InlineContent) {
      guard let id = line.rowID, let workspace else { return }
      let current = InlineAttributedText.make(words, pageDate: pageDate, today: today, in: workspace)
      drawn[id] = current
      (line.superview as? LineBlockCell)?.redrawWords(current)
    }

    /// Words that reached the line by a way that let a line break or a tab through go in as one line, on screen as in
    /// the page. The text view's own undo would no longer match its text, so it is cleared.
    private func flatten(_ change: (range: Range<Int>, text: String), in line: LineTextView) -> String {
      let words = LineTextView.cleaned(change.text)
      let onScreen = NSRange(location: change.range.lowerBound, length: change.text.utf16.count)
      line.whilePasting {
        line.textStorage.replaceCharacters(
          in: onScreen, with: NSAttributedString(string: words, attributes: line.typingAttributes))
        line.selectedRange = NSRange(location: onScreen.location + words.utf16.count, length: 0)
      }
      line.undoManager?.removeAllActions()
      refreshBar(for: line)
      return words
    }

    /// Every line the list holds a cell for, on screen or kept by the list off it.
    private var lines: [LineTextView] {
      collectionView.subviews.compactMap { ($0 as? LineBlockCell)?.line }
    }

    /// The line whose text view has the keyboard.
    var focusedLine: LineTextView? {
      lines.first { $0.isFirstResponder }
    }

    /// A line of the page has the keyboard.
    public var lineHasKeyboard: Bool { focusedLine != nil }

    /// Gives the keyboard to a row's line, with `selection` clamped to its words. A line a guest is in the place of is
    /// listed again first; from then on it holds the caret, and so stays.
    private func place(caretIn id: String, selection: NSRange) {
      if hiddenLines.contains(id), let workspace, let pageID = shownPageID {
        revealedLine = id
        redraw(pageID: pageID, pageDate: pageDate, in: workspace)
        revealedLine = nil
      }
      guard let indexPath = indexPath(ofLine: id) else { return }
      collectionView.layoutIfNeeded()
      if shownCell(at: indexPath) == nil {
        // The list moves itself to the line: a jump is no longer kept.
        endJumpKeep()
        collectionView.scrollToItem(at: indexPath, at: [], animated: false)
        collectionView.layoutIfNeeded()
      }
      guard let cell = shownCell(at: indexPath) as? LineBlockCell, cell.line.isEditable else { return }
      cell.updateConfiguration(using: cell.configurationState)
      if !cell.line.isFirstResponder { cell.line.becomeFirstResponder() }
      let length = (cell.line.text as NSString).length
      let location = min(selection.location, length)
      cell.line.selectedRange = NSRange(location: location, length: min(selection.length, length - location))
    }

    /// The text view a row's cell holds now, if the list has made one.
    private func lineView(for id: String) -> LineTextView? {
      (cell(for: id) as? LineBlockCell)?.line
    }

    /// A row's cell, if the list shows one.
    private func cell(for id: String) -> UICollectionViewCell? {
      indexPath(ofLine: id).flatMap(shownCell(at:))
    }

    /// The cell the list shows at `indexPath`. Not one it keeps hidden: UIKit keeps a cell it moved off screen, hidden,
    /// until it reuses it, and `cellForItem` still answers with it; a text view in it cannot take the keyboard.
    fileprivate func shownCell(at indexPath: IndexPath) -> UICollectionViewCell? {
      collectionView.cellForItem(at: indexPath).flatMap { $0.isHidden ? nil : $0 }
    }

    // MARK: the row's actions

    /// Hands what he asked of row `id` (of to-do `taskId`) to the host with the row's menu as it is now, unless an
    /// action is already out, or the request is stale: a swipe, a menu or ⌘/'s menu still open keeps the items it was
    /// made with after the row is redrawn, so the row must still be there with that to-do and still offer the action
    /// (`More` while its menu holds more, the button while the row shows it). True when it was handed on.
    private func reportRowAction(_ kind: RowRequest.Kind, row id: String, taskId: String) -> Bool {
      guard !actionsHeld, let onRowAction, let row = rowsByID[id],
        case .todo(let current, _, _, let facts?) = row.kind, current == taskId, let menu = facts.menu
      else { return false }
      let offered =
        switch kind {
        case .more: !menu.more.isEmpty
        case .action(.planForTodayButton): facts.planForToday
        case .action(let action):
          menu.groups.contains { $0.items.contains { $0.action == action } } || menu.swipe.contains { $0.action == action }
        }
      guard offered else { return false }
      onRowAction(RowRequest(kind: kind, rowID: id, taskId: taskId, menu: menu))
      return true
    }

    /// A to-do row's trailing swipe: the actions the web's phone bar puts first, then `More` when the menu holds more,
    /// none on a full swipe. None on the row being typed in (the system would take the keyboard away to open it),
    /// none anywhere while words are selected (a handle dragged sideways would open one), and none while an action is
    /// out. None on a guest: its actions are its buttons.
    fileprivate func trailingSwipeActions(at indexPath: IndexPath) -> UISwipeActionsConfiguration? {
      guard !actionsHeld, case .line(let id) = dataSource.itemIdentifier(for: indexPath) else { return nil }
      guard let row = rowsByID[id], case .todo(let taskId, _, _, let facts) = row.kind, let menu = facts?.menu else {
        return nil
      }
      if let line = focusedLine, line.rowID == id || line.selectedRange.length > 0 { return nil }
      func action(_ title: String, _ kind: RowRequest.Kind) -> UIContextualAction {
        UIContextualAction(style: .normal, title: title) { [weak self] _, _, done in
          done(self?.reportRowAction(kind, row: id, taskId: taskId) ?? false)
        }
      }
      // `More` holds the rest, `Cancel task` among it.
      let actions = menu.swipe.map { action($0.title, .action($0.action)) } + (menu.more.isEmpty ? [] : [action("More", .more)])
      guard !actions.isEmpty else { return nil }
      let configuration = UISwipeActionsConfiguration(actions: actions)
      // A swipe that runs on only shows the buttons.
      configuration.performsFirstActionWithFullSwipe = false
      return configuration
    }

    /// Whether ⌘/ has the row's actions to open for `line`.
    fileprivate func hasRowMenu(_ line: LineTextView) -> Bool {
      (line.superview as? TodoBlockCell)?.hasRowMenu ?? false
    }

    fileprivate func showRowMenu(_ line: LineTextView) {
      (line.superview as? TodoBlockCell)?.presentRowMenu()
    }

    // MARK: the arrow keys

    /// The next row up or down from `line`'s that takes a caret; rows that take none (a divider, a block the app does
    /// not draw) are passed over, and so is a line a guest is in the place of.
    fileprivate func row(after line: LineTextView, going direction: LineTextView.Direction) -> String? {
      guard let id = line.rowID, let index = orderedIDs.firstIndex(of: id) else { return nil }
      let takesCaret = { (id: String) in self.editableIDs.contains(id) && !self.hiddenLines.contains(id) }
      switch direction {
      case .up: return orderedIDs[..<index].last(where: takesCaret)
      case .down: return orderedIDs[(index + 1)...].first(where: takesCaret)
      }
    }

    /// The caret goes to the next row that takes one, on its visual line nearest to `line` (its last going up, its
    /// first going down), as near to `point` across as its words allow.
    fileprivate func moveCaret(from line: LineTextView, going direction: LineTextView.Direction, near point: CGPoint) {
      guard let id = row(after: line, going: direction) else { return }
      onTyped?()
      let across = line.convert(point, to: collectionView).x
      place(caretIn: id, selection: NSRange(location: 0, length: 0))
      guard let target = lineView(for: id), target.isFirstResponder else { return }
      let edge = target.caretRect(for: direction == .up ? target.endOfDocument : target.beginningOfDocument)
      let probe = CGPoint(x: target.convert(CGPoint(x: across, y: 0), from: collectionView).x, y: edge.midY)
      guard let position = target.closestPosition(to: probe) else { return }
      target.selectedTextRange = target.textRange(from: position, to: position)
    }

    // MARK: the space under the last line

    /// Whether a point in the list is in the empty space under its last row, a guest or a line (and under its header,
    /// so a tap on the day's header is never this).
    func takesTapUnderTheLastLine(at point: CGPoint) -> Bool {
      guard editedPage?.isReadable == true, !caretListHolds(point) else { return false }
      let layout = collectionView.collectionViewLayout
      var end: CGFloat = 0
      if let last = orderedItems.indices.last, let row = layout.layoutAttributesForItem(at: IndexPath(item: last, section: 0)) {
        end = row.frame.maxY
      }
      if headerView != nil,
        let header = layout.layoutAttributesForSupplementaryView(
          ofKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 0))
      {
        end = max(end, header.frame.maxY)
      }
      return point.y > end
    }

    /// A tap under the last row: the caret goes to the end of the last row when it takes a caret; when the page ends
    /// with a block that holds no words, or has no rows, an empty paragraph is made after it for the caret.
    func tapUnderTheLastLine(at point: CGPoint) {
      guard takesTapUnderTheLastLine(at: point) else { return }
      if let composing = focusedLine, composing.markedTextRange != nil {
        committingFromOutside = true
        composing.unmarkText()
        committingFromOutside = false
      }
      if let last = orderedIDs.last, editableIDs.contains(last) {
        place(caretIn: last, selection: NSRange(location: Int.max, length: 0))
        return
      }
      guard var page = editedPage, let workspace, let pageID = shownPageID, let caret = page.appendParagraph() else {
        return
      }
      editedPage = page
      redraw(pageID: pageID, pageDate: pageDate, in: workspace)
      place(caretIn: caret.block, selection: NSRange(location: caret.offset, length: 0))
      report()
    }

    // MARK: the keyboard

    /// The list follows the keyboard layout guide: the part of it the keyboard covers is inset, so its last rows can
    /// be scrolled above the keyboard, and the line being typed is brought into view.
    private func followKeyboard() {
      let list = collectionView
      let keyboardTop = list.keyboardLayoutGuide.layoutFrame.minY
      let covered = max(0, list.frameLayoutGuide.layoutFrame.maxY - keyboardTop - list.safeAreaInsets.bottom)
      guard abs(list.contentInset.bottom - covered) > 0.5 else { return }
      list.contentInset.bottom = covered
      list.verticalScrollIndicatorInsets.bottom = covered
      // Laid out as the keyboard moves, so the scroll goes with the keyboard's own animation; one of its own would be
      // cut short by it.
      if let line = focusedLine { revealCaret(of: line, animated: false) }
    }

    /// Scrolls the list just enough that the caret, with a margin, is inside what the list shows: under its top inset
    /// and above the keyboard.
    private func revealCaret(of line: LineTextView, animated: Bool = true) {
      guard line.isFirstResponder, let end = line.selectedTextRange?.end else { return }
      let list = collectionView
      let caret = line.convert(line.caretRect(for: end), to: list).insetBy(dx: 0, dy: -Self.caretMargin)
      let shown = list.bounds.inset(by: list.adjustedContentInset)
      var offset = list.contentOffset.y
      if caret.maxY > shown.maxY {
        offset += caret.maxY - shown.maxY
      } else if caret.minY < shown.minY {
        offset -= shown.minY - caret.minY
      }
      setContentOffset(clamped: offset, animated: animated)
    }

    /// Moves the list to `offset`, kept between its top (under its top inset) and its bottom (above the keyboard).
    /// Any move but the jump's own and the header's keep of it (`keepsJump`) ends the jump's keep: the list moved for
    /// something else (his caret, his line kept as guests come), and that is what it keeps from then on.
    @discardableResult
    private func setContentOffset(clamped offset: CGFloat, animated: Bool, keepsJump: Bool = false) -> Bool {
      let list = collectionView
      let offset = clamped(offset)
      guard abs(offset - list.contentOffset.y) > 0.5 else { return false }
      if !keepsJump { jumpKept = nil }
      // A move without animation ends an animation under way, which then says nothing of its end; one with animation
      // that is not the jump's replaces the jump's.
      if !animated || !keepsJump { jumpAnimating = false }
      list.setContentOffset(CGPoint(x: list.contentOffset.x, y: offset), animated: animated)
      return true
    }

    /// `offset` kept between the list's top (under its top inset) and its bottom (above the keyboard).
    private func clamped(_ offset: CGFloat) -> CGFloat {
      let list = collectionView
      let top = -list.adjustedContentInset.top
      let bottom = max(top, list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height)
      return min(max(offset, top), bottom)
    }
  }

  /// Holds the host's header view edge to edge, passing the list's margins on so the header lines up with the rows.
  private final class HeaderContainer: UICollectionReusableView {
    override init(frame: CGRect) {
      super.init(frame: frame)
      preservesSuperviewLayoutMargins = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func hold(_ view: UIView?) {
      for subview in subviews where subview !== view { subview.removeFromSuperview() }
      guard let view, view.superview !== self else { return }
      view.removeFromSuperview()
      view.translatesAutoresizingMaskIntoConstraints = false
      view.preservesSuperviewLayoutMargins = true
      addSubview(view)
      NSLayoutConstraint.activate([
        view.topAnchor.constraint(equalTo: topAnchor),
        view.leadingAnchor.constraint(equalTo: leadingAnchor),
        view.trailingAnchor.constraint(equalTo: trailingAnchor),
        view.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }
  }

  // MARK: - The formatting bar

  /// The row facts the bar shows, read once per row and again after a redraw (Correction 3): `press` reads only the
  /// caret's block, never its offset, so they hold for every caret in the row until the page's structure changes.
  struct BarRowFacts {
    let row: String
    let style: LineStyle?
    let canOutdent: Bool
    let canIndent: Bool
  }

  extension DocumentViewController {
    /// Ruling 9: the phone's accessory, iPad's shortcuts bar, nothing on the Mac.
    static func barPlacement(for idiom: UIUserInterfaceIdiom) -> BarPlacement {
      #if targetEnvironment(macCatalyst)
        return .none
      #else
        switch idiom {
        case .phone: return .accessory
        case .pad: return .assistantItem
        default: return .none
        }
      #endif
    }

    /// The view above the keyboard for `line`: the bar, where it is the phone's accessory.
    fileprivate func accessory(for line: LineTextView) -> UIView? {
      barPlacement == .accessory ? formattingBar.accessory : nil
    }

    /// iPad's groups in the shortcuts bar of the line taking the keyboard (D87), out of the one they were in; they
    /// share the phone's state and refresh, and the phone's toolbar is never made.
    fileprivate func placeBarGroups(on line: LineTextView) {
      guard barPlacement == .assistantItem else { return }
      formattingBar.placeGroups(in: line.inputAssistantItem)
    }

    /// Only tests change the placement after load: nothing the old one left stays in a shortcuts bar, and the bar is
    /// shown for the new one from a fresh read. The keyboard holder takes the placement's accessory at each hold.
    fileprivate func barPlacementChanged(from old: BarPlacement) {
      barState = nil
      barRow = nil
      if old == .assistantItem, hasFormattingBar { formattingBar.removeGroups() }
      guard let line = focusedLine else { return }
      placeBarGroups(on: line)
      line.reloadInputViews()
      refreshBar(for: line)
    }

    fileprivate func makeFormattingBar() -> FormattingBar {
      FormattingBar(
        actions: FormattingBar.Actions(
          lineStyle: { [weak self] style in
            guard let self, let line = self.focusedLine else { return }
            self.setLineStyle(style, in: line)
          },
          canSet: { [weak self] style in
            guard let self, let line = self.focusedLine else { return false }
            return self.canSetLineStyle(style, in: line)
          },
          insert: { [weak self] in
            guard let self, let line = self.focusedLine else { return }
            self.openSlashFromButton(in: line)
          },
          outdent: { [weak self] in self?.nestFromBar(.shiftTab) },
          indent: { [weak self] in self?.nestFromBar(.tab) },
          undo: { [weak self] in self?.undoFromBar(redoing: false) },
          redo: { [weak self] in self?.undoFromBar(redoing: true) },
          hideKeyboard: { [weak self] in self?.hideKeyboardFromBar() }))
    }

    /// The bar's cheap refresh, for `line` (the focused line when nil) while it has the keyboard: its undo and redo
    /// from its own manager (Ruling 10) and whether words are selected; the row facts only at another row or after a
    /// redraw. Each item is set only where it changes.
    func refreshBar(for line: LineTextView? = nil) {
      guard !barHeldForRestructure, barPlacement != .none, let line = line ?? focusedLine, line.isFirstResponder, let id = line.rowID,
        editableIDs.contains(id), let page = editedPage
      else { return }
      barRefreshes += 1
      let facts: BarRowFacts
      if let known = barRow, known.row == id {
        facts = known
      } else {
        barRowReads += 1
        let caret = EditablePage.Caret(block: id, offset: line.selectedRange.location)
        facts = BarRowFacts(
          row: id, style: page.lineStyle(of: id), canOutdent: page.canPress(.shiftTab, at: caret),
          canIndent: page.canPress(.tab, at: caret))
        barRow = facts
      }
      hearUndo(of: line)
      let state = BarState(
        style: facts.style, canInsert: Self.canInsert(style: facts.style, selection: line.selectedRange),
        canOutdent: facts.canOutdent, canIndent: facts.canIndent, canUndo: line.undoManager?.canUndo ?? false,
        canRedo: line.undoManager?.canRedo ?? false)
      guard state != barState else { return }
      barState = state
      formattingBar.show(state)
    }

    /// `+` on: a line with a style that takes it, and no words selected (Ruling 2).
    static func canInsert(style: LineStyle?, selection: NSRange) -> Bool {
      style.map(takesInsert) == true && selection.length == 0
    }

    /// The bar hears the undo manager of the line it shows: an undo, a redo or a typing group closed can change what
    /// it can do without a change of the text the bar is told of at the time.
    private func hearUndo(of line: LineTextView) {
      barLine = line
      let manager = line.undoManager
      guard manager !== heardUndoManager else { return }
      let center = NotificationCenter.default
      let names: [NSNotification.Name] = [.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange, .NSUndoManagerDidCloseUndoGroup]
      if let heard = heardUndoManager {
        for name in names { center.removeObserver(self, name: name, object: heard) }
      }
      heardUndoManager = manager
      guard let manager else { return }
      for name in names {
        center.addObserver(self, selector: #selector(undoStateMayHaveChanged), name: name, object: manager)
      }
    }

    @objc private func undoStateMayHaveChanged() {
      guard let line = barLine, let state = barState, let manager = line.undoManager,
        manager.canUndo != state.canUndo || manager.canRedo != state.canRedo
      else { return }
      refreshBar(for: line)
    }

    /// Outdent and Indent: his composition committed and the words waiting read first (`readyForChange`), then the
    /// key the page takes, as Shift-Tab and Tab. Nothing without a line that has the keyboard (Ruling 16).
    private func nestFromBar(_ key: EditablePage.Key) {
      guard let line = focusedLine, let ready = readyForChange(line), let before = editedPage?.document else { return }
      _ = pageTakes(key, in: line)
      // A key taken reported the page with what was read; one the page refused reports what was read alone.
      if editedPage?.document.hasSameCodeUnits(as: before) == false {
        onTyped?()
      } else if ready.read {
        report()
      }
    }

    /// Undo and Redo of the focused line's own manager, after the commit.
    private func undoFromBar(redoing: Bool) {
      guard let line = focusedLine, let ready = readyForChange(line) else { return }
      if ready.read { report() }
      guard let manager = line.undoManager, redoing ? manager.canRedo : manager.canUndo else { return }
      if redoing { manager.redo() } else { manager.undo() }
    }

    /// Ruling 11: whatever a resign does follows (the list closes, the line saves).
    private func hideKeyboardFromBar() {
      guard focusedLine != nil else { return }
      view.endEditing(true)
    }
  }
#endif
