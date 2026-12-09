#if canImport(UIKit)
  import DaythreadCore
  import DaythreadSync
  import UIKit

  /// The Tasks screen (§15.3, §15.5, §15.7): the four lists of the workspace drawn (`model.workspace`, stored drafts
  /// drawn over it), worked out off the main actor while the screen is on screen, and the second's hold of a tick.
  ///
  /// The list follows every published state: a state whose workspace, today, held to-dos or account differ from the
  /// last reading asked brings a new one and its lists are applied; a state that changes only the phase, the offline
  /// flag or the counts may start a reading, which finds the workspace unchanged off the main actor and applies
  /// nothing. A to-do typed on the day page is on this screen as soon as its draft is stored, before its save is
  /// answered (the controller's ruling on Task 3's note).
  @MainActor
  final class TasksViewController: UIViewController {
    /// How a reading is made: the index (reusing the one given, with ancestry) and the view's lists, off the main actor.
    typealias Read =
      @Sendable (Workspace, TodoIndex?, TaskLists.View, LocalDate, Set<String>) async -> (TodoIndex, TaskLists)

    /// `TodoIndex(workspace, reusing:, ancestry: true)`, then `TaskLists.of`, off the main actor.
    @concurrent nonisolated static func readOffMain(
      _ workspace: Workspace, _ previous: TodoIndex?, _ view: TaskLists.View, _ today: LocalDate, _ held: Set<String>
    ) async -> (TodoIndex, TaskLists) {
      let index = TodoIndex(workspace, reusing: previous, ancestry: true)
      return (index, TaskLists.of(view, in: workspace, index: index, today: today, holding: held))
    }

    /// What this screen asks its reader for, besides the state, today and the account: the list chosen, the to-dos
    /// whose tick is held, and the sheet open over it, if any. The sheet is part of what is asked, so opening one over
    /// an unchanged workspace is a reading of its own, never found unchanged. `opening` counts the sheets presented:
    /// a sheet reopened on the same to-do is a new ask, never equal to the one before it, whose reading may stand
    /// forgotten (a swipe closed it and the reading with no sheet was out when the second opened).
    struct TasksAsked: Equatable, Sendable {
      let view: TaskLists.View
      let held: Set<String>
      var sheet: TasksSheet? = nil
      var opening = 0
    }

    /// The state a workspace drawn is of (`OffMainReader.ReadAt`).
    typealias ReadAt = OffMainReader<TasksAsked, TasksReading>.ReadAt

    /// The five-argument `read` (unchanged), then the sheet's reading from the same index, off the main actor. With no
    /// sheet asked it adds nothing: one index built (by `read`), no sheet read.
    @concurrent nonisolated static func readReading(
      _ from: OffMainReader<TasksAsked, TasksReading>.ReadFrom, _ previous: TodoIndex?, _ read: Read
    ) async -> (TodoIndex, TasksReading) {
      let (index, lists) = await read(from.workspace, previous, from.asked.view, from.today, from.asked.held)
      let sheet = from.asked.sheet.map { asked in
        TasksReading.Sheet(
          asked: asked,
          reading: TasksSheetReading.of(
            asked, workspace: from.workspace, index: index, today: from.today,
            weekStartsOnMonday: from.workspace.weekStartsOnMonday))
      }
      return (index, TasksReading(lists: lists, sheet: sheet))
    }

    /// What the lists shown were read from, as the reader's `ReadFrom` holds it.
    struct ReadFrom: Equatable, Sendable {
      let workspace: Workspace
      let view: TaskLists.View
      let today: LocalDate
      let held: Set<String>
    }

    let list = TasksList()
    let model: AppModel
    private let noticeSleep: @Sendable (Duration) async throws -> Void
    private let voiceOverRunning: @MainActor () -> Bool
    private let holdSleep: @Sendable (Duration) async throws -> Void
    private let read: Read
    private let refreshControl = UIRefreshControl()
    private lazy var tickFeedback = UIImpactFeedbackGenerator(style: .light, view: view)

    /// The notice and its `Undo`, as every screen shows them; it holds the server's Undo slot while this screen's
    /// action is out.
    private(set) lazy var screenNotice = ScreenNotice(
      model: model, sleep: noticeSleep, voiceOverRunning: voiceOverRunning,
      actionIsOut: { [weak self] in self?.acting != nil },
      onWithdrawn: { [weak self] _ in self?.noticeOf = nil })
    /// What the notice shown is of, while it offers `Undo` (`Acted`): set right after `screenNotice.say` returns an
    /// offer; read as nil once that offer was taken or withdrawn, or the notice has gone.
    var noticeOf: Acted? {
      get {
        guard let noticeRecord, screenNotice.notice.shown != nil,
          screenNotice.offer?.operationId == noticeRecord.operationId
        else { return nil }
        return noticeRecord
      }
      set { noticeRecord = newValue }
    }
    private var noticeRecord: Acted?
    /// The to-do whose action (or Undo) is out on this screen: its rows are dimmed, and the notice holds the server's
    /// Undo slot meanwhile.
    var acting: String? {
      didSet {
        guard acting != oldValue else { return }
        drawState()
        screenNotice.noteSlot()
      }
    }

    private(set) var selectedView: TaskLists.View = .today
    /// The to-dos whose tick is held, each with the status read once at the tap: every row of each is drawn so, and
    /// each counts as open for which list it is in, until its second is up.
    private(set) var held: [String: TodoTask.Status] = [:]
    /// Each held to-do's timer: a later tap replaces it, and only the current one ends the hold.
    private var holdTimers: [String: (token: Int, wait: Task<Void, Never>)] = [:]
    private var holdTokens = 0
    /// The rows whose `Blocked by` line a reading took away, kept drawn empty until he next drags the list (D23).
    private var keptBlocked: [TaskLists.ItemID: String] = [:]
    /// The lists worked out off the main actor, one reading at a time, while the screen is on screen (§16.9).
    private(set) lazy var reader = OffMainReader<TasksAsked, TasksReading>(
      model: model,
      read: { [read] from, previous in await TasksViewController.readReading(from, previous, read) },
      applied: { [weak self] reading, owner, readAt in
        self?.applied(reading.lists)
        self?.sheetApplied(reading.sheet, of: owner, at: readAt)
      },
      needsUpdate: { [weak self] in self?.setNeedsUpdateProperties() },
      moved: { [weak self] readAt in self?.moved(to: readAt) })

    /// The repeat editor and the blocker picker over this screen (§18.6): presented, read and sent by `RowSheets`,
    /// whose actions this screen begins and ends (`sheetSite`).
    private(set) lazy var sheets = RowSheets(model: model, site: sheetSite())
    /// The list shown when a sheet's send began: its notice is of that list (`Acted.view`).
    private var sheetSendView: TaskLists.View = .today

    /// The sheet whose reading is asked (`RowSheets.sheet`); a change asks a reading, and forgets the reading of the
    /// sheet before it at once.
    var sheet: TasksSheet? {
      get { sheets.sheet }
      set { sheets.sheet = newValue }
    }
    /// The last reading handed of the sheet open now, with that sheet and the state it is of; nil with no sheet, and
    /// until the open sheet's first reading is applied (`RowSheets.sheetReading`).
    var sheetReading: (sheet: TasksSheet, reading: TasksSheetReading, readAt: ReadAt)? { sheets.sheetReading }
    /// The repeat editor up (or going), and its navigation controller while presented.
    var repeatEditor: RepeatEditorModel? {
      get { sheets.repeatEditor }
      set { sheets.repeatEditor = newValue }
    }
    var repeatNavigation: UINavigationController? {
      get { sheets.repeatNavigation }
      set { sheets.repeatNavigation = newValue }
    }
    /// The blocker picker up, and its navigation controller while presented.
    var blockerPicker: BlockerPickerModel? {
      get { sheets.blockerPicker }
      set { sheets.blockerPicker = newValue }
    }
    var blockerNavigation: UINavigationController? {
      get { sheets.blockerNavigation }
      set { sheets.blockerNavigation = newValue }
    }
    /// The sheets presented so far, either: part of what is asked (`TasksAsked.opening`).
    var sheetsPresented: Int {
      get { sheets.sheetsPresented }
      set { sheets.sheetsPresented = newValue }
    }

    /// From `viewIsAppearing` until `viewDidDisappear`: only then does a reading start.
    var inWindow: Bool { reader.inWindow }
    var readingsStarted: Int { reader.readingsStarted }
    var readingsApplied: Int { reader.readingsApplied }
    /// Times `updateProperties` ran while the screen was off its window, and returned at once (tests).
    var updatesOffWindow: Int { reader.updatesOffWindow }
    /// What the lists shown were read from, the state that was (moved on by a reading found unchanged), and their
    /// index (`still` reuses it at that state); nil after an account change.
    var shown: (from: ReadFrom, readAt: ReadAt, index: TodoIndex)? {
      reader.shown.map { shown in
        let from = ReadFrom(
          workspace: shown.from.workspace, view: shown.from.asked.view, today: shown.from.today,
          held: shown.from.asked.held)
        return (from, shown.readAt, shown.index)
      }
    }
    /// What `still` did for an index: reused the shown lists', or built its own (tests; counted by the extension in
    /// `TasksViewController+Actions.swift`, so not `private(set)`).
    var stillIndexesReused = 0
    var stillIndexesBuilt = 0
    /// The account whose lists the list holds (and `shown` is of); nil before the first.
    var appliedOwner: String? { reader.appliedOwner }
    /// The account last drawn: another, or none, is an account change.
    private(set) var drawnOwner: String?
    /// How many times `accountChanged()` ran (tests).
    private(set) var accountResets = 0
    /// A row's `Blocked by` line tapped: the blocker's line on that day, opened on the Today tab (set by the tab bar,
    /// §17.7). The tap reads nothing; the row carries where it opens.
    var onOpenLine: ((LocalDate, String) -> Void)?

    init(
      model: AppModel, noticeSleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep,
      voiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning },
      holdSleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep,
      read: @escaping Read = TasksViewController.readOffMain
    ) {
      self.model = model
      self.noticeSleep = noticeSleep
      self.voiceOverRunning = voiceOverRunning
      self.holdSleep = holdSleep
      self.read = read
      super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    isolated deinit {
      for timer in holdTimers.values { timer.wait.cancel() }
      // A screen gone has no action out: its answer would be said nowhere, and another screen may start one.
      model.endAction(for: self)
    }

    override func viewDidLoad() {
      super.viewDidLoad()
      view.backgroundColor = .systemBackground
      navigationItem.largeTitleDisplayMode = .always
      let collectionView = list.collectionView
      collectionView.frame = view.bounds
      collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.addSubview(collectionView)
      setContentScrollView(collectionView)
      collectionView.refreshControl = refreshControl
      refreshControl.addTarget(self, action: #selector(pulled), for: .valueChanged)
      list.onSelectView = { [weak self] view in self?.select(view) }
      list.onTick = { [weak self] taskId in self?.tick(taskId) }
      list.onDragBegan = { [weak self] in self?.endKeptBlocked() }
      list.onChoose = { [weak self] itemID, item, madeFor in self?.choose(item, on: itemID, madeFor: madeFor) }
      list.onMore = { [weak self] itemID in self?.presentMore(itemID) }
      list.onOpenLine = { [weak self] day, blockId in self?.onOpenLine?(day, blockId) }
      screenNotice.notice.onUndo = { [weak self] operationId in self?.undo(operationId) }
      screenNotice.attach(to: view)
    }

    override func viewIsAppearing(_ animated: Bool) {
      super.viewIsAppearing(animated)
      screenNotice.place(in: self)
      reader.appeared()
      // What changed while the screen was away is worked out once, now.
      setNeedsUpdateProperties()
    }

    override func viewDidDisappear(_ animated: Bool) {
      super.viewDidDisappear(animated)
      reader.disappeared()
      screenNotice.screenLeft()
    }

    /// UIKit calls this again whenever what it reads from `model` changes: every published state.
    override func updateProperties() {
      super.updateProperties()
      // Off its window the screen reads nothing (so nothing it reads asks for this again); `viewIsAppearing` asks.
      guard reader.admitsUpdate() else { return }
      let state = model.state
      let owner = state.workspace == nil ? nil : state.owner
      accountShown(owner)
      let actionsEnabled = !model.actionIsOut
      if list.state.actionsEnabled != actionsEnabled { drawState() }

      guard state.workspace != nil else {
        var loading = UIContentUnavailableConfiguration.empty()
        loading.text = TaskLists.loading
        contentUnavailableConfiguration = loading
        navigationItem.title = ""
        list.collectionView.isHidden = true
        return
      }
      contentUnavailableConfiguration = nil
      navigationItem.title = "Tasks"
      // Until the first lists of this account arrive the list has nothing to show, not even its control.
      list.collectionView.isHidden = appliedOwner == nil || appliedOwner != owner

      reader.ask(TasksAsked(view: selectedView, held: Set(held.keys), sheet: sheet, opening: sheetsPresented))
    }

    // MARK: Readings

    /// The state `model.workspace` is of now.
    var readAtNow: ReadAt { reader.readAtNow }

    /// A reading read, its checks passed (`OffMainReader`): drawn, the list shown.
    private func applied(_ lists: TaskLists) {
      // A line a reading takes away from a row drawn with one is kept, drawn empty, so the rows under it stay put.
      let previous = list.lists
      var keeping: [TaskLists.ItemID: String] = [:]
      for row in lists.sections.flatMap(\.rows) where row.blockedBy == nil {
        // The words it had hold its height: those it was first kept with, else the line just taken away.
        if let words = keptBlocked[row.id] ?? previous?.row(row.id)?.blockedBy { keeping[row.id] = words }
      }
      list.apply(lists)
      if keeping != keptBlocked {
        keptBlocked = keeping
        drawState()
      }
      list.collectionView.isHidden = false
    }

    /// A reading's sheet part, kept only when it was asked for the sheet open now: a reading out when the sheet changed
    /// or closed returns with the last one's, whose value (nil included) is not the open sheet's. `owner`: the account
    /// the reading was made under.
    private func sheetApplied(_ read: TasksReading.Sheet?, of owner: String?, at readAt: ReadAt) {
      guard let read else { return }
      sheets.read(read.reading, for: read.asked, owner: owner, at: readAt)
    }

    /// A reading found the workspace unchanged: what was asked, the sheet included, is what the shown reading was of,
    /// so the open sheet's reading stands, now of `readAt`, when the shown reading was asked for that sheet (inside
    /// `moved`, `shown` is already of this state).
    private func moved(to readAt: ReadAt) {
      sheets.moved(to: readAt, shownAskedFor: reader.shown?.from.asked.sheet)
    }

    // MARK: The sheets' site

    /// What `RowSheets` asks of this screen: each send begun and ended as a Tasks action (the gate, `acting`, the
    /// notice and its `Undo` of the list shown when it began), naming the to-do's own page.
    private func sheetSite() -> RowSheets.Site {
      RowSheets.Site(
        host: { [weak self] in self },
        inWindow: { [weak self] in self?.inWindow ?? false },
        pageId: { [weak self] taskId in self?.model.workspace?.task(taskId)?.sourcePageId },
        began: { [weak self] taskId in
          guard let self, model.beginAction(for: self) else { return false }
          // The command about to go takes the server's slot: an Undo of the action before would be refused.
          screenNotice.notice.withdrawUndo()
          noticeOf = nil
          acting = taskId
          sheetSendView = selectedView
          return true
        },
        ended: { [weak self] in
          guard let self else { return }
          model.endAction(for: self)
          acting = nil
        },
        answered: { [weak self] changed, sent in
          // Under another account, or off screen, nothing of it is said (`send`'s rule).
          guard let self, model.state.owner?.hasSameCodeUnits(as: sent.owner) == true, inWindow else { return }
          if let offer = screenNotice.say(changed.acted) {
            noticeOf = Acted(
              taskId: sent.taskId, view: sheetSendView, pageId: sent.pageId, owner: sent.owner,
              operationId: offer.operationId)
          }
        },
        sayNotDone: { [weak self] in self?.sayNotDone() },
        sheetChanged: { [weak self] in self?.setNeedsUpdateProperties() })
    }

    // MARK: The segments

    /// A list chosen: shown from its top, its lists worked out.
    func select(_ view: TaskLists.View) {
      guard view != selectedView else { return }
      selectedView = view
      list.selectedView = view
      endKeptBlocked()
      toTop(animated: false)
      setNeedsUpdateProperties()
    }

    /// The tab tapped again while shown: to the top, the large title expanded; at that top, `Today`.
    func reselected() {
      endKeptBlocked()
      if isAtLargeTitleTop(list.collectionView) {
        select(.today)
      } else {
        toTop(animated: true)
      }
    }

    private func toTop(animated: Bool) { scrollToLargeTitleTop(list.collectionView, animated: animated) }

    // MARK: A tick and its hold

    /// What a circle's tap does: the day page's tick; then every row of the to-do drawn so in the tap's turn, and
    /// held for a second. A tap on a held to-do reopens it and ends its hold at once.
    func tick(_ taskId: String) {
      guard model.tick(taskId: taskId) else { return }
      tickFeedback.impactOccurred()
      if held[taskId] != nil {
        endHold(taskId)
      } else {
        hold(taskId, as: model.workspace?.task(taskId)?.status ?? .done)
      }
    }

    private func hold(_ taskId: String, as status: TodoTask.Status) {
      held[taskId] = status
      holdTokens += 1
      let token = holdTokens
      let sleep = holdSleep
      let wait = Task { [weak self] in
        do { try await sleep(.seconds(1)) } catch { return }
        self?.holdRanOut(taskId, token: token)
      }
      holdTimers[taskId]?.wait.cancel()
      holdTimers[taskId] = (token, wait)
      drawState()
      setNeedsUpdateProperties()
    }

    private func holdRanOut(_ taskId: String, token: Int) {
      guard holdTimers[taskId]?.token == token else { return }
      endHold(taskId)
    }

    private func endHold(_ taskId: String) {
      holdTimers.removeValue(forKey: taskId)?.wait.cancel()
      held[taskId] = nil
      drawState()
      setNeedsUpdateProperties()
    }

    // MARK: Drawing

    /// The list's state from the screen's: a change reconfigures the rows whose look it changes, in this turn.
    private func drawState() {
      list.state = TasksList.State(
        held: held, acting: acting, actionsEnabled: !model.actionIsOut, keptBlocked: keptBlocked)
    }

    private func endKeptBlocked() {
      guard !keptBlocked.isEmpty else { return }
      keptBlocked = [:]
      drawState()
    }

    /// A workspace with nothing in it: its lists are what the list holds between two accounts'.
    private static let nothing = Workspace(
      .object(["revision": .number("0"), "timezone": .string("UTC"), "pages": .array([]), "tasks": .array([])]))

    /// Another owner than the one last drawn, or none, resets the screen (`accountChanged()`); then it is recorded.
    /// Called by the screen's own `updateProperties` and by the tab bar's; the second to see a change finds it recorded.
    func accountShown(_ owner: String?) {
      if let drawnOwner, owner != drawnOwner { accountChanged() }
      drawnOwner = owner
    }

    /// Another account, or none: `Today` from the top, nothing of the last account's held, kept or said. It may run
    /// while the screen is off its window, its view not even loaded (the tab bar's reset).
    private func accountChanged() {
      // The sheets first: nothing of the last account's is sent from them (their sends check their owner too), and no
      // sheet of it is asked or handed on.
      sheets.dismissAll()
      accountResets += 1
      for timer in holdTimers.values { timer.wait.cancel() }
      holdTimers = [:]
      held = [:]
      keptBlocked = [:]
      // The reader's part: the lent index, `shown`, the last ask and `appliedOwner`.
      reader.accountChanged()
      selectedView = .today
      list.selectedView = .today
      drawState()
      // Nothing of the last account's stays in the list, hidden until the new account's lists are applied.
      list.collectionView.isHidden = true
      if let nothing = Self.nothing {
        list.apply(
          TaskLists.of(.today, in: nothing, index: TodoIndex(nothing, ancestry: true), today: model.today, holding: []))
      }
      noticeOf = nil
      screenNotice.forget()
      screenNotice.dismiss()
      if isViewLoaded { toTop(animated: false) }
    }

    // MARK: Refreshing

    @objc private func pulled() {
      Task {
        await model.refresh()
        refreshControl.endRefreshing()
      }
    }
  }
#endif
