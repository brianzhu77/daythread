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

    /// What a reading is of: a new one is due when any of it differs from the last one asked.
    private struct ReadingKey: Equatable {
      let workspace: Workspace
      let today: LocalDate
      let view: TaskLists.View
      let held: Set<String>
      let owner: String?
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
    private var lastAsked: ReadingKey?
    /// The last index applied, the workspace it is of and the account it was built under: the next reading of that
    /// account reuses it (its parsed drafts).
    private(set) var kept: (workspace: Workspace, index: TodoIndex, owner: String?)?
    /// The account whose lists the list holds; nil before the first.
    private var appliedOwner: String?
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
    }

    /// UIKit calls this again whenever what it reads from `model` changes: every published state.
    override func updateProperties() {
      super.updateProperties()
      let workspace = model.workspace
      let owner = workspace == nil ? nil : model.state.owner
      if let drawnOwner, owner != drawnOwner { accountChanged() }
      drawnOwner = owner
      let actionsEnabled = !model.actionIsOut
      if list.state.actionsEnabled != actionsEnabled { drawState() }

      guard let workspace else {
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

      let key = ReadingKey(
        workspace: workspace, today: model.today, view: selectedView, held: Set(held.keys), owner: owner)
      guard inWindow, key != lastAsked else { return }
      startReading(key)
    }

    // MARK: Readings

    private func startReading(_ key: ReadingKey) {
      lastAsked = key
      readingsStarted += 1
      let number = readingsStarted
      let previous = kept.flatMap { $0.owner == key.owner ? $0.index : nil }
      let read = read
      Task { [weak self] in
        let (index, lists) = await read(key.workspace, previous, key.view, key.today, key.held)
        self?.arrived(number, of: key, index: index, lists: lists)
      }
    }

    /// Applied only when it is the newest reading asked and of the account the state shows.
    private func arrived(_ number: Int, of key: ReadingKey, index: TodoIndex, lists: TaskLists) {
      let owner = model.state.workspace == nil ? nil : model.state.owner
      guard number == readingsStarted, key.owner == owner else { return }
      kept = (key.workspace, index, key.owner)
      // A line a reading takes away from a row drawn with one is kept, drawn empty, so the rows under it stay put.
      let previous = list.lists
      var keeping: Set<TaskLists.ItemID> = []
      for row in lists.sections.flatMap(\.rows) where row.blockedBy == nil {
        if keptBlocked.contains(row.id) || previous?.row(row.id)?.blockedBy != nil { keeping.insert(row.id) }
      }
      keptBlocked = keeping
      drawState()
      list.apply(lists)
      appliedOwner = key.owner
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

    /// The tab tapped again while shown: to the top; at the top, `Today`.
    func reselected() {
      endKeptBlocked()
      let collectionView = list.collectionView
      if abs(collectionView.contentOffset.y + collectionView.adjustedContentInset.top) < 0.5 {
        select(.today)
      } else {
        toTop(animated: true)
      }
    }

    private func toTop(animated: Bool) {
      let collectionView = list.collectionView
      collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.adjustedContentInset.top), animated: animated)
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

    /// Another account, or none: `Today` from the top, nothing of the last account's held, kept or said.
    private func accountChanged() {
      for timer in holdTimers.values { timer.wait.cancel() }
      holdTimers = [:]
      held = [:]
      keptBlocked = []
      kept = nil
      lastAsked = nil
      selectedView = .today
      list.selectedView = .today
      drawState()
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
