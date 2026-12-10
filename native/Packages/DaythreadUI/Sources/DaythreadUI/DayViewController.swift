#if canImport(UIKit)
  import DaythreadCore
  import DaythreadEditor
  import DaythreadSync
  import Observation
  import SwiftUI
  import UIKit

  /// One day: its header (the page's first row), its page or what a day without one says, the quiet controls to reach
  /// other days, the changes not saved, and the More menu. Changing the day replaces the page in place; nothing is
  /// pushed.
  /// Where the action out on the day screen came from (§12.4): what is dimmed, and what its notice's Undo dims again.
  enum ActionOrigin: Equatable {
    /// The row's id.
    case row(String)
    case strip(taskId: String)
    /// A suggestion's button: its item's id.
    case suggestion(String)
    /// `Apply all` or `Dismiss`.
    case draftLine
    /// `plus` on a row under `N more open`: its to-do's id.
    case moreOpen(taskId: String)
    /// A choice of the notice's menu (`Move to`): nothing on the page is dimmed.
    case notice
  }

  @MainActor
  final class DayViewController: UIViewController {
    enum AccountRow: Equatable {
      case roundTrip(failing: Int, total: Int)
      case address(String)
      case signOut
    }

    /// The More menu's rows, the account's: the address the engine last published, and "Sign out" only while a session
    /// is stored (from a hidden copy the engine's count of unsent changes means nothing). No rows, no More button.
    static func accountRows(state: SyncState, roundTrip: AppModel.RoundTrip?) -> [AccountRow] {
      var rows: [AccountRow] = []
      if let roundTrip { rows.append(.roundTrip(failing: roundTrip.failing, total: roundTrip.total)) }
      if let address = state.address { rows.append(.address(address)) }
      if state.signedIn { rows.append(.signOut) }
      return rows
    }

    /// The sign-out alert's title.
    static func unsentTitle(_ count: Int) -> String {
      count == 1 ? "1 change not sent" : "\(count) changes not sent"
    }

    /// What a button of a day without a page asks the server for.
    enum DayAction: Equatable {
      /// "Add page" on a past day, or "Add a new page" beside a page in Trash.
      case add
      /// "Create page" on a future day.
      case create
      case restore(trashId: String)

      /// The empty state's second line after the server could not be reached or would not do it, naming what the
      /// button tried.
      var failureLine: String {
        switch self {
        case .add: "Couldn't add a page · try again"
        case .create: "Couldn't create a page · try again"
        case .restore: "Couldn't restore · try again"
        }
      }
    }

    private struct Attempt: Equatable {
      let date: LocalDate
      let action: DayAction
    }

    private let model: AppModel
    /// The day shown; nil follows `model.today`, so the screen moves at the account's midnight.
    private(set) var shownDate: LocalDate?
    /// What was drawn last.
    private(set) var content: DayContent?
    /// What the day says in place of a page; nil while it shows one.
    private(set) var emptyState: UIContentUnavailableConfiguration?
    /// The one empty-state action that may run at a time; its button shows the system's activity indicator.
    private var running: Attempt?
    private var failed: Attempt?
    private var drawnDate: LocalDate?
    /// Fires at the account's next midnight.
    private(set) var dayTimer: Timer?
    private var scheduledChange: Date?

    /// The page being edited, and the page his words on it were typed onto: the document the list was last given
    /// from outside (by `edit`, a change from outside, or a merge), never one of its own changes coming back.
    private struct OpenPage {
      let id: String
      /// The account whose page the list was handed: his words on it are that account's, and are written, merged and
      /// stored under it only. Nil when no copy was shown, so nothing he types is written.
      let owner: String?
      var startedFrom: String
      /// The rows he removed one at a time that the list names: as it last reported them, carried over each page it
      /// has been handed since as it carries them (`DraftMerging.rowsStillRemoved`), so what it would report next.
      var singleDeleteIds: [String] = []
    }

    private let document = DocumentViewController()
    private var openPage: OpenPage?
    /// The workspace the list was last handed.
    private var listWorkspace: Workspace?
    /// A merge of the open page is being made and handed over: until the engine has it, what it publishes for the
    /// page is older than the screen.
    private var merging = false
    /// The last merge put a line of his below the server's; the status line says so until he types again.
    private var saysMerged = false
    /// A merge waits for the composition to end (`onComposingChange`).
    private var mergeAfterComposition = false
    /// The documents handed to the list's `replace`, in order (tests read it).
    private(set) var replacedDocuments: [String] = []
    /// Where "Copy draft" puts the draft's words.
    var pasteboard = UIPasteboard.general
    private let refreshControl = UIRefreshControl()
    let emptyView = UIContentUnavailableView(configuration: UIContentUnavailableConfiguration.empty())
    /// The later day's prompt in the header (§16.8), configured from `emptyState`; hidden on every other content. In
    /// the header rather than the background, so the rows under it follow it.
    let laterDayPromptView = UIContentUnavailableView(configuration: UIContentUnavailableConfiguration.empty())
    /// The list's background on a day without a page: the empty state, in the space under the header.
    private lazy var emptyBackground = UnderHeaderView(content: emptyView) { [weak self] in
      self?.spaceUnderHeader ?? .zero
    }
    private(set) lazy var headerView = DayHeaderView { [weak self] in self?.pickDay() }
    /// The strip above the page: what it shows, its fold, and what it was asked.
    let factsModel = DayFactsModel()
    /// The strip, in the header under the title. Its height is its own, reported as its preferred content size.
    private lazy var factsHost = DayFactsHostingController(rootView: DayFactsView(model: factsModel))
    /// The strip's view, in the header.
    var factsView: UIView { factsHost.view }
    /// How many times the facts were worked out (tests read it).
    private(set) var factsReads = 0
    /// How many indexes the screen built (tests read it).
    private(set) var indexesBuilt = 0
    /// What today's page shows of its draft, worked out in `showDay`; nil on another day, with no live page of today,
    /// or with no copy shown.
    private(set) var draftView: DraftView?
    /// How many times `DraftView.of` ran (tests read it).
    private(set) var draftReads = 0
    /// The workspace and page `draftView` was worked out from: an ask's change alone redraws the line without it.
    private var draftViewOf: (workspace: Workspace, pageId: String)?
    /// The page's guest rows, composed from what the screen reads.
    private var dayGuests = DayGuests()
    /// The guest rows the list was handed last. Set only where guests are handed (`handGuests`, `replaceList`, `edit`,
    /// the empty day's `show`).
    private var handed = DayGuests.Handed.none
    /// The fold of `N more open`: folded when today is first drawn, forgotten when he leaves today or its list empties.
    var moreOpenIsOpen: Bool { dayGuests.moreOpenIsOpen }
    /// How many times the guests were placed on a page's words, and the events rows read (tests read them).
    var placings: Int { dayGuests.placings }
    var eventRowsReads: Int { dayGuests.eventRowsReads }
    /// The suggestions the list was handed last, by item id (tests read it).
    var drawnSuggestions: [String] { handed.suggestionIDs }
    /// The guest rows the list was handed last (tests read them).
    var handedGuests: [GuestRow] { handed.guests }
    /// The jump waiting for its day's draw: that day and the line. Set by `openEvent`; settable so a test can pin the
    /// draw's check alone. It belongs to the account it was made under (`pendingJumpOwner`).
    var pendingJump: (day: LocalDate, blockId: String)? {
      didSet {
        pendingJumpOwner = pendingJump == nil ? nil : model.state.owner
        pendingJumpIsABlockersLine = false
      }
    }
    /// The account the pending jump was made under: a draw of another account's copy drops it.
    private var pendingJumpOwner: String?
    /// The pending jump is a blocker's line from a Tasks row (`openLine`): its day with no live page by the draw says
    /// `Couldn't find that line` (§17.7), where an events row's jump shows the day's empty state and nothing more
    /// (§14.7). Set after `pendingJump`, whose every change clears it.
    private var pendingJumpIsABlockersLine = false
    /// How many times the header was laid out (`layOutHeader`): what a test waits on for the strip's later layout.
    private(set) var headerLayouts = 0
    /// The index the events rows were last composed with: an events row's tap reads its event again from it.
    private var eventsIndex: TodoIndex?
    /// In `edit`, his draft is behind and the list keeps the guests it was handed: the line keeps the words it said of
    /// them, and both change together when the merge is drawn.
    private var keepsHandedGuests = false

    /// §13.6, the web's `HOLD_MS`.
    static let holdAfterTyping = SuggestionHold.after
    /// Whether today's suggestions wait while he types; the wait itself is `holdWait`.
    private var hold = SuggestionHold()
    /// The guests the hold keeps from the list: what the line counts while held.
    private var withheld = DayGuests.Handed.none
    /// Waits out the 3 seconds after his last key.
    private var holdWait: Task<Void, Never>?
    private let holdSleep: @Sendable (Duration) async throws -> Void
    /// Today's suggestions are held: the line says `Suggestions ready · Show`, no suggestion is drawn, nor `N more open`
    /// unless it was drawn before they came (tests read it).
    var suggestionsHeld: Bool { hold.held }
    private let heldButton = UIBarButtonItem(image: UIImage(systemName: "exclamationmark.triangle"))
    private let moreButton = UIBarButtonItem(image: UIImage(systemName: "ellipsis"))
    private lazy var previousButton = symbolButton("chevron.left", label: "Previous day") { $0.step(by: -1) }
    private lazy var nextButton = symbolButton("chevron.right", label: "Next day") { $0.step(by: 1) }
    private lazy var todayButton = UIBarButtonItem(
      primaryAction: UIAction(title: "Today") { [weak self] _ in self?.open(nil) })
    private lazy var tickFeedback = UIImpactFeedbackGenerator(style: .light, view: view)

    /// The day shown.
    var date: LocalDate { shownDate ?? model.today }

    /// What an action's notice is of: where it was made (a row, the strip, the draft), the page it did not overtake
    /// (nil: it had none to wait for), the day and account it was made under, and what its Undo sends.
    private struct Acted {
      let origin: ActionOrigin
      let pageId: String?
      let date: LocalDate
      let owner: String
      let undo: UndoOf

      /// The operation the notice's `Undo` names: the one undone, or the skip reopened.
      var operationId: String {
        switch undo {
        case .server(let operationId), .snooze(let operationId, _): operationId
        case .reopen(let ticket): ticket.skippedBy
        }
      }
    }

    /// What an Undo sends: the server's `undo` of the operation, offered while the server's one slot holds it; or a
    /// skip's `reopen-draft` (§13.8), which does not use the slot, so it is not withdrawn when the slot moves and does
    /// not hold an answer's `set-draft` back; or a move's `undo` (§14.5), offered as `.server`'s, whose done answer
    /// shows `back`, the `Skipped` notice it was chosen from, again.
    private enum UndoOf {
      case server(String)
      case reopen(DraftTicket)
      case snooze(operationId: String, back: Skip)
    }

    /// A `Skipped` notice (§13.8, §14.5): its words, the skip's ticket, where it was made, the page, day and account it
    /// was made under. What `Move to` sends, and what its move's Undo shows again.
    private struct Skip: Equatable {
      let text: String
      let ticket: DraftTicket
      let origin: ActionOrigin
      let pageId: String
      let date: LocalDate
      let owner: String
    }

    /// How the notice waits out its time, and whether it takes VoiceOver as running (tests hold both).
    private let noticeSleep: @Sendable (Duration) async throws -> Void
    private let voiceOverRunning: @MainActor () -> Bool
    /// The notice and its `Undo`, as every screen shows them; it holds the server's Undo slot while this screen's
    /// action is out. Its `offer` is `noticeOf`'s, by operation.
    private(set) lazy var screenNotice = ScreenNotice(
      model: model, sleep: noticeSleep, voiceOverRunning: voiceOverRunning,
      actionIsOut: { [weak self] in self?.actionOut != nil },
      onWithdrawn: { [weak self] _ in self?.noticeOf = nil })
    /// The notice, over the page (on a phone under the status bar, at regular width under the navigation bar); it says
    /// what the last row action did.
    var notice: NoticeView { screenNotice.notice }
    /// The notice showing is of this action; nil when it offers no Undo. Set only right after `screenNotice` shows
    /// an offer of the same operation.
    private var noticeOf: Acted? {
      didSet {
        // The notice is no longer a move's (`moved` sets this before it keeps its move): the move's pages go with it.
        moveOf = nil
        if noticeOf == nil { screenNotice.forget() }
      }
    }
    /// The move the notice's `Undo` puts back: its local operation id (`move-<uuid>`), the page and account it was made
    /// on, and the page before and after it.
    private struct MovedLines {
      let operationId: String
      let pageId: String
      let owner: String
      let before: String
      let after: String
    }
    /// The move whose `Undo` the notice may offer; set only right after `screenNotice` shows its offer. Its `Undo` is
    /// the screen's own, not the server's slot (D73).
    private var moveOf: MovedLines?
    /// Whether the screen keeps a move's pages for its `Undo` (tests read it).
    var keepsAMove: Bool { moveOf != nil }
    /// The action or Undo out on the screen, and where it came from: no other runs until it is answered (§12.4; one
    /// at a time for the whole app, held by `model.beginAction`, §15.6). Setting it dims its row (of the page, or of
    /// the strip), disables the strip and the draft's line, and holds every row's actions and every suggestion's
    /// buttons on whatever day is shown; leaving the day takes the dimming away while it stays out.
    private(set) var actionOut: ActionOrigin? {
      didSet {
        guard actionOut != oldValue else { return }
        // The model holds it for the whole app: every site that sets it checked `model.actionIsOut` in the same turn,
        // so a refusal here is a programmer's error, never a person's path. Checked in release too: going on would run
        // a second action while the model keeps the other holder's.
        if oldValue == nil {
          let began = model.beginAction(for: self)
          precondition(began, "an action began while another was out")
        } else if actionOut == nil {
          model.endAction(for: self)
        }
        // A suggestion's id dims its guest row; Apply all and Dismiss dim no single row.
        switch actionOut {
        case .row(let id), .suggestion(let id): document.actingRow = id
        case .moreOpen(let taskId): document.actingRow = DayGuests.moreOpenRowID(taskId)
        case .strip, .draftLine, .notice, nil: document.actingRow = nil
        }
        document.pausesRowActions = actionOut != nil
        if case .strip(let taskId) = actionOut { factsModel.acting = taskId } else { factsModel.acting = nil }
        updateStripEnabled()
        screenNotice.noteSlot()
      }
    }
    /// The suggestion whose decision (or its Undo) is out, by item id: its row is the one drawn dimmed.
    var actingSuggestion: String? {
      if case .suggestion(let itemId) = actionOut { itemId } else { nil }
    }
    /// The indexes the last `ListReading`s were read with, newest first, and the workspaces they are of: the list's
    /// workspace and a state's are read again at the next state, at no cost.
    private var readingIndexes: [(workspace: Workspace, index: TodoIndex)] = []
    /// The workspaces `readingIndexes` holds, newest first (tests read it).
    var indexedWorkspaces: [Workspace] { readingIndexes.map(\.workspace) }
    /// The newest index `readingIndexes` holds (tests read what it parsed).
    var newestIndex: TodoIndex? { readingIndexes.first?.index }
    /// The account the indexes in `readingIndexes` were built under: another's lends its drafts to no index.
    private var indexesOwner: String?

    /// The repeat editor and the blocker picker a row opens over the day page (§18.6): presented, read and sent by
    /// `RowSheets`, each send begun and ended as this row's action by the day site (`sheetSite`).
    private(set) lazy var sheets = RowSheets(model: model, site: sheetSite())
    /// The open sheet's readings, worked out off the main actor (D62): asked only while a sheet is up, it forgets what
    /// it read when the sheet closes. Its first reading reuses the screen's newest index.
    private(set) lazy var sheetReader = OffMainReader<DaySheetAsked, DaySheetReading>(
      model: model, read: sheetRead,
      applied: { [weak self] reading, owner, readAt in self?.sheetApplied(reading, of: owner, at: readAt) },
      needsUpdate: { [weak self] in self?.setNeedsUpdateProperties() },
      moved: { [weak self] readAt in self?.sheetMoved(to: readAt) },
      lend: { [weak self] in
        guard let self, let newest = readingIndexes.first else { return nil }
        return (newest.workspace, newest.index, indexesOwner)
      })
    private let sheetRead: SheetRead
    /// A sheet is coming for a row: his words are being handed over (D63). Meanwhile no row's action, `More`'s choice
    /// or sheet starts.
    private(set) var sheetComing = false
    /// The row the sheet up (or last up) was opened from, and the page, day and account shown then: what its sends'
    /// notices are of, the page they name, and what `dismissSheetsIfAway()` compares (tests read it). Set only by a
    /// present that succeeded, and kept once the sheet has gone: `Done` sends after its dismissal, and that send names
    /// this row's page whatever page is shown by then. No other sheet presents while it is out (`RowSheets.present`).
    private(set) var sheetRow: SheetRow?

    struct SheetRow {
      let rowID: String
      let taskId: String
      let pageId: String
      let pageDate: LocalDate
      let owner: String
    }

    /// `noticeSleep`: how the notice waits out its time; `voiceOverRunning`: whether it takes VoiceOver as running;
    /// `holdSleep`: how the hold waits out its 3 seconds; `sheetRead`: how a row's sheet is read (tests hold all four).
    init(
      model: AppModel, noticeSleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep,
      voiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning },
      holdSleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep,
      sheetRead: @escaping SheetRead = DayViewController.readSheet
    ) {
      self.model = model
      self.noticeSleep = noticeSleep
      self.voiceOverRunning = voiceOverRunning
      self.holdSleep = holdSleep
      self.sheetRead = sheetRead
      super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    isolated deinit {
      dayTimer?.invalidate()
      holdWait?.cancel()
      if let openPage { model.closed(openPage.id) }
      // A screen gone has no action out: its answer would be said nowhere, and another screen may start one.
      model.endAction(for: self)
    }

    override func viewDidLoad() {
      super.viewDidLoad()
      view.backgroundColor = .systemBackground
      // The day's title is the page's first row; the bar holds only the quiet controls.
      navigationItem.largeTitleDisplayMode = .never
      moreButton.accessibilityLabel = "More"
      // Both menus are built when opened, from the state of that moment.
      moreButton.menu = UIMenu(children: [
        UIDeferredMenuElement.uncached { [weak self] completion in completion(self?.accountMenu() ?? []) }
      ])
      heldButton.accessibilityLabel = "Not saved"
      heldButton.menu = UIMenu(children: [
        UIDeferredMenuElement.uncached { [weak self] completion in completion(self?.heldMenu() ?? []) }
      ])
      // Ghost buttons, as the web's phone app has them: no glass capsule, the secondary colour. Not saved keeps the
      // system's red.
      for item in [todayButton, previousButton, nextButton, moreButton, heldButton] {
        item.hidesSharedBackground = true
        item.tintColor = .secondaryLabel
      }
      heldButton.tintColor = .systemRed
      document.onTick = { [weak self] taskId in self?.tick(taskId) }
      document.onRowAction = { [weak self] request in self?.rowRequested(request) }
      document.onLineRequested = { [weak self] rowID, line in self?.lineRequested(rowID: rowID, line: line) }
      document.onDateTapped = { [weak self] day in self?.dateTapped(day) }
      document.onGuestAction = { [weak self] guestID, actionID in self?.guestTapped(guestID, actionID) }
      notice.onUndo = { [weak self] operationId in self?.undo(operationId) }
      notice.onChoose = { [weak self] operationId, item in self?.chose(item, onNoticeOf: operationId) }
      document.onChange = { [weak self] document, singleDeleteIds in self?.wrote(document, singleDeleteIds) }
      document.onMoved = { [weak self] label, before, after in self?.moved(label, before, after) }
      // The hold is decided when a state is drawn; a key only notes the time.
      document.onTyped = { [weak self] in
        guard let self else { return }
        hold.typed(at: model.now())
      }
      factsModel.onShow = { [weak self] in self?.releaseHold() }
      document.onComposingChange = { [weak self] composing in
        if !composing { self?.compositionEnded() }
      }
      document.headerView = headerView
      headerView.onResize = { [weak self] in self?.emptyBackground.setNeedsLayout() }
      factsHost.sizingOptions = [.intrinsicContentSize, .preferredContentSize]
      factsHost.safeAreaRegions = []
      factsHost.view.backgroundColor = .clear
      factsHost.onPreferredContentSizeChange = { [weak self] in self?.stripHeightChanged() }
      // Its view lies in the list's header: UIKit requires the controller whose view holds it to be its parent.
      document.addChild(factsHost)
      headerView.hold(facts: factsHost.view)
      factsHost.didMove(toParent: document)
      laterDayPromptView.isHidden = true
      headerView.hold(prompt: laterDayPromptView)
      factsModel.onBringBack = { [weak self] taskId in self?.stripRequested(taskId, on: nil) }
      factsModel.onAnotherDay = { [weak self] taskId, date in self?.stripRequested(taskId, on: date) }
      factsModel.onPickDate = { [weak self] taskId in self?.presentStripDatePicker(for: taskId) }
      factsModel.onApplyAll = { [weak self] in self?.decideAll(.apply) }
      factsModel.onDismiss = { [weak self] in self?.decideAll(.skip) }
      factsModel.onRetry = { [weak self] in
        guard let self, date == model.today, case .page(let page) = content else { return }
        model.retryDraft(page)
      }
      factsModel.onEvents = { [weak self] in
        guard let self else { return }
        // The caret stays where it is: with the keyboard up he sees where it went, and his line where the scroll put
        // it. The rows a third of the way down and tinted, as a row's tap lands; with none, 1d.1's heading at the top.
        if let first = DayGuests.firstEventsGuest(in: handed) {
          if document.scroll(toGuest: first, animated: false, position: .thirdDown) { document.tint(guest: first) }
        } else if let heading = factsModel.facts.eventsHeadingId {
          document.scroll(toRow: heading, animated: true)
        }
      }
      registerForTraitChanges([UITraitHorizontalSizeClass.self]) { (self: Self, _) in self.setNeedsUpdateProperties() }

      addChild(document)
      document.view.frame = view.bounds
      document.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.addSubview(document.view)
      document.didMove(toParent: self)
      screenNotice.attach(to: view)
      // The list stays on a day without a page, holding the empty state as its background, so pull to refresh works
      // on every day.
      list?.refreshControl = refreshControl
      if let list { setContentScrollView(list) }
      refreshControl.addTarget(self, action: #selector(pulled), for: .valueChanged)

      NotificationCenter.default.addObserver(
        self, selector: #selector(dayMayHaveChanged), name: UIApplication.significantTimeChangeNotification, object: nil)
      // A timer counts no time while the device sleeps, so after a sleep it would fire late. The root view controller
      // checks the day and refreshes on activation; here only the timer is set again.
      NotificationCenter.default.addObserver(
        self, selector: #selector(becameActive), name: UIScene.didActivateNotification, object: nil)
    }

    /// The notice moves over the navigation controller's view (`ScreenNotice.place(in:)`).
    override func viewIsAppearing(_ animated: Bool) {
      super.viewIsAppearing(animated)
      screenNotice.place(in: self)
      sheetReader.appeared()
      // A change of the strip's height that came while the screen was away is laid out now.
      if headerLayoutPending { stripHeightChanged() }
    }

    /// Leaving the Today tab commits what he composes and sends what he wrote at once (§15.7, D9), as the web flushes a
    /// page's save on leaving it: a to-do just typed is in Tasks when he gets there. `saveNow` sends nothing when
    /// nothing is stored, and an action out or a merge under way is not touched by it.
    override func viewWillDisappear(_ animated: Bool) {
      super.viewWillDisappear(animated)
      document.commitComposition()
      model.saveNow()
      // An Undo VoiceOver keeps open would hold the server's slot while he is elsewhere.
      screenNotice.screenLeft()
    }

    /// The header's deferred layout is not run for a screen that is gone; it waits until the screen appears again.
    override func viewDidDisappear(_ animated: Bool) {
      super.viewDidDisappear(animated)
      sheetReader.disappeared()
      // No draw comes while the screen is away: a jump waiting for one would come back with him, uninvited.
      pendingJump = nil
      NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(layOutHeader), object: nil)
    }

    /// UIKit calls this again whenever what it reads from `model` changes; a change of day or of an empty state's
    /// action asks for it.
    override func updateProperties() {
      super.updateProperties()
      // A day opened before it was today is today now: from here on the screen follows today.
      if shownDate == model.today { shownDate = nil }
      let state = model.state
      // Read so that this runs again once a page's last call is answered: a state passed over while the screen was
      // ahead is then drawn.
      _ = model.answeredWrites
      // Before the page is drawn, so its rows' marks read this today; a new today redraws them at midnight.
      if document.today != model.today { document.today = model.today }
      let date = date
      let status = StatusLine.text(
        state: state, keepsChanges: model.keepsChanges, pageId: model.workspace?.dayPage(date)?.id, merged: saysMerged)
      if headerView.show(DayHeading(for: date, today: model.today), status: status) { document.headerDidChange() }
      showDay()

      let stuck = !HeldMenu.draftSections(state.drafts, in: state.workspace).isEmpty
      let controls = DayControls.controls(
        for: date, today: model.today, regularWidth: traitCollection.horizontalSizeClass == .regular,
        hasHeld: !state.held.isEmpty || stuck,
        hasMore: !Self.accountRows(state: state, roundTrip: model.roundTrip).isEmpty)
      previousButton.isEnabled = date.adding(days: -1) != nil
      nextButton.isEnabled = controls.canGoNext
      // Set only when they change, so a state change that moves nothing does not lay the bar out again. The bar
      // takes its trailing items from the trailing edge.
      let navigationBar = Array(buttons(controls.navigationBar).reversed())
      if navigationItem.rightBarButtonItems ?? [] != navigationBar { navigationItem.rightBarButtonItems = navigationBar }
      scheduleDayChange()
    }

    var list: UICollectionView? { document.view as? UICollectionView }

    /// The space left for the empty state in the list's background: under the header with the list at rest, and over
    /// the tab bar.
    private var spaceUnderHeader: UIEdgeInsets {
      guard let list else { return .zero }
      let header =
        headerView.superview != nil
        ? headerView.convert(headerView.bounds, to: list)
        : list.layoutAttributesForSupplementaryElement(
          ofKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 0))?.frame ?? .zero
      return UIEdgeInsets(
        top: header.maxY + list.adjustedContentInset.top, left: 0, bottom: list.adjustedContentInset.bottom, right: 0)
    }

    /// The Today tab tapped again while today is shown: the page's top, as the system's tabs do.
    func scrollToTop() {
      guard let list else { return }
      list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top), animated: true)
    }

    /// Draws the day from what the model draws: its page, edited, or an empty one under what the day says instead.
    private func showDay() {
      // First, before anything of another account's copy is drawn under a sheet of this one's.
      dismissSheetsIfAway()
      defer {
        // Again once the page is handed: the draw itself may have changed the page shown (midnight, a merge closing
        // it). Then the sheet up reads this state.
        dismissSheetsIfAway()
        askSheetReading()
      }
      keepsHandedGuests = false
      // He left today, no copy is shown, today moved on or the account changed: the visit the hold was of is over.
      if hold.visitEnded(
        drawing: model.workspace == nil ? nil : date, today: model.today, owner: model.state.owner)
      {
        holdChanged()
        dayGuests.visitEnded()
      }
      guard let workspace = model.workspace else {
        // No copy is shown (signed out, or another account's): nothing of the last account's is said above the page,
        // and no jump made under it is kept for the next copy.
        eventsIndex = nil
        pendingJump = nil
        if factsModel.eventsGo { factsModel.eventsGo = false }
        showFacts(.none)
        factsModel.show(laterDay: [])
        showPrompt(nil)
        showDraft(of: nil, in: nil)
        handGuests(.none)
        updateStripEnabled()
        return
      }
      let date = date
      let content = DayContent.content(for: date, today: model.today, in: workspace)
      self.content = content
      let laterDay = content == .notYet
      let eventsGo = if case .page = content { date == model.today } else { false }
      if factsModel.eventsGo != eventsGo { factsModel.eventsGo = eventsGo }
      // Another day was drawn last: today, if it is today, is shown again (§13.3).
      let cameBack = drawnDate != nil && drawnDate != date
      if case .page = content, failed?.date == date { failed = nil }
      let drawnWith: Workspace
      if case .page(let page) = content {
        drawnWith = edit(page, in: workspace)
      } else {
        // Until the engine has made today's page, an empty one stands in for it; on a later day it holds the day's
        // events rows (§16.8). Shown first: what he was composing on the page before is reported for that page.
        if let page = Self.emptyPage(on: date) {
          let guests = laterDay ? composeLaterDayGuests(on: date, in: workspace) : .none
          document.show(page: page, in: workspace, index: todoIndex(of: workspace), guests: guests.guests)
          handed = guests
        } else {
          handGuests(.none)
        }
        closePage()
        // A later day's events rows are tapped through it; no other day without a page hands any.
        if !laterDay { eventsIndex = nil }
        drawnWith = workspace
      }
      updateFacts(from: drawnWith, on: date)
      factsModel.show(
        laterDay: laterDay ? CalendarTasks.rows(on: date, index: todoIndex(of: workspace), today: model.today) : [])
      updateStripEnabled()

      emptyState = emptyState(for: content, on: date)
      if let emptyState { emptyView.configuration = emptyState }
      // A later day's prompt is in the header, so its events rows follow it; a background is covered by rows.
      showPrompt(laterDay ? emptyState : nil)
      list?.backgroundView = emptyState == nil || laterDay ? nil : emptyBackground
      if drawnDate != date {
        if drawnDate != nil, let list {
          list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top), animated: false)
          // He left the day: what he wrote there goes now, not after the wait.
          model.saveNow()
          // What a row action of that day says, and its dimmed row, stay with that day; an action still out is
          // answered, and said nowhere, and holds this day's rows' actions until then.
          screenNotice.dismiss()
          noticeOf = nil
          document.actingRow = nil
          factsModel.acting = nil
        }
        drawnDate = date
      }
      if date == model.today, case .page(let page) = content {
        model.todayDrawn(page)
        if cameBack { model.cameBackToToday(page) }
        // After the ask it may have made, so the first draw of the ask already says `Preparing…`.
        showDraft(of: drawnWith.page(page.id) ?? page, in: drawnWith)
      } else {
        showDraft(of: nil, in: nil)
      }
      // Last: after the page was handed to the list and, for a new day, the offset set back and the notice dismissed,
      // so the list keeps the row where the jump puts it through the strip's later layout.
      takePendingJump()
    }

    // MARK: Writing

    /// The day's page in the list, edited. While the screen is ahead of the engine (what it wrote is not all stored,
    /// or a merge is being handed over) its words are the truth, and only what else the list draws (to-dos' circles,
    /// page titles) follows the workspace. Once the engine has it all, a page that differs from the screen's was
    /// changed from outside (a save's answer, a load with no draft, a discard), and the list takes it.
    ///
    /// The same page of another account (the engine moved to that account's copy on its own) is another page, whether
    /// or not the screen is ahead: the words on screen are the first account's.
    ///
    /// Returns the workspace the page is drawn against: `workspace` when the list takes the page, else `workspace` with
    /// his words drawn in.
    @discardableResult
    private func edit(_ page: Page, in workspace: Workspace) -> Workspace {
      let owner = model.state.owner
      guard let open = openPage, open.id.utf8.elementsEqual(page.id.utf8), open.owner == owner,
        let mine = document.document
      else {
        let previous = openPage?.id
        let guests = composeGuests(on: page.document, of: page.id, in: workspace)
        // Another page: what he was composing on the one before is reported for that one, so `openPage` moves after.
        document.edit(
          page: page, in: workspace, index: todoIndex(of: workspace), afresh: openPage != nil, guests: guests.guests)
        handed = guests
        if let previous { model.closed(previous) }
        model.opened(page.id)
        openPage = OpenPage(id: page.id, owner: owner, startedFrom: page.document)
        listWorkspace = workspace
        saysMerged = false
        mergeIfBehind()
        return workspace
      }
      let ahead = merging || model.isWriting(page.id)
      let draft = model.state.drafts.first { $0.id.utf8.elementsEqual(page.id.utf8) }
      // With no draft, the page is the server's, and what he types next is typed onto it: after a save landed it is
      // what was saved, even when that is what the screen already shows.
      if !ahead, draft == nil { openPage?.startedFrom = page.document }
      // A draft behind the server's page is the stored one, older than the screen: it is merged, never taken.
      let drawnWith: Workspace
      if !ahead, draft?.state != .behind, !page.document.utf8.elementsEqual(mine.utf8) {
        replaceList(
          with: page.document, in: workspace,
          guests: composeGuests(on: page.document, of: page.id, in: workspace))
        if draft != nil { openPage?.startedFrom = page.document }
        listWorkspace = workspace
        drawnWith = workspace
      } else {
        // His words stay; the list is handed the new workspace only when it would draw a row of them differently, and
        // the guests alone when only they changed.
        let drawn = workspace.drawing(draft: mine, of: page.id)
        // Behind, his words are merged next, and the merge hands the guests with the rows they became: placed now on
        // his words, which do not hold those rows yet, an applied suggestion would leave before its row came.
        keepsHandedGuests = draft?.state == .behind
        let guests = keepsHandedGuests ? handed : composeGuests(on: mine, of: page.id, in: drawn)
        if reading(mine, on: page.date, in: drawn) != listWorkspace.map({ reading(mine, on: page.date, in: $0) }) {
          replaceList(with: mine, in: drawn, guests: guests)
          listWorkspace = drawn
        } else {
          handGuests(guests)
        }
        drawnWith = drawn
      }
      mergeIfBehind()
      return drawnWith
    }

    // MARK: The strip above the page

    /// Works the day's facts out from `workspace`, the one the page is drawn against, with the index of that same
    /// value (`DayFacts.of` does not check that they agree). While his words stay on the page, the list's reading has
    /// already built that index; when the list takes the page, or on a day without one, `todoIndex(of:)` builds it
    /// here (and keeps it for the next state). Only `showDay` calls this, when a state or the day is drawn: a
    /// keystroke draws neither.
    private func updateFacts(from workspace: Workspace, on date: LocalDate) {
      factsReads += 1
      showFacts(DayFacts.of(day: date, in: workspace, index: todoIndex(of: workspace), today: model.today))
    }

    /// The strip's controls work while no action is out and today's page is not being made (§12.4).
    private func updateStripEnabled() {
      let enabled = actionOut == nil && content != .askingForToday
      if factsModel.enabled != enabled { factsModel.enabled = enabled }
    }

    /// Hands `facts` to the strip when they differ from those it shows; `showDraft`, which every draw ends with, then
    /// shows or hides the strip once for both.
    private func showFacts(_ facts: DayFacts) {
      factsModel.show(facts)
    }

    /// Works out what today's live `page`, as `workspace` draws it, shows of its draft, and the line that says where the
    /// draft stands (§13.4); nil for no line. `DraftView.of` runs once for each workspace drawn, with the index the
    /// screen already holds of it: a redraw for the ask's change alone (`model.draftAsk(of:)`, read here, so that
    /// `updateProperties` runs again when it changes) reads the line again, not the draft. Only `showDay` and a merge's
    /// draw call this: a keystroke draws nothing.
    private func showDraft(of page: Page?, in workspace: Workspace?) {
      // Not part of the words the line keeps while it is frozen: `Retry` follows the network at every draw.
      if factsModel.canRetry != model.canRetryDraft { factsModel.canRetry = model.canRetryDraft }
      guard let page, let workspace else {
        // Only a view read and now let go is forgotten: on another day, draw after draw, the placing's key decides.
        if draftViewOf != nil { dayGuests.viewChanged() }
        draftView = nil
        draftViewOf = nil
        factsModel.show(line: nil)
        updateStripHidden()
        return
      }
      readDraft(of: page, in: workspace)
      // While the list keeps the guests it was handed (his draft behind), the line keeps the words it said of them:
      // read from the new state, it could say nothing or `Preparing…` beside rows drawn with live buttons.
      if !keepsHandedGuests {
        let state = DraftLine.state(
          view: draftView, ask: model.draftAsk(of: page.id), offline: model.state.offline, at: model.now())
        // The suggestions handed (or held back from) the list, not `draftView`'s: the line and the rows agree.
        let shown = hold.held ? withheld.suggestionIDs.count : drawnSuggestions.count
        factsModel.show(line: DraftLine.of(state, shown: shown, held: hold.held))
      }
      updateStripHidden()
    }

    /// Works `draftView` out for `page` as `workspace` draws it, unless it already is for that page and workspace.
    private func readDraft(of page: Page, in workspace: Workspace) {
      guard draftViewOf.map({ $0.pageId.utf8.elementsEqual(page.id.utf8) && $0.workspace == workspace }) != true
      else { return }
      draftReads += 1
      draftView = DraftView.of(page: page, in: workspace, index: todoIndex(of: workspace))
      draftViewOf = (workspace, page.id)
      dayGuests.viewChanged()
    }

    /// The guests of the day's page `pageId`, as `workspace` draws it, placed on `document`: the words handed to the list
    /// in the same call, so the list's rows and their places are numbered alike. On any day page drawn, its events rows;
    /// on today's, before them, the suggestions and `N more open`, as the hold lets them through. `draftView` is worked
    /// out here when the list is handed today's page (before the line reads it), so the guests come from the same
    /// reading of the same workspace. Called only when a state is drawn or a page merged.
    private func composeGuests(on document: String, of pageId: String, in workspace: Workspace) -> DayGuests.Handed {
      guard let page = workspace.page(pageId), let day = page.date, day == date else { return .none }
      let events = DayGuests.EventSource(workspace: workspace, index: todoIndex(of: workspace), pageId: page.id, day: day)
      eventsIndex = events.index
      guard day == model.today else {
        // Another day: no draft, no hold, no `N more open`; the events alone.
        let placed = dayGuests.place(on: document, view: nil, events: events, today: model.today)
        return dayGuests.compose(placed, view: nil, preparing: false, answer: .everything).handed
      }
      readDraft(of: page, in: workspace)
      let placed = dayGuests.place(on: document, view: draftView, events: events, today: model.today)
      // Read before the hold decides, so the model's clock is read in the order it was before `DayGuests`.
      let preparing =
        DraftLine.state(
          view: draftView, ask: model.draftAsk(of: page.id), offline: model.state.offline, at: model.now())
        == .preparing
      // The one place the hold is decided, when a state is drawn (never on a key), so the line (which counts
      // `withheld` while held, `drawnSuggestions` otherwise) and the rows cannot disagree.
      let (answer, began) = hold.draw(
        ready: draftView?.suggestions.isEmpty == false, placesSuggestions: placed.placesSuggestions,
        moreOpenOnScreen: handed.guests.contains { $0.id.utf8.elementsEqual(DayGuests.moreOpenID.utf8) },
        visit: SuggestionHold.Visit(day: model.today, owner: model.state.owner), now: model.now())
      holdChanged()
      if began { waitOutTheHold() }
      let composed = dayGuests.compose(placed, view: draftView, preparing: preparing, answer: answer)
      withheld = composed.withheld
      return composed.handed
    }

    /// The events rows of a later day without a page (§16.8), placed on the empty page's words: every event of the day,
    /// none of them "here" (no page), led by the `Events` label. No draft, no hold. Called only when a state is drawn.
    private func composeLaterDayGuests(on day: LocalDate, in workspace: Workspace) -> DayGuests.Handed {
      let events = DayGuests.EventSource(workspace: workspace, index: todoIndex(of: workspace), pageId: nil, day: day)
      eventsIndex = events.index
      let placed = dayGuests.place(on: "[]", view: nil, events: events, today: model.today)
      return dayGuests.compose(placed, view: nil, preparing: false, answer: .everything).handed
    }

    // MARK: N more open (§13.5)

    /// A guest's tap or button: the fold's tap, a row's `plus`, a suggestion's, or an events row's tap.
    private func guestTapped(_ guestID: String, _ actionID: String) {
      switch dayGuests.meaning(of: guestID, actionID, in: handed) {
      case .apply(let itemId): suggestionTapped(itemId, .apply)
      case .skip(let itemId): suggestionTapped(itemId, .skip)
      case .moveTo(let itemId, let day, let madeFor): moveSuggestion(itemId, to: day, madeFor: madeFor)
      case .pickDay(let itemId, let madeFor): presentSuggestionCalendar(for: itemId, madeFor: madeFor)
      case .toggleFold: toggleMoreOpen()
      case .add(let taskId): addOpen(taskId)
      case .openEvent(let eventId): openEvent(eventId)
      case .nothing: break
      }
    }

    /// The fold's tap: open or folded, the guests handed alone, from what it was drawn with (no read of the draft).
    private func toggleMoreOpen() {
      guard let toggled = dayGuests.toggleFold(in: handed) else { return }
      handGuests(toggled)
    }

    // MARK: An events row's line (§14.7)

    /// An events row's tap (`DayGuests.Meaning.openEvent`), also from tests: the event read again by its id
    /// (`index.target(ofEvent:)`, nil for an id the index has no event of) from the index the rows were last composed
    /// with. None, or
    /// not `opensADay`: `Couldn't find that line`. His composition committed and the keyboard put away, then on this
    /// day's page the line scrolled a third of the way down and tinted (`Couldn't find that line` when the list does not
    /// draw it); another day shown in place (`open`), the jump pending for the `showDay` that draws it. Nothing while an
    /// action is out; while a merge is handed over, pending for the next draw of this day.
    func openEvent(_ eventId: String) {
      // A guest is held while an action is out and takes no press: this is a call made meanwhile.
      guard !model.actionIsOut else { return }
      guard let index = eventsIndex, let target = index.target(ofEvent: eventId),
        target.opensADay, let day = target.day, let blockId = target.blockId
      else { return lineNotFound() }
      document.commitComposition()
      view.endEditing(true)
      pendingJump = (day, blockId)
      if day == date {
        takePendingJump()
      } else {
        open(day)
      }
    }

    /// A day row's `Blocked by` line, or an item of its menu (§18.3, D66): the blocker's line opened. Nothing, in
    /// silence, while a sheet is coming or anything is presented over the page; for a line on no day's page (a
    /// backstop: the cell no longer sends one, drawing such a line as words, D56, as on Tasks); or for a line the
    /// row no longer shows (Questions 16: read now, as `rowStillOffers` reads a row). Not a row action: on the page
    /// shown it opens whether or not an action is out; another day is not opened while one is, so its notice and
    /// `Undo` stay with the day they are of.
    private func lineRequested(rowID: String, line: Blocker.Line) {
      guard !sheetComing, presentedViewController == nil, let day = line.day,
        drawnFacts(ofRow: rowID)?.facts.blockers.contains(where: { $0.line == line }) == true
      else { return }
      guard day == date || !model.actionIsOut else { return }
      openLine(line.blockId, on: day)
    }

    /// A chip's day asked for from the page: another day opened as a blocker's line opens one (`openLine`), his
    /// composition committed and the keyboard put away first. Nothing for the day shown (Ruling 1), while an action is out,
    /// a sheet is coming or anything is presented (Ruling 5).
    func dateTapped(_ day: LocalDate) {
      guard !sheetComing, presentedViewController == nil, day != date, !model.actionIsOut else { return }
      document.commitComposition()
      view.endEditing(true)
      open(day == model.today ? nil : day)
    }

    /// A blocker's line, from a Tasks row (§17.7) or a day row's line (§18.3). What he composes is committed and the
    /// keyboard put away first. On the day drawn with the screen in its window (a day row's tap), the jump is taken at
    /// once and the page is not opened again. Otherwise that day shown, if it is not the day drawn, and the jump left for
    /// the first draw, which runs once the screen is in its window: the tab bar calls this while the screen is away, its
    /// list not laid out, and nothing draws it while it is away (measured: no `showDay` ran for a state published while
    /// Tasks showed, so `takePendingJump` needs no guard of its own). Set after `open`, which drops a jump of another
    /// day.
    func openLine(_ blockId: String, on day: LocalDate) {
      document.commitComposition()
      viewIfLoaded?.endEditing(true)
      // The screen's own flag, set when it appears and cleared when it has gone (the sheets' reader keeps it).
      let atOnce = day == date && sheetReader.inWindow
      if day != date { open(day == model.today ? nil : day) }
      pendingJump = (day, blockId)
      pendingJumpIsABlockersLine = true
      if atOnce {
        takePendingJump()
      } else {
        setNeedsUpdateProperties()
      }
    }

    /// The jump, taken at the first draw at which no merge is being handed over, and no longer kept: on its day's live
    /// page, unless a line took the keyboard since the tap (he went on doing something else), the line a third of the
    /// way down and tinted, or `Couldn't find that line`; at any other draw (another day, no live page) dropped. A
    /// blocker's line whose day has no live page by then (it went to Trash since the reading the tap was made from)
    /// says `Couldn't find that line` too (§17.7).
    private func takePendingJump() {
      guard let jump = pendingJump, !merging else { return }
      let owner = pendingJumpOwner
      let isABlockersLine = pendingJumpIsABlockersLine
      pendingJump = nil
      guard owner == model.state.owner, jump.day == date else { return }
      guard case .page? = content else {
        if isABlockersLine { lineNotFound() }
        return
      }
      guard !document.lineHasKeyboard else { return }
      if document.scroll(toRow: jump.blockId, animated: false, position: .thirdDown) {
        document.tint(row: jump.blockId)
      } else {
        lineNotFound()
      }
    }

    private func lineNotFound() {
      screenNotice.show(Notice(text: "Couldn't find that line", kind: .notFound, undoing: nil), offering: nil)
      noticeOf = nil
    }

    /// `plus`: plans the to-do for today, sent and waited for as the strip's `Bring back` is, with today's page not
    /// overtaken. Nothing is drawn ahead: the to-do comes onto the page with the state holding the answer.
    private func addOpen(_ taskId: String) {
      let today = model.today
      guard !model.actionIsOut, presentedViewController == nil, date == today, case .page(let page)? = content,
        let owner = model.state.owner,
        handed.guests.contains(where: { $0.id.utf8.elementsEqual(DayGuests.moreOpenRowID(taskId).utf8) })
      else { return }
      // Once his words are handed over, the draft, as the screen draws it now, still lists the to-do open.
      sendPlan(
        taskId, on: today, today: today, owner: owner, notOvertaking: page.id, from: .moreOpen(taskId: taskId),
        saying: DraftMoreOpen.added
      ) { $0.stillListsOpen(taskId, today: today) }
    }

    // MARK: The hold (§13.6)

    /// The seconds still to wait since his last key; none (zero or less) once `holdAfterTyping` have passed.
    private func holdLeft() -> TimeInterval {
      hold.left(now: model.now())
    }

    /// Sleeps for what is left of the 3 seconds, again for what is left while a key came meanwhile, then releases.
    private func waitOutTheHold() {
      holdWait?.cancel()
      let sleep = holdSleep
      holdWait = Task { [weak self] in
        var left = self?.holdLeft() ?? 0
        while left > 0 {
          let milliseconds = Int((left * 1000).rounded(.up))
          do { try await sleep(.milliseconds(milliseconds)) } catch { return }
          guard let self, !Task.isCancelled else { return }
          left = holdLeft()
        }
        self?.releaseHold()
      }
    }

    /// `Show`, or the 3 seconds passed: the guests are handed alone, kept where the typed line is by the editor. While
    /// the list keeps what it was handed (his draft behind, the merge waiting), or while a merge is in flight (its
    /// hand-over not answered, a draw now finds the draft still behind and keeps what was handed), nothing could be
    /// drawn now: the hold, and the line that says so, stay until the next draw through `composeGuests(on:of:in:)`
    /// ends them.
    private func releaseHold() {
      let drawNow = hold.release(listCanDrawNow: !(keepsHandedGuests || merging))
      holdChanged()
      if drawNow { showDay() }
    }

    /// After every call on `hold` that can end it (`draw`, `release`, `visitEnded`): once nothing is held, nothing is
    /// withheld and nothing waits. `typed`, `left` (through `holdLeft`, in the wait's own loop) and `cameBack` cannot
    /// change `held`, and are not followed by it.
    private func holdChanged() {
      guard !hold.held else { return }
      withheld = .none
      holdWait?.cancel()
      holdWait = nil
    }

    /// The guests alone, when the page's words stay: handed only when they changed.
    private func handGuests(_ guests: DayGuests.Handed) {
      guard guests != handed else { return }
      handed = guests
      document.setGuestRows(guests.guests)
    }

    /// The strip takes no room when it has nothing at all to show; showing or hiding it changes its height.
    private func updateStripHidden() {
      let hidden = factsModel.isEmpty
      guard factsView.isHidden != hidden else { return }
      factsView.isHidden = hidden
      stripHeightChanged()
    }

    /// The list lays its header out again on the run loop's next turn, once for all the strip's changes until then:
    /// never inside its own layout pass or a snapshot's apply.
    private func stripHeightChanged() {
      headerLayoutPending = true
      NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(layOutHeader), object: nil)
      perform(#selector(layOutHeader), with: nil, afterDelay: 0, inModes: [.common])
    }

    /// A header layout was asked for and has not run.
    private var headerLayoutPending = false

    @objc private func layOutHeader() {
      headerLayoutPending = false
      headerLayouts += 1
      document.headerDidChange()
      emptyBackground.setNeedsLayout()
    }

    /// What the list reads of `workspace` for `document`, at the model's today. The index is built again only for
    /// another workspace than the one read last.
    private func reading(_ document: String, on pageDate: LocalDate?, in workspace: Workspace) -> ListReading {
      ListReading(of: document, pageDate: pageDate, in: workspace, index: todoIndex(of: workspace), today: model.today)
    }

    /// The index of `workspace`, built again only for another workspace than the last two read.
    ///
    /// The only builder of a state's index, for the screen and its list: the list is handed it with the workspace it is
    /// of, and a skip's ticket is read with it. A tap's own check may build one more and let it go
    /// (`indexForATap(of:)`).
    private func todoIndex(of workspace: Workspace) -> TodoIndex {
      if let cached = readingIndexes.first(where: { $0.workspace == workspace }) { return cached.index }
      // The newest index lends the drafts whose pages did not change (a year of drafts would cost a state about
      // 100 ms to parse again); one built under another account lends nothing.
      let owner = model.state.owner
      let index = TodoIndex(workspace, reusing: owner == indexesOwner ? readingIndexes.first?.index : nil)
      indexesOwner = owner
      indexesBuilt += 1
      // Two: a state's drawn workspace is compared with the one the list holds, and each is read again next time. The
      // list's is the one kept beside the new one, not merely the newer of the two before: a state drawn with his words
      // ahead of it builds an index the list never takes, and the next state would otherwise build the list's again.
      let kept = readingIndexes.first { $0.workspace == listWorkspace } ?? readingIndexes.first
      readingIndexes = [(workspace, index)] + (kept.map { [$0] } ?? [])
      return index
    }

    /// Every page replace hands the list, so tests can tell a replace that happened from one that did not. `guests` go
    /// in the same call, placed on `page`: a suggestion leaves in the update that brings its row.
    private func replaceList(with page: String, in workspace: Workspace, guests: DayGuests.Handed) {
      replacedDocuments.append(page)
      document.replace(document: page, in: workspace, index: todoIndex(of: workspace), guests: guests.guests)
      handed = guests
      if let ids = openPage?.singleDeleteIds, !ids.isEmpty {
        openPage?.singleDeleteIds = DraftMerging.rowsStillRemoved(ids, from: page)
      }
    }

    private func closePage() {
      guard let openPage else { return }
      model.closed(openPage.id)
      self.openPage = nil
      listWorkspace = nil
      saysMerged = false
      mergeAfterComposition = false
    }

    /// The list's report of a change he made. Not a place to read `document.document`: the list hands it over.
    private func wrote(_ document: String, _ singleDeleteIds: [String]) {
      guard let openPage else { return }
      // Anything he changes after a move is newer than it: its `Undo` would put the page back over his change. A
      // move's own report comes before its `onMoved`, so this withdraws only an earlier move's.
      if let move = moveOf, screenNotice.offer?.operationId == move.operationId {
        notice.withdrawUndo()
        screenNotice.forget()
      }
      // Whatever he changed, a move's pages are no longer the page's: its own report comes before `moved`, and a
      // move's offer already forgotten can never be taken.
      moveOf = nil
      self.openPage?.singleDeleteIds = singleDeleteIds
      if let owner = openPage.owner {
        model.wrote(
          pageId: openPage.id, document: document, singleDeleteIds: singleDeleteIds,
          startedFrom: openPage.startedFrom, owner: owner)
      }
      if saysMerged {
        saysMerged = false
        setNeedsUpdateProperties()
      }
    }

    /// When the engine says the open page's draft is behind the server's page, the page as it is on screen is merged
    /// with the server's and replaces it, without asking (`native-phase-1.md` §10.6), and the result is handed to the
    /// engine as the draft on the server's page. Never while he composes: the merge waits for the composition to
    /// end. After a merge the engine refused (the page moved again meanwhile, or the draft went), the state decides:
    /// behind again, and the page is merged again (merging twice is safe, the merge settles); or the page is the
    /// server's, and the list takes it.
    private func mergeIfBehind() {
      guard let open = openPage, !merging, let owner = open.owner, model.state.owner == owner,
        model.state.drafts.contains(where: { $0.id.utf8.elementsEqual(open.id.utf8) && $0.state == .behind })
      else { return }
      guard !document.isComposing else {
        mergeAfterComposition = true
        return
      }
      merging = true
      let pageId = open.id
      // The merge is of the words he typed under this account: the engine takes it under this account only.
      Task { [weak self, model] in
        let pair = await model.merging(pageId)
        guard let self else { return }
        // From here to the hand-over nothing suspends: the words merged are the words on screen, and no keystroke
        // can come between.
        guard let pair, self.openPage?.id.utf8.elementsEqual(pageId.utf8) == true, self.openPage?.owner == owner,
          self.model.state.owner == owner, !self.document.isComposing, let mine = self.document.document,
          let workspace = self.model.workspace
        else {
          // Not behind any more (the state saying so is on its way), or another page, or another account's copy (the
          // pair may be that account's, the words on screen are not); or he began composing. A state
          // passed over as ahead meanwhile is drawn now, and a behind draft of the day now open is merged.
          self.merging = false
          if self.document.isComposing { self.mergeAfterComposition = true }
          self.setNeedsUpdateProperties()
          return
        }
        let merged = DraftMerging.merged(base: pair.baseDocument, mine: mine, theirs: pair.theirs)
        let drawn = workspace.drawing(draft: merged.document, of: pageId)
        // The suggestions are placed again on the merged page, and handed with it.
        self.replaceList(
          with: merged.document, in: drawn,
          guests: self.composeGuests(on: merged.document, of: pageId, in: drawn))
        // The line follows the merged workspace on today's page, also when a draft came or went with it.
        self.keepsHandedGuests = false
        if self.date == self.model.today, let page = drawn.page(pageId), page.date == self.model.today {
          self.showDraft(of: page, in: drawn)
        }
        self.listWorkspace = drawn
        self.openPage?.startedFrom = merged.document
        if merged.bothChanged {
          self.saysMerged = true
          self.setNeedsUpdateProperties()
        }
        _ = await self.model.rebase(
          pageId: pageId, baseDocument: pair.theirs, document: merged.document,
          singleDeleteIds: self.openPage?.singleDeleteIds ?? [], owner: owner
        ).value
        self.merging = false
        // Refused, the state says behind again (and this merges again) or says the page is the server's.
        self.setNeedsUpdateProperties()
      }
    }

    /// The list says when a composition ends, also one that ends with nothing typed (which reports no change of its
    /// words) and one ended by losing the keyboard; what he committed has been reported by then. A merge that waited
    /// for it is made now.
    private func compositionEnded() {
      guard mergeAfterComposition else { return }
      mergeAfterComposition = false
      mergeIfBehind()
    }

    /// Draws the tap before returning, so the circle changes in the frame it is tapped.
    private func tick(_ taskId: String) {
      guard model.tick(taskId: taskId) else { return }
      tickFeedback.impactOccurred()
      showDay()
    }

    // MARK: A row's actions

    /// The list's report of a row's action (`native-phase-1.md` §11.3, §11.4). Nothing while another is out.
    private func rowRequested(_ request: RowRequest) {
      // Nor while a sheet, the calendar or an alert is up: another could not be presented over it; nor while a sheet
      // is coming.
      guard !model.actionIsOut, !sheetComing, presentedViewController == nil else { return }
      switch request.kind {
      case .more: presentMore(request)
      case .action(.pickDate): presentDatePicker(for: request)
      case .action(let action) where Self.opensASheet(action): openSheet(action, for: request)
      case .action(let action): run(action, on: request)
      }
    }

    /// `Repeat…` and `Blocked by…`: no command, a sheet.
    private static func opensASheet(_ action: RowAction) -> Bool { action == .editRepeat || action == .pickBlockers }

    /// The rest of the row's actions, in the web's order, as the system's action sheet: a popover from the row on a
    /// wide screen.
    private func presentMore(_ request: RowRequest) {
      let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
      for item in request.menu.more {
        sheet.addAction(
          UIAlertAction(title: item.title, style: item.destructive ? .destructive : .default) { [weak self] _ in
            // The sheet keeps the items it was made with; the row may have changed while it was open.
            guard let self, !self.sheetComing, self.rowStillOffers(item.action, for: request) else { return }
            if item.action == .pickDate {
              self.presentDatePicker(for: request)
            } else if Self.opensASheet(item.action) {
              self.openSheet(item.action, for: request)
            } else {
              self.run(item.action, on: request)
            }
          })
      }
      sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
      anchor(sheet.popoverPresentationController, to: request.rowID)
      present(sheet, animated: true)
    }

    /// `Pick date…`: the system's calendar, nothing selected, no day before today; a day picked closes it and moves
    /// the to-do there. A popover from the row on a wide screen, a sheet on the phone.
    private func presentDatePicker(for request: RowRequest) {
      let rowAnchor: DayCalendar.Anchor =
        list.map { list in
          .view(
            list,
            document.sourceRect(ofRow: request.rowID)
              ?? CGRect(x: list.bounds.midX, y: list.bounds.midY, width: 0, height: 0))
        } ?? .view(view, .zero)
      let picker = DayCalendar.picker(
        selected: nil, notBefore: model.today, in: model.workspace,
        contentSize: traitCollection.preferredContentSizeCategory, anchor: rowAnchor
      ) { [weak self] day in
        guard let self else { return }
        self.dismiss(animated: true)
        // The calendar can stay open for as long as he likes: the row, its to-do and today are read again.
        guard self.rowStillOffers(.pickDate, for: request), !(day < self.model.today) else { return }
        self.run(.move(day), on: request, offeredAs: .pickDate)
      }
      present(picker, animated: true)
    }

    // MARK: A row's sheets (§18.6, §18.7)

    /// `Repeat…` or `Blocked by…` (D63): what he composes committed and the keyboard put away at once, before any wait
    /// (D64: the sheet then has the screen, and the caret is not put back when it goes); then, once his words are
    /// handed over (a state of the app's own draws them), the sheet presented for the row's to-do when the row still
    /// offers the action, the drawn workspace (`model.workspace`) holds the to-do and the page shown and the account
    /// are those of the tap; else nothing, in silence.
    /// Meanwhile `sheetComing` holds every other row request.
    private func openSheet(_ action: RowAction, for request: RowRequest) {
      guard !sheetComing, !model.actionIsOut, let open = openPage, let owner = open.owner,
        model.state.owner?.utf8.elementsEqual(owner.utf8) == true, case .page(let page)? = content,
        let pageDate = page.date
      else { return }
      document.commitComposition()
      view.endEditing(true)
      sheetComing = true
      Task { [weak self, model] in
        let handedOver = await model.handOverHisWords(owner: owner)
        guard let self else { return }
        // A to-do typed a moment ago is in a state of the app's own by now (its save goes to the server ahead of the
        // sheet's first change, which names the page), or the sheet does not open.
        let stillHis =
          handedOver && openPage?.id.utf8.elementsEqual(open.id.utf8) == true
          && openPage?.owner?.utf8.elementsEqual(owner.utf8) == true
          && model.state.owner?.utf8.elementsEqual(owner.utf8) == true
          // No test reaches this: once handed over, the state holds his words and `model.workspace` draws them, so a
          // to-do the drawn workspace makes of a row is in it too (editing ended before the wait, so the editor's
          // document is the one handed over). Kept so that a sheet never opens for a to-do the model does not hold,
          // should the two ever differ.
          && model.workspace?.task(request.taskId) != nil
        // The workspace the row's facts are read from, its index kept for the draw that follows.
        let drawn = stillHis ? drawingThatOffers(action, for: request, afterHandOver: true) : nil
        sheetComing = false
        guard let drawn else { return }
        presentSheet(
          action,
          for: SheetRow(rowID: request.rowID, taskId: request.taskId, pageId: open.id, pageDate: pageDate, owner: owner),
          in: drawn)
      }
    }

    /// The editor, filled at once from the screen's index of `drawn`, the workspace the row's facts were just read
    /// from (its index already held: nothing is built here; the value is one to-do's, cheap), nothing awaited; or the
    /// picker, empty until its first reading (R3). Each from the row, a popover at regular width and a sheet at compact
    /// width. `sheetRow` is `row` only once a present succeeded.
    private func presentSheet(_ action: RowAction, for row: SheetRow, in drawn: Workspace) {
      let index = todoIndex(of: drawn)
      let rowID = row.rowID
      let anchor = RowSheets.Anchor(view: list ?? view) { [weak self] in
        guard let self, let list else { return .zero }
        return document.sourceRect(ofRow: rowID) ?? CGRect(x: list.bounds.midX, y: list.bounds.midY, width: 0, height: 0)
      }
      let presented: Bool
      switch action {
      case .editRepeat:
        guard
          let value = RepeatEditor.Value.of(
            taskId: row.taskId, index: index, today: model.today, weekStartsOnMonday: drawn.weekStartsOnMonday)
        else { return }
        presented = sheets.presentRepeatEditor(
          taskId: row.taskId, owner: row.owner, value: value, shownAt: model.state.published, awaiting: nil,
          anchor: anchor)
      case .pickBlockers:
        guard let task = index.task(row.taskId) else { return }
        // Blank after JavaScript's trim exactly when its search key is empty: the reading's own `Untitled` rule.
        let subtitle = BlockerPicker.key(task.title).isEmpty ? BlockerPicker.untitled : task.title
        presented = sheets.presentBlockerPicker(
          taskId: row.taskId, owner: row.owner, subtitle: subtitle, anchor: anchor)
      default:
        return
      }
      // Nothing reads it while the sheet presents: its first ask reads the sheet, and no send starts before it is up.
      if presented { sheetRow = row }
    }

    /// What `RowSheets` asks of the day screen (Questions 11): each send begun as the row's action (dimmed, every
    /// row's actions held, `Undo` withdrawn) and ended with its answer, naming the page of the row the sheet was opened
    /// from (D65: the page shown then); its notice said on that page under that account only, as `run`'s. What a send
    /// names and its notice is of is that row (`sheetRow`): set only by a present that succeeded, and no sheet is
    /// presented while an action is out, so it cannot change while a send is out.
    private func sheetSite() -> RowSheets.Site {
      RowSheets.Site(
        host: { [weak self] in self },
        inWindow: { [weak self] in self?.sheetReader.inWindow ?? false },
        // The sheet's own row's page, not the one shown when the send goes: `Done` sends once its sheet has gone.
        pageId: { [weak self] taskId in
          guard let row = self?.sheetRow, row.taskId.utf8.elementsEqual(taskId.utf8) else { return nil }
          return row.pageId
        },
        began: { [weak self] taskId in
          guard let self, !model.actionIsOut, let row = sheetRow, row.taskId.utf8.elementsEqual(taskId.utf8) else {
            return false
          }
          actionOut = .row(row.rowID)
          // The command about to go takes the server's slot: an Undo of the action before would be refused.
          notice.withdrawUndo()
          noticeOf = nil
          return true
        },
        ended: { [weak self] in self?.actionOut = nil },
        answered: { [weak self] changed, sent in
          guard let self, let row = sheetRow, let pageId = sent.pageId,
            openPage?.id.utf8.elementsEqual(pageId.utf8) == true,
            openPage?.owner?.utf8.elementsEqual(sent.owner.utf8) == true,
            model.state.owner?.utf8.elementsEqual(sent.owner.utf8) == true
          else { return }
          say(changed.acted, of: .row(row.rowID), pageId: pageId, date: row.pageDate, owner: sent.owner)
        },
        sayNotDone: { [weak self] in self?.notDone() },
        sheetChanged: { [weak self] in self?.sheetChanged() })
    }

    /// A sheet up while another account, or no page, or another page is drawn than it was opened under (compared by
    /// code units): dismissed, nothing sent, and the reader's asks reset (§18.6). Signing out, the account changing,
    /// midnight moving the page shown and the page going all come here.
    func dismissSheetsIfAway() {
      guard sheets.sheet != nil, let row = sheetRow else { return }
      let sameOwner = model.state.owner?.utf8.elementsEqual(row.owner.utf8) == true
      let samePage = openPage?.id.utf8.elementsEqual(row.pageId.utf8) == true
      guard !(sameOwner && samePage) else { return }
      // Its `sheetChanged` makes the reader forget what it read.
      sheets.dismissAll()
      sheetReader.accountChanged()
    }

    /// Whether the row of `request` is still on the page with the same to-do, and its menu, read now from the
    /// workspace as the list draws it, still offers `action`: as the list checks a request from a menu left open. The
    /// row is the block of the same id holding the same to-do, whatever its words now: his typing in it changes
    /// neither, and a merge keeps the ids of the rows it keeps.
    ///
    /// `afterHandOver`: asked once his words are handed over, when the workspace checked is the one the state that just
    /// arrived is drawn with next; its index is kept for that draw rather than built twice.
    private func rowStillOffers(_ action: RowAction, for request: RowRequest, afterHandOver: Bool = false) -> Bool {
      drawingThatOffers(action, for: request, afterHandOver: afterHandOver) != nil
    }

    /// `rowStillOffers`, handing back the workspace drawn that the row's facts were read from when it offers `action`
    /// (with `afterHandOver`, its index is the one kept).
    private func drawingThatOffers(_ action: RowAction, for request: RowRequest, afterHandOver: Bool) -> Workspace? {
      guard
        let row = drawnFacts(ofRow: request.rowID, holding: request.taskId, afterHandOver: afterHandOver),
        // `planForToday` can be true with no menu only on a page that is not a day's (an open reference row there),
        // where no action is run (`run` needs the page's day) and the list reports none (it checks the menu first).
        let menu = row.facts.menu
      else { return nil }
      let drawn = row.drawn
      // As the list checks a request: the reference row's button while the row shows it, any other action while the
      // menu or the swipe holds it.
      if action == .planForTodayButton { return row.facts.planForToday ? drawn : nil }
      let offers =
        menu.groups.contains { $0.items.contains { $0.action == action } }
        || menu.swipe.contains { $0.action == action }
      return offers ? drawn : nil
    }

    /// The facts of the row `rowID` on the page shown, read now from the workspace as the list draws it (his words in),
    /// and that workspace; nil when the row is gone, holds another to-do than `taskId` (when given), or has no facts.
    private func drawnFacts(ofRow rowID: String, holding taskId: String? = nil, afterHandOver: Bool = false)
      -> (facts: RowFacts, drawn: Workspace)?
    {
      guard let mine = document.document, let open = openPage, case .page(let page)? = content,
        let block = Self.block(rowID, in: mine), let workspace = model.workspace
      else { return nil }
      if let taskId, block.props["taskId"]?.stringValue?.utf8.elementsEqual(taskId.utf8) != true { return nil }
      let drawn = workspace.drawing(draft: mine, of: open.id)
      guard
        let facts = RowFacts.of(
          row: block, pageDate: page.date, in: drawn, index: checkIndex(of: drawn, afterHandOver: afterHandOver),
          today: model.today)
      else { return nil }
      return (facts, drawn)
    }

    /// Once his words are handed over, the index of the state drawn next (kept for that draw); before, a tap's.
    private func checkIndex(of workspace: Workspace, afterHandOver: Bool) -> TodoIndex {
      afterHandOver ? todoIndex(of: workspace) : indexForATap(of: workspace)
    }

    /// The index a tap's check reads `workspace` with: the one kept, when it is of that workspace; otherwise one built
    /// here and let go. A workspace with words typed since the last state is in no cache, and keeping its index would
    /// evict the list's, so that the next state built two. One built here is counted in `indexesBuilt` too.
    private func indexForATap(of workspace: Workspace) -> TodoIndex {
      if let kept = readingIndexes.first(where: { $0.workspace == workspace }) { return kept.index }
      indexesBuilt += 1
      return TodoIndex(workspace)
    }

    private func anchor(_ popover: UIPopoverPresentationController?, to rowID: String) {
      guard let popover, let list else { return }
      popover.sourceView = list
      popover.sourceRect = document.sourceRect(ofRow: rowID) ?? CGRect(x: list.bounds.midX, y: list.bounds.midY, width: 0, height: 0)
    }

    /// §11.4: what he composes is committed, the row is dimmed while the command is out, and the notice says what
    /// happened; `Undo` only while the server would take it. `offered` is the item of the row's menu he chose when it
    /// is not `action` itself (`Pick date…`, for a day picked).
    private func run(_ action: RowAction, on request: RowRequest, offeredAs offered: RowAction? = nil) {
      guard !model.actionIsOut, let open = openPage, let owner = open.owner,
        case .page(let page)? = content, let pageDate = page.date
      else { return }
      document.commitComposition()
      let origin = ActionOrigin.row(request.rowID)
      actionOut = origin
      // The command about to go takes the server's slot: an Undo of the action before would be refused.
      notice.withdrawUndo()
      noticeOf = nil
      // What he chose was offered in this today's terms (`Bring to today`, a day of the menu), and the command is
      // built on it.
      let today = model.today
      Task { [weak self, model] in
        let acted = await model.act(
          action, taskId: request.taskId, pageId: open.id, pageDate: pageDate, owner: owner
        ) { [weak self] in
          // Read once his words are handed over: today has not moved on, the page he tapped on is still shown under
          // that account, and its row, as drawn now, still offers what he chose.
          guard let self else { return false }
          return self.model.today == today && self.openPage?.id == open.id && self.openPage?.owner == owner
            && self.rowStillOffers(offered ?? action, for: request, afterHandOver: true)
        }
        guard let self else { return }
        self.actionOut = nil
        // Said only on the page it was made on, under the account it was made under: he may have gone to another
        // day meanwhile, or the copy shown may be another account's.
        guard self.openPage?.id == open.id, self.openPage?.owner == owner, model.state.owner == owner else { return }
        self.say(acted, of: origin, pageId: open.id, date: pageDate, owner: owner)
      }
    }

    /// The notice of an action's answer, on the screen it was made on; `Undo` only while the server would take it.
    private func say(_ acted: RowActed, of origin: ActionOrigin, pageId: String?, date: LocalDate, owner: String) {
      if let offer = screenNotice.say(acted) {
        noticeOf = Acted(origin: origin, pageId: pageId, date: date, owner: owner, undo: .server(offer.operationId))
      }
    }

    /// The notice of a draft's decision (§13.8): an apply's `Undo` while the server would take it, as a row action's;
    /// a skip's always, for its 10 seconds.
    private func say(_ acted: DraftActed, of origin: ActionOrigin, pageId: String, date: LocalDate, owner: String) {
      switch acted {
      case .applied(let text, let operationId):
        say(.done(text: text, operationId: operationId), of: origin, pageId: pageId, date: date, owner: owner)
      case .skipped(let text, let ticket):
        showSkipped(Skip(text: text, ticket: ticket, origin: origin, pageId: pageId, date: date, owner: owner))
      case .refused(let text):
        screenNotice.show(Notice(text: text, kind: .failed, undoing: nil), offering: nil)
      case .notDone:
        say(RowActed.notDone, of: origin, pageId: pageId, date: date, owner: owner)
      }
    }

    /// A line (or a section) dropped in a new place (D73): `Moved '…'`, with an `Undo` of the screen's own that takes
    /// no server slot, only for a page this account edits (as `wrote` saves).
    private func moved(_ label: String, _ before: String, _ after: String) {
      guard let open = openPage, let owner = open.owner else { return }
      let operationId = "move-\(UUID().uuidString.lowercased())"
      noticeOf = nil
      screenNotice.show(
        Notice(text: label, kind: .done, undoing: operationId),
        offering: ScreenNotice.Offer(operationId: operationId, usesSlot: false))
      moveOf = MovedLines(operationId: operationId, pageId: open.id, owner: owner, before: before, after: after)
    }

    /// A move's `Undo`: the page put back, drawn and saved, while it is still byte for byte the one the move made;
    /// otherwise nothing is put back and the notice says so.
    private func undoMove(_ move: MovedLines) {
      moveOf = nil
      // His composed words are the page's first: a page still the move's after their commit is the move's indeed.
      guard screenNotice.take(move.operationId, committing: document.commitComposition) else { return }
      guard let open = openPage, open.id.utf8.elementsEqual(move.pageId.utf8),
        open.owner?.utf8.elementsEqual(move.owner.utf8) == true
      else { return }
      if document.restoreMove(to: move.before, ifStill: move.after) {
        screenNotice.dismiss()
      } else {
        screenNotice.said(Notice(text: DraftNotice.cantUndo, kind: .failed, undoing: nil))
      }
    }

    /// `Undo` runs like an action: its row is dimmed while it is out, when it is still on the page.
    private func undo(_ operationId: String) {
      if let move = moveOf, move.operationId == operationId {
        undoMove(move)
        return
      }
      guard !model.actionIsOut, let acted = noticeOf, acted.operationId == operationId else { return }
      // What he composes is committed first: his words would take the server's slot before the Undo reached it, so
      // once they are reported the Undo is not offered and nothing is sent. A skip's reopen does not use the slot, so
      // its offer is taken unread.
      let taken = screenNotice.take(operationId, committing: document.commitComposition)
      noticeOf = nil
      guard taken else { return }
      // A draft's refused undo or reopen says the web's words for it; a row's and the strip's keep slice 1c's.
      let refused: String =
        switch acted.origin {
        case .row, .strip: RowNotice.cantUndo
        case .suggestion, .draftLine, .moreOpen, .notice: DraftNotice.cantUndo
        }
      let send: () async -> Notice
      switch acted.undo {
      case .server(let undone), .snooze(let undone, _):
        send = { [model] in await model.undo(undone, pageId: acted.pageId, owner: acted.owner, refused: refused) }
      case .reopen(let ticket):
        // A decision always names its page.
        guard let pageId = acted.pageId else { return }
        send = { [model] in await model.reopen(ticket, pageId: pageId, owner: acted.owner) }
      }
      actionOut = acted.origin
      // It dims again only what is there to dim: the row on the page, the to-do in the strip's list. A decision's
      // suggestion left with its answer.
      switch acted.origin {
      case .row(let rowID):
        if document.document.flatMap({ Self.block(rowID, in: $0) }) == nil { document.actingRow = nil }
      case .strip(let taskId):
        if !factsModel.facts.lists(taskId) { factsModel.acting = nil }
      case .suggestion(let itemId):
        if draftView?.suggestions.contains(where: { $0.id.utf8.elementsEqual(itemId.utf8) }) != true {
          document.actingRow = nil
        }
      case .moreOpen(let taskId):
        // Added, its to-do left the list for the page.
        if !handed.guests.contains(where: { $0.id.utf8.elementsEqual(DayGuests.moreOpenRowID(taskId).utf8) }) {
          document.actingRow = nil
        }
      case .draftLine, .notice:
        break
      }
      Task { [weak self, model] in
        let said = await send()
        guard let self else { return }
        self.actionOut = nil
        guard self.stillShows(acted), model.state.owner == acted.owner else { return }
        // A move undone: the skip it was chosen from stands again, and so does its notice (the web's `showSkipped`).
        if case .snooze(_, let back) = acted.undo, said.kind == .undone {
          self.showSkipped(back)
        } else {
          self.screenNotice.said(said)
        }
      }
    }

    /// Whether the screen still shows where `acted` was made: the row's page, or the today of the strip or the draft.
    private func stillShows(_ acted: Acted) -> Bool {
      switch acted.origin {
      case .row: openPage?.id == acted.pageId
      case .strip, .suggestion, .draftLine, .moreOpen, .notice: date == acted.date && date == model.today
      }
    }

    // MARK: The strip's actions

    /// `Bring back` (`day` nil: today) or a day of `Another day`. Nothing while something is presented: another could
    /// not be presented over it.
    private func stripRequested(_ taskId: String, on day: LocalDate?) {
      guard presentedViewController == nil else { return }
      plan(taskId, on: day ?? model.today)
    }

    /// `Pick date…` of a `Not today` row: the calendar a row's `Pick date…` opens (nothing selected, no day before
    /// today, today selectable), from the row's menu button; a sheet on the phone.
    private func presentStripDatePicker(for taskId: String) {
      guard !model.actionIsOut, presentedViewController == nil, date == model.today, isListedAside(taskId) else {
        return
      }
      let stripRect =
        factsModel.menuFrames[taskId]
        ?? CGRect(x: factsView.bounds.midX, y: factsView.bounds.midY, width: 0, height: 0)
      let picker = DayCalendar.picker(
        selected: nil, notBefore: model.today, in: model.workspace,
        contentSize: traitCollection.preferredContentSizeCategory, anchor: .view(factsView, stripRect)
      ) { [weak self] day in
        guard let self else { return }
        self.dismiss(animated: true)
        // The calendar can stay open for as long as he likes: `plan` reads the list and today again.
        self.plan(taskId, on: day)
      }
      present(picker, animated: true)
    }

    /// Whether `taskId` is a row of `Not today` as the facts are worked out now, from what the screen draws (as
    /// `showDay` works them out): a menu or a calendar opened earlier may hold a to-do brought back, ticked or deleted
    /// since.
    /// `afterHandOver` as `rowStillOffers`'.
    private func isListedAside(_ taskId: String, afterHandOver: Bool = false) -> Bool {
      guard let workspace = model.workspace else { return false }
      let today = model.today
      var drawn = workspace
      if case .page(let page) = DayContent.content(for: today, today: today, in: workspace), let open = openPage,
        open.id.utf8.elementsEqual(page.id.utf8), open.owner == model.state.owner, let mine = document.document
      {
        drawn = workspace.drawing(draft: mine, of: page.id)
      }
      let index = checkIndex(of: drawn, afterHandOver: afterHandOver)
      return DayFacts.of(day: today, in: drawn, index: index, today: today).lists(taskId)
    }

    /// §12.4: plans `taskId` on `day` from the strip, on today's screen only, sent and waited for as a row's action
    /// is; nothing when the to-do has left the list or `day` is before today, both as they are now.
    private func plan(_ taskId: String, on day: LocalDate) {
      let today = model.today
      guard !model.actionIsOut, date == today, !(day < today), let owner = model.state.owner,
        let workspace = model.workspace, isListedAside(taskId)
      else { return }
      // In Trash there is no page to wait for; while it is being made, nothing is sent.
      let pageId: String?
      switch DayContent.content(for: today, today: today, in: workspace) {
      case .page(let page): pageId = page.id
      case .askingForToday: return
      case .inTrash, .noPage, .notYet: pageId = nil
      }
      // Once his words are handed over, the to-do is still a row of `Not today` as the facts are worked out from what
      // the screen draws now.
      sendPlan(
        taskId, on: day, today: today, owner: owner, notOvertaking: pageId, from: .strip(taskId: taskId),
        saying: DayFacts.planNotice(date: day, today: today)
      ) { $0.isListedAside(taskId, afterHandOver: true) }
    }

    /// Plans `taskId` on `day`, sent and waited for as a row's action is, made on `today`'s screen under `owner`, with
    /// `pageId` not overtaken (nil: none to wait for): what he composes is committed, `origin` is the action out, and
    /// the notice says `text` (or that it was not done) while the screen still shows that today under that account.
    /// `still`, read once his words are handed over, says whether what he tapped is still there; the screen showing
    /// the today he tapped on is checked here.
    private func sendPlan(
      _ taskId: String, on day: LocalDate, today: LocalDate, owner: String, notOvertaking pageId: String?,
      from origin: ActionOrigin, saying text: String, still: @escaping @MainActor (DayViewController) -> Bool
    ) {
      document.commitComposition()
      actionOut = origin
      // The command about to go takes the server's slot: an Undo of the action before would be refused.
      notice.withdrawUndo()
      noticeOf = nil
      Task { [weak self, model] in
        let acted = await model.plan(
          taskId, on: day, notOvertaking: pageId, owner: owner, notice: text
        ) { [weak self] in
          guard let self else { return false }
          return self.date == today && self.model.today == today && still(self)
        }
        guard let self else { return }
        self.actionOut = nil
        // Said only while the screen shows the today it was made on, under the account it was made under.
        guard self.date == today, model.today == today, model.state.owner == owner else { return }
        self.say(acted, of: origin, pageId: pageId, date: today, owner: owner)
      }
    }

    // MARK: The draft's decisions

    /// A suggestion's two buttons (§13.8).
    enum SuggestionAction: Equatable { case apply, skip }

    /// A suggestion's `checkmark` (`apply`) or `xmark` (`skip`): `apply-draft` or `skip-draft` with its item, sent and
    /// waited for as a row's action is. Nothing unless the list was handed it, or while an action is out.
    func suggestionTapped(_ itemId: String, _ action: SuggestionAction) {
      // Nothing is decided while held: a stale tap from before the hold reaches nothing.
      guard !hold.held, drawnSuggestions.contains(where: { $0.utf8.elementsEqual(itemId.utf8) }) else { return }
      decide(action == .apply ? .apply : .skip, [itemId], from: .suggestion(itemId))
    }

    /// `Apply all` or `Dismiss`: every suggestion drawn, those the line counts.
    private func decideAll(_ decision: DraftDecision) {
      // The held line has neither `Apply all` nor `Dismiss`.
      let shown = drawnSuggestions
      guard !hold.held, !shown.isEmpty else { return }
      decide(decision, shown, from: .draftLine)
    }

    /// §13.8, on today's screen only: what he composes is committed, the screen holds the action (the line's and the
    /// strip's controls disabled, the rows' swipes and every suggestion's buttons held), and the notice says what
    /// came of it while the screen still shows that today under that account. Nothing is drawn ahead: a suggestion
    /// stays as it was until the state holding the answer arrives.
    private func decide(_ decision: DraftDecision, _ itemIds: [String], from origin: ActionOrigin) {
      let today = model.today
      guard !model.actionIsOut, presentedViewController == nil, date == today, case .page(let page)? = content,
        let pageDate = page.date, let owner = model.state.owner
      else { return }
      document.commitComposition()
      actionOut = origin
      // The command about to go takes the server's slot: an Undo of the action before would be refused, and a skip's
      // would be of a notice no longer shown.
      notice.withdrawUndo()
      noticeOf = nil
      Task { [weak self, model] in
        // The skip's ticket is read with this screen's index of the state holding the answer: the state drawn next is
        // that one, or a newer one whose index reuses it.
        let acted = await model.decide(
          decision, itemIds: itemIds, page: (page.id, pageDate), owner: owner,
          index: { [weak self] workspace in self?.todoIndex(of: workspace) ?? TodoIndex(workspace) }
        ) { [weak self] in
          self?.stillShown(itemIds, today: today) ?? []
        }
        guard let self else { return }
        self.actionOut = nil
        guard self.date == today, model.today == today, model.state.owner == owner else { return }
        self.say(acted, of: origin, pageId: page.id, date: today, owner: owner)
      }
    }

    // MARK: Move to (§14.5)

    /// The `Skipped` notice showing, while its Undo stands: derived from `noticeOf` and the notice, never stored, so no
    /// site that forgets `noticeOf` can leave a copy of it behind.
    private var skipShown: Skip? {
      guard let acted = noticeOf, case .reopen(let ticket) = acted.undo, let pageId = acted.pageId,
        let shown = notice.shown, shown.undoing?.utf8.elementsEqual(ticket.skippedBy.utf8) == true
      else { return nil }
      return Skip(
        text: shown.text, ticket: ticket, origin: acted.origin, pageId: pageId, date: acted.date, owner: acted.owner)
    }

    /// The `Skipped` notice of `skip`, for its 10 seconds: its `Undo` reopens, and with a to-do in its ticket it offers
    /// `Move to`, whose menu is made now, for today.
    private func showSkipped(_ skip: Skip) {
      let ticket = skip.ticket
      let choices =
        ticket.seen.isEmpty
        ? nil
        : Notice.Choices(
          title: DraftMove.moveTo,
          menu: DayMenu.draftMove(
            label: DraftMove.label(todos: ticket.seen.count, of: ticket.itemIds.count), today: model.today,
            on: skip.date))
      screenNotice.show(
        Notice(text: skip.text, kind: .skipped, undoing: ticket.skippedBy, choices: choices),
        offering: ScreenNotice.Offer(operationId: ticket.skippedBy, usesSlot: false))
      noticeOf = Acted(
        origin: skip.origin, pageId: skip.pageId, date: skip.date, owner: skip.owner, undo: .reopen(ticket))
    }

    /// The calendar opened from `Move to` was cancelled: the same notice again, while the screen still shows the day
    /// it was made on, as today, under the same account; at midnight it went with the day, and stays gone.
    private func showSkippedAgain(_ skip: Skip) {
      guard date == skip.date, skip.date == model.today, model.state.owner == skip.owner else { return }
      showSkipped(skip)
    }

    /// An item of the notice's menu, chosen while the notice of `operationId` shows it. The day the menu was made for is
    /// read from the item's id, so no menu needs to be kept.
    private func chose(_ item: DayMenu.Item, onNoticeOf operationId: String) {
      guard let skip = skipShown, skip.ticket.skippedBy.utf8.elementsEqual(operationId.utf8),
        let chosen = DayGuests.ActionID.choice(of: item.id)
      else { return }
      switch chosen.choice {
      case .day(let day):
        snooze(skip, to: day, madeFor: chosen.madeFor)
      case .pick:
        guard let madeFor = chosen.madeFor, madeFor == model.today else { return notDone() }
        guard !model.actionIsOut, presentedViewController == nil, let button = notice.choicesButton else { return }
        // Anchored in the notice view, which never leaves the window, at the button's place now: the button's own view
        // leaves when the notice's fade ends, and the calendar may still be open then. The notice is not paused: a day
        // picked is sent even when the notice has gone meanwhile (nothing else can start while the calendar is up); a
        // cancel shows it again.
        presentMoveCalendar(
          madeFor: madeFor, anchor: .view(notice, button.convert(button.bounds, to: notice)),
          pick: { [weak self] day in self?.snooze(skip, to: day, madeFor: madeFor) },
          cancel: { [weak self] in self?.showSkippedAgain(skip) })
      }
    }

    /// The calendar of a move from the draft (§14.4), from the notice's `Move to` or a suggestion's `Another day`:
    /// nothing selected, `DayMenu.firstPickable(madeFor:)` the first day, at `anchor`. A day picked runs `pick` once the
    /// calendar has closed (nothing is presented then, as a send requires); a cancel runs `cancel`. Either does nothing
    /// once the account shown when it opened has changed: that account's screen is not this one's to act on.
    private func presentMoveCalendar(
      madeFor: LocalDate, anchor: DayCalendar.Anchor, pick: @escaping (LocalDate) -> Void,
      cancel: (() -> Void)? = nil
    ) {
      let owner = model.state.owner
      let picker = DayCalendar.picker(
        selected: nil, notBefore: DayMenu.firstPickable(madeFor: madeFor), in: model.workspace,
        contentSize: traitCollection.preferredContentSizeCategory, anchor: anchor,
        onPick: { [weak self] day in
          self?.dismiss(animated: true) { [weak self] in
            guard let self, self.model.state.owner == owner else { return }
            pick(day)
          }
        },
        onCancel: cancel.map { cancel in
          { [weak self] in
            guard let self, self.model.state.owner == owner else { return }
            cancel()
          }
        })
      present(picker, animated: true)
    }

    /// §14.5: `snooze-draft` of the skip's ticket to `day`, sent and waited for as a draft's decision is, its origin the
    /// notice. Not sent (`Not done · your text is kept`) when today is no longer the day the menu was made for, or the
    /// screen no longer shows the skip's day as today.
    private func snooze(_ skip: Skip, to day: LocalDate, madeFor: LocalDate?) {
      let today = model.today
      guard madeFor == today, date == skip.date, skip.date == today else { return notDone() }
      guard !model.actionIsOut, presentedViewController == nil else { return notDone() }
      document.commitComposition()
      actionOut = .notice
      // The Skipped notice leaves at once, its Undo and `Move to` with it.
      notice.dismiss()
      noticeOf = nil
      Task { [weak self, model] in
        let acted = await model.snooze(skip.ticket, to: day, pageId: skip.pageId, owner: skip.owner)
        guard let self else { return }
        self.actionOut = nil
        // Said only while the screen shows the today it was made on, under the account it was made under.
        guard self.date == today, model.today == today, model.state.owner == skip.owner else { return }
        self.say(acted, of: skip)
      }
    }

    /// The notice of a move's answer: `Moved to …` with the move's `Undo` while the server would take it, which shows
    /// `skip`'s notice again once done; a refusal's words, or `Not done`, with no button and no `Skipped` brought back.
    private func say(_ acted: MoveActed, of skip: Skip) {
      say(acted) { text, operationId in
        let offers = model.offersUndo(operationId)
        screenNotice.show(
          Notice(text: text, kind: .done, undoing: offers ? operationId : nil),
          offering: offers ? ScreenNotice.Offer(operationId: operationId, usesSlot: true) : nil)
        if offers {
          noticeOf = Acted(
            origin: .notice, pageId: skip.pageId, date: skip.date, owner: skip.owner,
            undo: .snooze(operationId: operationId, back: skip))
        }
      }
    }

    /// Either move's answer: `moved` says what was moved and how its Undo goes; a refusal's words, or `Not done`, show
    /// with no button.
    private func say(_ acted: MoveActed, moved: (_ text: String, _ operationId: String) -> Void) {
      switch acted {
      case .moved(let text, let operationId): moved(text, operationId)
      case .refused(let text): sayFailed(text)
      case .notDone: notDone()
      }
    }

    /// `Not done · your text is kept`, of nothing an Undo could reach.
    private func notDone() {
      sayFailed(RowNotice.notDone)
    }

    /// `text` as a failed notice, with no button: of nothing an Undo could reach.
    private func sayFailed(_ text: String) {
      screenNotice.show(Notice(text: text, kind: .failed, undoing: nil), offering: nil)
      noticeOf = nil
    }

    // MARK: Another day (§14.6)

    /// Whether a choice of `itemId`'s `Another day` may go now. A menu made for another today says `Not done · your text
    /// is kept`; otherwise only with no action out, nothing presented, today's page shown, nothing held and the
    /// suggestion drawn (as `decide` and `suggestionTapped` check), silent else.
    private func canMoveSuggestion(_ itemId: String, madeFor: LocalDate?) -> Bool {
      switch whyNotMove(itemId, madeFor: madeFor) {
      case nil: return true
      case .staleMenu:
        notDone()
        return false
      case .notNow, .gone: return false
      }
    }

    /// Why a choice of `itemId`'s `Another day` cannot go now: its menu was made for another today; something else is
    /// out, presented or held, or today's page is not shown; or the suggestion is no longer drawn (decided elsewhere).
    private enum MoveRefusal { case staleMenu, notNow, gone }

    private func whyNotMove(_ itemId: String, madeFor: LocalDate?) -> MoveRefusal? {
      let today = model.today
      guard madeFor == today else { return .staleMenu }
      guard !model.actionIsOut, presentedViewController == nil, date == today, case .page? = content, !hold.held else {
        return .notNow
      }
      return drawnSuggestions.contains { $0.utf8.elementsEqual(itemId.utf8) } ? nil : .gone
    }

    /// `Pick date…` of a suggestion's `Another day`: the calendar anchored on the button's title in the list (the row's,
    /// from VoiceOver). Cancelling sends nothing.
    private func presentSuggestionCalendar(for itemId: String, madeFor: LocalDate?) {
      guard canMoveSuggestion(itemId, madeFor: madeFor), let madeFor, let list else { return }
      let rect =
        document.sourceRect(ofGuest: itemId) ?? CGRect(x: list.bounds.midX, y: list.bounds.midY, width: 0, height: 0)
      presentMoveCalendar(
        madeFor: madeFor, anchor: .view(list, rect),
        pick: { [weak self] day in self?.moveSuggestion(itemId, to: day, madeFor: madeFor) })
    }

    /// §14.6: `move-draft` of the suggestion to `day`, sent and waited for as its `checkmark` is (its row dimmed while it
    /// is out); the guard asked again, as the calendar can stay up across a draw. A suggestion no longer drawn says
    /// `Not moved · changed elsewhere`; any other move that cannot go, `Not done · your text is kept`. `Moved to …` is
    /// said as an apply's answer: the server's `undo`, `Undone`, `Can't undo · edited since`.
    private func moveSuggestion(_ itemId: String, to day: LocalDate, madeFor: LocalDate?) {
      let today = model.today
      switch whyNotMove(itemId, madeFor: madeFor) {
      case nil: break
      case .staleMenu, .notNow: return notDone()
      // Gone while the calendar was open (a state drawn without it): the words of its going during the hand-over.
      case .gone: return sayFailed(DraftMove.notMovedElsewhere)
      }
      guard case .page(let page)? = content, let owner = model.state.owner else { return notDone() }
      document.commitComposition()
      let origin = ActionOrigin.suggestion(itemId)
      actionOut = origin
      // The command about to go takes the server's slot: an Undo of the action before would be refused.
      notice.withdrawUndo()
      noticeOf = nil
      Task { [weak self, model] in
        let acted = await model.move(itemId, to: day, pageId: page.id, owner: owner) { [weak self] in
          self?.stillShown([itemId], today: today).isEmpty == false
        }
        guard let self else { return }
        self.actionOut = nil
        guard self.date == today, model.today == today, model.state.owner == owner else { return }
        self.say(acted) { text, operationId in
          self.say(
            RowActed.done(text: text, operationId: operationId), of: origin, pageId: page.id, date: today, owner: owner)
        }
      }
    }

    /// Of `itemIds`, those today's page still shows as suggestions (`draftNow`).
    private func stillShown(_ itemIds: [String], today: LocalDate) -> [String] {
      guard let view = draftNow(today: today) else { return [] }
      return itemIds.filter { id in view.suggestions.contains { $0.id.utf8.elementsEqual(id.utf8) } }
    }

    /// Whether today's draft still lists `taskId` under `N more open` (`draftNow`).
    private func stillListsOpen(_ taskId: String, today: LocalDate) -> Bool {
      draftNow(today: today)?.moreOpen.contains { $0.taskId.utf8.elementsEqual(taskId.utf8) } ?? false
    }

    /// Today's draft as the page shows it now, worked out again from the workspace with his words drawn in (as
    /// `isListedAside` draws them): asked once his words are handed over, when a state may have arrived since
    /// `draftView` was worked out. The index is the one the state drawn next reads, kept for that draw.
    private func draftNow(today: LocalDate) -> DraftView? {
      guard date == today, model.today == today, let workspace = model.workspace,
        case .page(let page) = DayContent.content(for: today, today: today, in: workspace)
      else { return nil }
      var drawn = workspace
      if let open = openPage, open.id.utf8.elementsEqual(page.id.utf8), open.owner == model.state.owner,
        let mine = document.document
      {
        drawn = workspace.drawing(draft: mine, of: page.id)
      }
      draftReads += 1
      let index = checkIndex(of: drawn, afterHandOver: true)
      return DraftView.of(page: drawn.page(page.id) ?? page, in: drawn, index: index)
    }

    /// The block `id` of `document`, at any depth.
    private static func block(_ id: String, in document: String) -> Block? {
      var stack = Document.blocks(document)
      while let block = stack.popLast() {
        if block.id.utf8.elementsEqual(id.utf8) { return block }
        stack.append(contentsOf: block.children)
      }
      return nil
    }

    // MARK: Other days

    private func buttons(_ items: [DayControls.Item]) -> [UIBarButtonItem] {
      items.map { item in
        switch item {
        case .today: todayButton
        case .previousDay: previousButton
        case .nextDay: nextButton
        case .held: heldButton
        case .more: moreButton
        }
      }
    }

    private func symbolButton(_ symbol: String, label: String, action: @escaping (DayViewController) -> Void)
      -> UIBarButtonItem
    {
      let item = UIBarButtonItem(
        primaryAction: UIAction(image: UIImage(systemName: symbol)) { [weak self] _ in
          if let self { action(self) }
        })
      item.accessibilityLabel = label
      return item
    }

    private func step(by days: Int) {
      guard let day = date.adding(days: days) else { return }
      open(day)
    }

    /// Shows `day`; today, or nil, follows today from then on.
    func open(_ day: LocalDate?) {
      // A jump waits only for the day it was made for: he went elsewhere first.
      if let jump = pendingJump, jump.day != (day ?? model.today) { pendingJump = nil }
      shownDate = day == model.today ? nil : day
      // A failure belongs to the visit it happened in.
      failed = nil
      setNeedsUpdateProperties()
    }

    private func pickDay() {
      let picker = DayCalendar.picker(
        selected: date, notBefore: nil, in: model.workspace,
        contentSize: traitCollection.preferredContentSizeCategory, anchor: .item(headerView.titleButton)
      ) { [weak self] day in
        self?.dismiss(animated: true)
        self?.open(day)
      }
      present(picker, animated: true)
    }

    // MARK: A day without a page

    /// The header's prompt shows `configuration`, or hides with nil; any change lays the header out again, the one
    /// path by which the list learns the header's new height.
    private func showPrompt(_ configuration: UIContentUnavailableConfiguration?) {
      let hidden = configuration == nil
      var changed = laterDayPromptView.isHidden != hidden
      laterDayPromptView.isHidden = hidden
      if let configuration {
        let shown = laterDayPromptView.configuration as? UIContentUnavailableConfiguration
        // Each draw makes its buttons' actions anew, so the configuration is taken at every draw; the header is laid
        // out again only when what it draws changed.
        changed = changed || shown.map(PromptLook.init) != PromptLook(configuration)
        laterDayPromptView.configuration = configuration
      }
      if changed { stripHeightChanged() }
    }

    /// What the prompt draws, its button's action left out.
    private struct PromptLook: Equatable {
      let text: String?
      let secondaryText: String?
      let button: String?
      let busy: Bool
      let enabled: Bool

      init(_ configuration: UIContentUnavailableConfiguration) {
        text = configuration.text
        secondaryText = configuration.secondaryText
        button = configuration.button.title
        busy = configuration.button.showsActivityIndicator
        enabled = configuration.buttonProperties.isEnabled
      }
    }

    private func emptyState(for content: DayContent, on date: LocalDate) -> UIContentUnavailableConfiguration? {
      let day = DayTitle.text(for: date)
      let text: String
      let buttons: [(title: String, action: DayAction)]
      switch content {
      case .page, .askingForToday:
        return nil
      case .noPage:
        text = "No page for \(day)"
        buttons = [("Add page", .add)]
      case .notYet:
        text = "\(day) hasn't happened yet"
        buttons = [("Create page", .create)]
      case .inTrash(let page):
        text = date == model.today ? "Today's page is in Trash." : "The page for \(day) is in Trash."
        // `restore-batch` names the trash entry; a page without one can only be added again.
        let restore = page.trashId.map { [(title: "Restore", action: DayAction.restore(trashId: $0))] } ?? []
        buttons = restore + [("Add a new page", .add)]
      }

      var configuration = UIContentUnavailableConfiguration.empty()
      configuration.text = text
      if let failed, failed.date == date { configuration.secondaryText = failed.action.failureLine }
      let enabled = running == nil
      if let first = buttons.first {
        configuration.button.title = first.title
        configuration.button.showsActivityIndicator = running == Attempt(date: date, action: first.action)
        configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.act(first.action, on: date) }
        configuration.buttonProperties.isEnabled = enabled
      }
      if buttons.count > 1 {
        let second = buttons[1]
        configuration.secondaryButton.title = second.title
        configuration.secondaryButton.showsActivityIndicator = running == Attempt(date: date, action: second.action)
        configuration.secondaryButtonProperties.primaryAction = UIAction { [weak self] _ in
          self?.act(second.action, on: date)
        }
        configuration.secondaryButtonProperties.isEnabled = enabled
      }
      return configuration
    }

    /// The Calendar's `Create page` (§16.6): decided from the day's content in the model now, not from what was drawn
    /// last (the screen may not have drawn `day` yet). Only a later day still without a live page, and only while no
    /// empty-state action runs, takes the day screen's own `Create page` path; anything else (a page made meanwhile, a
    /// day that became today and is being asked for, no copy) sends nothing. Not gated by the app's one action at a
    /// time, as the day screen's own empty-state buttons never were.
    func createPage(on day: LocalDate) {
      guard let workspace = model.workspace, running == nil,
        DayContent.content(for: day, today: model.today, in: workspace) == .notYet
      else { return }
      act(.create, on: day)
    }

    /// Asks the server and waits for it; nothing is stored, so a failure is said and the button works again.
    private func act(_ action: DayAction, on date: LocalDate) {
      guard running == nil else { return }
      let attempt = Attempt(date: date, action: action)
      running = attempt
      failed = nil
      setNeedsUpdateProperties()
      let command =
        switch action {
        case .add, .create: Command.ensureDay(date)
        case .restore(let trashId): Command.restoreBatch(trashId: trashId)
        }
      // The account the screen shows at the tap: the command's ids are that account's.
      let owner = model.state.owner
      Task { [weak self, model] in
        let performed = await model.perform(command, owner: owner)
        guard let self else { return }
        self.running = nil
        if case .applied = performed {} else { self.failed = attempt }
        self.setNeedsUpdateProperties()
      }
    }

    // MARK: Menus

    /// The More menu: the account's rows.
    func accountMenu() -> [UIMenuElement] {
      Self.accountRows(state: model.state, roundTrip: model.roundTrip).map { row in
        switch row {
        case .roundTrip(let failing, let total):
          UIAction(title: "Round trip · \(failing) of \(total) pages fail", attributes: .disabled) { _ in }
        case .address(let address):
          UIAction(title: address, attributes: .disabled) { _ in }
        case .signOut:
          UIAction(title: "Sign out", attributes: .destructive) { [weak self] _ in self?.signOut() }
        }
      }
    }

    /// The "Not saved" menu: first each draft the engine keeps and does not send, then each held change.
    func heldMenu() -> [UIMenuElement] {
      let state = model.state
      var elements: [UIMenuElement] = HeldMenu.draftSections(state.drafts, in: state.workspace).map { section in
        UIMenu(
          title: section.title, options: .displayInline,
          children: [
            UIAction(title: "Copy draft") { [weak self] _ in self?.copyDraft(of: section.pageId) },
            UIAction(title: "Discard draft", attributes: .destructive) { [model] _ in
              Task { await model.discardDraft(pageId: section.pageId) }
            },
          ])
      }
      elements += HeldMenu.sections(state.held).map { section in
        var actions: [UIMenuElement] = []
        if section.canKeep {
          actions.append(UIAction(title: "Keep mine") { [model] _ in Task { await model.keep(section.id) } })
        }
        actions.append(
          UIAction(title: "Discard", attributes: .destructive) { [model] _ in Task { await model.discard(section.id) } })
        return UIMenu(title: section.title, options: .displayInline, children: actions)
      }
      if let line = HeldMenu.waitingLine(state.waiting) {
        elements.append(UIAction(title: line, attributes: .disabled) { _ in })
      }
      return elements
    }

    /// The draft's words as plain text, so he can put them somewhere the app can save them.
    private func copyDraft(of pageId: String) {
      Task { [weak self, model] in
        guard let text = await model.draftText(of: pageId) else { return }
        self?.pasteboard.string = text
      }
    }

    // MARK: Signing out

    /// Tries to send what is waiting first; when changes are still not sent, asks before erasing them.
    private func signOut() {
      Task {
        guard case .unsent(let count) = await model.signOut(discardingUnsent: false) else { return }
        let alert = UIAlertController(title: Self.unsentTitle(count), message: nil, preferredStyle: .alert)
        alert.addAction(
          UIAlertAction(title: "Sign out and discard", style: .destructive) { [model] _ in
            Task { _ = await model.signOut(discardingUnsent: true) }
          })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
      }
    }

    private static func emptyPage(on date: LocalDate) -> Page? {
      Page(
        .object([
          "id": .string("day:\(date.value)"), "type": .string("day"), "date": .string(date.value),
          "title": .string(""), "document": .string("[]"),
        ]))
    }

    // MARK: Refreshing

    @objc private func pulled() {
      Task {
        await model.refresh()
        refreshControl.endRefreshing()
      }
    }

    /// Today moves at the account's midnight. A timer is set for it each time the day or the zone changes.
    private func scheduleDayChange() {
      let change = model.nextDayChange
      guard change.at != scheduledChange else { return }
      scheduledChange = change.at
      dayTimer?.invalidate()
      // At least a second, so a timer that finds the day unchanged cannot fire again at once.
      let timer = Timer(timeInterval: max(change.in, 1), repeats: false) { [weak self] _ in
        MainActor.assumeIsolated { self?.dayMayHaveChanged() }
      }
      RunLoop.main.add(timer, forMode: .common)
      dayTimer = timer
    }

    /// The app came to the foreground: the timer is set again, and with today shown he came back to it (§13.3). The
    /// root view controller checks the day too, in an order not promised, so it is checked here first.
    @objc func becameActive() {
      scheduledChange = nil
      setNeedsUpdateProperties()
      model.checkToday()
      // The wait does not run while the app is suspended: a hold whose 3 seconds ran out meanwhile ends now. On
      // another today the next draw forgets it instead.
      if hold.cameBack(now: model.now(), today: model.today) { releaseHold() }
      guard viewIfLoaded?.window != nil, date == model.today, let workspace = model.workspace,
        case .page(let page) = DayContent.content(for: model.today, today: model.today, in: workspace)
      else { return }
      model.cameBackToToday(page)
    }

    @objc private func dayMayHaveChanged() {
      model.checkToday()
      // Set the timer again even when the day has not moved: a change of the system's clock moves where it falls.
      scheduledChange = nil
      setNeedsUpdateProperties()
      Task { await model.refresh() }
    }
  }

  extension DayFacts {
    /// Whether `taskId` is a row of `Not today`.
    fileprivate func lists(_ taskId: String) -> Bool {
      notToday?.rows.contains { $0.taskId.utf8.elementsEqual(taskId.utf8) } ?? false
    }
  }

  /// Lays `content` out in the space under the header at rest, so a day's empty state is centred below its header.
  /// It is the list's background view, which does not scroll.
  @MainActor
  final class UnderHeaderView: UIView {
    private let content: UIView
    private let insets: () -> UIEdgeInsets

    init(content: UIView, insets: @escaping () -> UIEdgeInsets) {
      self.content = content
      self.insets = insets
      super.init(frame: .zero)
      addSubview(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
      super.layoutSubviews()
      let insets = insets()
      let top = min(max(insets.top, 0), bounds.height)
      let height = max(bounds.height - top - max(insets.bottom, 0), 0)
      content.frame = CGRect(x: 0, y: top, width: bounds.width, height: height)
    }
  }
#endif
