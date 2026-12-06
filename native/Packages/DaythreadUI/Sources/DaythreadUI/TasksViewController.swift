#if canImport(UIKit)
  import DaythreadCore
  import DaythreadSync
  import UIKit

  /// The Tasks screen (§15.3, §15.5, §15.7): the four lists of the workspace drawn (`model.workspace`, stored drafts
  /// drawn over it), worked out off the main actor while the screen is on screen, and the second's hold of a tick.
  ///
  /// The list follows every published state: a state whose workspace, today, held to-dos or account differ from the
  /// last reading asked brings a new one; a state that changes only the phase, the offline flag or the counts brings
  /// none. A to-do typed on the day page is on this screen as soon as its draft is stored, before its save is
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

    /// What the main actor compares to decide whether to ask for a reading: cheap values only. It holds no workspace,
    /// so no state compares one on the main actor (a year's workspace with a draft took about 126 ms, Task 8). The
    /// published number changes with every state and the replayed records with every prediction, so whatever can
    /// change the workspace drawn changes the key; asking too often costs a reading off the main actor, never a frame.
    private struct AskKey: Equatable {
      let readAt: ReadAt
      let today: LocalDate
      let view: TaskLists.View
      let held: Set<String>
      let owner: String?
    }

    /// The state a workspace drawn is of, by two cheap values: `SyncState.published` (every state) and the model's
    /// replayed records (every prediction). Equal values mean the same `model.workspace`, so the main actor compares
    /// these, never a workspace.
    struct ReadAt: Equatable {
      let published: Int
      let replayed: [Int]
    }

    /// What a reading reads. Compared only off the main actor (`work`): equal to what the lists shown were read from,
    /// the reading is not made and nothing is applied.
    struct ReadFrom: Equatable, Sendable {
      let workspace: Workspace
      let view: TaskLists.View
      let today: LocalDate
      let held: Set<String>
    }

    private enum Reading: Sendable {
      case unchanged
      case read(TodoIndex, TaskLists)
    }

    /// The step off the main actor around `read`: nothing when the lists shown were read from the same.
    @concurrent private nonisolated static func work(
      _ from: ReadFrom, previous: TodoIndex?, shown: ReadFrom?, read: Read
    ) async -> Reading {
      if from == shown { return .unchanged }
      let (index, lists) = await read(from.workspace, previous, from.view, from.today, from.held)
      return .read(index, lists)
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
    private var keptBlocked: Set<TaskLists.ItemID> = []
    /// From `viewIsAppearing` until `viewDidDisappear`: only then does a reading start.
    private(set) var inWindow = false
    private(set) var readingsStarted = 0
    private(set) var readingsApplied = 0
    /// Times `updateProperties` ran while the screen was off its window, and returned at once (tests).
    private(set) var updatesOffWindow = 0
    private var lastAsked: AskKey?
    /// One reading at a time: while one is out, a newer ask waits here, and starts when it returns.
    private var readingOut = false
    private var askWaiting = false
    /// The last index built and the account it was built under: the next reading of that account reuses it (its
    /// parsed drafts).
    private var lastIndex: (index: TodoIndex, owner: String?)?
    /// What the lists shown were read from, the state that was (moved on by a reading found unchanged), and their
    /// index (`still` reuses it at that state); nil after an account change.
    private(set) var shown: (from: ReadFrom, readAt: ReadAt, index: TodoIndex)?
    /// What `still` did for an index: reused the shown lists', or built its own (tests; counted by the extension in
    /// `TasksViewController+Actions.swift`, so not `private(set)`).
    var stillIndexesReused = 0
    var stillIndexesBuilt = 0
    /// The account whose lists the list holds (and `shown` is of); nil before the first.
    private(set) var appliedOwner: String?
    /// The account last drawn: another, or none, is an account change.
    private var drawnOwner: String?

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
      screenNotice.notice.onUndo = { [weak self] operationId in self?.undo(operationId) }
      screenNotice.attach(to: view)
    }

    override func viewIsAppearing(_ animated: Bool) {
      super.viewIsAppearing(animated)
      screenNotice.place(in: self)
      inWindow = true
      // What changed while the screen was away is worked out once, now.
      setNeedsUpdateProperties()
    }

    override func viewDidDisappear(_ animated: Bool) {
      super.viewDidDisappear(animated)
      inWindow = false
      screenNotice.screenLeft()
    }

    /// UIKit calls this again whenever what it reads from `model` changes: every published state.
    override func updateProperties() {
      super.updateProperties()
      // Off its window the screen reads nothing (so nothing it reads asks for this again); `viewIsAppearing` asks.
      guard inWindow else {
        updatesOffWindow += 1
        return
      }
      let state = model.state
      let owner = state.workspace == nil ? nil : state.owner
      if let drawnOwner, owner != drawnOwner { accountChanged() }
      drawnOwner = owner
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

      let key = AskKey(
        readAt: readAtNow, today: model.today, view: selectedView, held: Set(held.keys), owner: owner)
      guard key != lastAsked else { return }
      lastAsked = key
      ask()
    }

    // MARK: Readings

    /// The state `model.workspace` is of now.
    var readAtNow: ReadAt { ReadAt(published: model.state.published, replayed: model.replayedRecords) }

    /// Starts a reading of what is drawn now, or, while one is out, leaves the ask waiting for it.
    private func ask() {
      guard !readingOut else {
        askWaiting = true
        return
      }
      guard inWindow, let key = lastAsked, let workspace = model.workspace else {
        // Asked again when the screen is back (or a copy is).
        lastAsked = nil
        return
      }
      readingOut = true
      readingsStarted += 1
      let from = ReadFrom(workspace: workspace, view: key.view, today: key.today, held: key.held)
      // Read in the same turn as the workspace: the state it is of.
      let readAt = readAtNow
      let previous = lastIndex.flatMap { $0.owner == key.owner ? $0.index : nil }
      let shownFrom = shown?.from
      let read = read
      Task { [weak self] in
        let reading = await Self.work(from, previous: previous, shown: shownFrom, read: read)
        self?.returned(reading, of: from, at: readAt, owner: key.owner)
      }
    }

    /// A reading back: overtaken by a newer ask, that one starts (with the index just built) and this is not applied;
    /// made under an account the state no longer shows, what was asked is forgotten and asked again; else applied.
    private func returned(_ reading: Reading, of from: ReadFrom, at readAt: ReadAt, owner: String?) {
      readingOut = false
      if case .read(let index, _) = reading { lastIndex = (index, owner) }
      if askWaiting {
        askWaiting = false
        ask()
        return
      }
      guard owner == (model.state.workspace == nil ? nil : model.state.owner) else {
        // A safety net: the ask's key holds the published number, so a state since asks again by itself; should a
        // state ever not, the account may be back before an update would ask: ask now for what is drawn.
        lastAsked = nil
        setNeedsUpdateProperties()
        return
      }
      guard case .read(let index, let lists) = reading else {
        // Equal to the shown lists' source: the new copy is kept, so the old workspace is not held beside it, with the
        // state it is of, so `still` reuses the index at that state.
        if let index = shown?.index { shown = (from, readAt, index) }
        return
      }
      // A line a reading takes away from a row drawn with one is kept, drawn empty, so the rows under it stay put.
      let previous = list.lists
      var keeping: Set<TaskLists.ItemID> = []
      for row in lists.sections.flatMap(\.rows) where row.blockedBy == nil {
        if keptBlocked.contains(row.id) || previous?.row(row.id)?.blockedBy != nil { keeping.insert(row.id) }
      }
      list.apply(lists)
      if keeping != keptBlocked {
        keptBlocked = keeping
        drawState()
      }
      shown = (from, readAt, index)
      appliedOwner = owner
      readingsApplied += 1
      list.collectionView.isHidden = false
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
      let collectionView = list.collectionView
      if collectionView.contentOffset.y <= -topInset + 0.5 {
        select(.today)
      } else {
        toTop(animated: true)
      }
    }

    /// The list's top inset with the large title expanded, read now and remembered nowhere. While the title is
    /// collapsed the inset is the collapsed bar's, and going to it leaves the title collapsed (seen on the simulator);
    /// the bar sizes itself to its expanded height whatever it shows (106 points collapsed at 54, in a hosted test),
    /// and to its plain height where the traits show no large title (54 in a compact height). A refresh's inset,
    /// while it spins, is part of the inset as it is.
    private var topInset: CGFloat {
      let inset = list.collectionView.adjustedContentInset.top
      guard let bar = navigationController?.navigationBar, !bar.isHidden else { return inset }
      let expanded = bar.sizeThatFits(CGSize(width: bar.bounds.width, height: .greatestFiniteMagnitude)).height
      return inset + max(0, expanded - bar.frame.height)
    }

    private func toTop(animated: Bool) {
      list.collectionView.setContentOffset(CGPoint(x: 0, y: -topInset), animated: animated)
    }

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
      keptBlocked = []
      drawState()
    }

    /// A workspace with nothing in it: its lists are what the list holds between two accounts'.
    private static let nothing = Workspace(
      .object(["revision": .number("0"), "timezone": .string("UTC"), "pages": .array([]), "tasks": .array([])]))

    /// Another account, or none: `Today` from the top, nothing of the last account's held, kept or said.
    private func accountChanged() {
      for timer in holdTimers.values { timer.wait.cancel() }
      holdTimers = [:]
      held = [:]
      keptBlocked = []
      lastIndex = nil
      shown = nil
      lastAsked = nil
      selectedView = .today
      list.selectedView = .today
      drawState()
      // Nothing of the last account's stays in the list, hidden until the new account's lists are applied.
      appliedOwner = nil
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
