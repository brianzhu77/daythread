#if canImport(UIKit)
  import DaythreadCore
  import DaythreadSync
  import UIKit

  /// The Calendar screen (§16.3): ten days of the workspace drawn from a first day, worked out off the main actor while
  /// the screen is on screen (`OffMainReader`, §16.9), and the three controls that move them. A header or a card opens
  /// its day on the Today tab (§16.5, D30); the screen keeps its first day and its scroll meanwhile (D31). A later day
  /// without a page asks first (§16.6, `presentPrompt(for:)`).
  ///
  /// A state whose workspace, today, first day or account differ from the last reading asked brings a new one and its
  /// days are applied; a state that changes only the phase, the offline flag or the counts may start a reading, which
  /// finds the workspace unchanged off the main actor and applies nothing.
  @MainActor
  final class CalendarViewController: UIViewController {
    typealias Reader = OffMainReader<LocalDate, CalendarDays>

    /// `TodoIndex(from.workspace, reusing:, ancestry: true)`, then `CalendarDays.of`, off the main actor: at most ten
    /// pages are parsed, for the cards' previews.
    @concurrent nonisolated static func readOffMain(_ from: Reader.ReadFrom, _ previous: TodoIndex?) async
      -> (TodoIndex, CalendarDays)
    {
      let index = TodoIndex(from.workspace, reusing: previous, ancestry: true)
      return (index, CalendarDays.of(from: from.asked, today: from.today, in: from.workspace, index: index))
    }

    let list = CalendarList()
    let model: AppModel
    private let read: Reader.Read
    private let refreshControl = UIRefreshControl()

    /// The days worked out off the main actor, one reading at a time, while the screen is on screen. Its `Asked` is
    /// the first day shown: a `LocalDate`, cheap to compare on the main actor and holding no workspace.
    private(set) lazy var reader = Reader(
      model: model, read: read,
      applied: { [weak self] days, _, _ in self?.applied(days) },
      needsUpdate: { [weak self] in self?.setNeedsUpdateProperties() })

    /// The first day shown; nil follows today.
    private(set) var from: LocalDate?
    var firstDay: LocalDate { from ?? model.today }
    /// A header or card of a day tapped: the tab bar's `openDay`. Set by the tab bar.
    var onOpenDay: ((LocalDate) -> Void)?
    /// `Create page` chosen in a later day's prompt: the tab bar's `createPage`. Set by the tab bar.
    var onCreatePage: ((LocalDate) -> Void)?
    /// The prompt this screen presents, while it does.
    private weak var prompt: UIAlertController?
    /// The account last drawn: another, or none, is an account change.
    private(set) var drawnOwner: String?
    /// How many times `accountChanged()` ran (tests).
    private(set) var accountResets = 0

    init(model: AppModel, read: @escaping Reader.Read = CalendarViewController.readOffMain) {
      self.model = model
      self.read = read
      super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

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
      list.onEarlier = { [weak self] in self?.earlier() }
      list.onLater = { [weak self] in self?.later() }
      list.onToday = { [weak self] in self?.backToToday() }
      list.onSelect = { [weak self] item in self?.selected(item) }
    }

    override func viewIsAppearing(_ animated: Bool) {
      super.viewIsAppearing(animated)
      reader.appeared()
      // `appeared()` asks for nothing: what changed while the screen was away is worked out once, now.
      setNeedsUpdateProperties()
    }

    override func viewDidDisappear(_ animated: Bool) {
      super.viewDidDisappear(animated)
      reader.disappeared()
    }

    /// UIKit calls this again whenever what it reads from `model` changes: every published state, and today.
    override func updateProperties() {
      super.updateProperties()
      // Off its window the screen reads nothing (so nothing it reads asks for this again); `viewIsAppearing` asks.
      guard reader.admitsUpdate() else { return }
      let state = model.state
      let owner = state.workspace == nil ? nil : state.owner
      // The reader's `ReadFrom` holds no owner: every change of the account shown is told to it through the reset.
      accountShown(owner)

      guard state.workspace != nil else {
        var loading = UIContentUnavailableConfiguration.empty()
        loading.text = CalendarDays.loading
        contentUnavailableConfiguration = loading
        navigationItem.title = ""
        list.collectionView.isHidden = true
        return
      }
      contentUnavailableConfiguration = nil
      navigationItem.title = "Calendar"
      // Until days of this account arrive the list has nothing of its to show, not even its controls.
      list.collectionView.isHidden = reader.appliedOwner == nil || reader.appliedOwner != owner
      reader.ask(firstDay)
    }

    // MARK: Readings

    /// A reading read, its checks passed (`OffMainReader`): drawn, the list shown. The reader's `shown` and
    /// `appliedOwner` are still the last reading's here; nothing below reads them.
    private func applied(_ days: CalendarDays) {
      list.apply(days)
      list.controls = Self.controls(of: days)
      list.collectionView.isHidden = false
    }

    /// The controls of the days shown: `Today` while they are not today's ten. They change with the days, not at a tap,
    /// so `Today` never shows over today's ten while another ten are being read, nor goes before they are replaced.
    private static func controls(of days: CalendarDays) -> CalendarList.Controls {
      CalendarList.Controls(
        showsToday: days.from != days.today, canGoEarlier: days.from.adding(days: -CalendarDays.daysShown) != nil,
        canGoLater: days.from.adding(days: CalendarDays.daysShown) != nil)
    }

    // MARK: Earlier, Later, Today

    func earlier() { show(from: firstDay.adding(days: -CalendarDays.daysShown)) }

    func later() { show(from: firstDay.adding(days: CalendarDays.daysShown)) }

    func backToToday() {
      from = nil
      toTop(animated: false)
      setNeedsUpdateProperties()
    }

    /// The ten days from `first`, from the list's top, as the web opens a new location at its top. None where
    /// `LocalDate.adding` gives no day (its control is disabled there).
    private func show(from first: LocalDate?) {
      guard let first else { return }
      from = first
      toTop(animated: false)
      setNeedsUpdateProperties()
    }

    /// The tab tapped again while shown: to the large title's top; at that top, `backToToday()`.
    func reselected() {
      if isAtLargeTitleTop(list.collectionView) {
        backToToday()
      } else {
        toTop(animated: true)
      }
    }

    private func toTop(animated: Bool) {
      guard isViewLoaded else { return }
      scrollToLargeTitleTop(list.collectionView, animated: animated)
    }

    // MARK: Opening a day

    /// A header or a card: its day opens on the Today tab. The kind of a header's day is read from the days shown.
    private func selected(_ item: CalendarList.Item) {
      switch item {
      case .header(let date):
        guard let shown = list.day(of: date) else { return }
        // A later day without a page asks before anything is made (§16.6).
        guard !shown.unopened else { return presentPrompt(for: date) }
        onOpenDay?(date)
      case .card(let date):
        onOpenDay?(date)
      case .controls, .history, .row:
        return
      }
    }

    /// The prompt of an unopened day (§16.6, D29): the system's alert, titled with the day screen's own sentence for
    /// the day, `Cancel` and `Create page` (preferred). A tap outside does not dismiss a system alert; only `Cancel`
    /// does. `Create page` hands the day on only while the account the prompt was made under is still the one shown.
    /// One prompt at a time, and none from a screen that is not in its window.
    func presentPrompt(for day: LocalDate) {
      guard viewIfLoaded?.window != nil, presentedViewController == nil else { return }
      let owner = model.state.owner
      let alert = UIAlertController(
        title: "\(DayTitle.text(for: day)) hasn't happened yet", message: nil, preferredStyle: .alert)
      alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
      let create = UIAlertAction(title: "Create page", style: .default) { [weak self] _ in
        // A tap that reached the button as the account changed: its ids are not the account shown now.
        guard let self, owner != nil, self.model.state.owner == owner else { return }
        self.onCreatePage?(day)
      }
      alert.addAction(create)
      alert.preferredAction = create
      prompt = alert
      present(alert, animated: true)
    }

    // MARK: The account

    /// Another owner than the one last drawn, or none, resets the screen (`accountChanged()`); then it is recorded.
    /// Called by the screen's own `updateProperties` and by the tab bar's; the second to see a change finds it recorded.
    func accountShown(_ owner: String?) {
      if let drawnOwner, owner != drawnOwner { accountChanged() }
      drawnOwner = owner
    }

    /// Another account, or none: today's ten from the top, nothing of the last account's held while hidden, and its
    /// prompt dismissed. It may run while the screen is off its window, its view not even loaded (the tab bar's reset).
    private func accountChanged() {
      accountResets += 1
      if let prompt, prompt.presentingViewController != nil { prompt.dismiss(animated: true) }
      from = nil
      list.collectionView.isHidden = true
      list.apply(CalendarDays.none)
      list.controls = Self.controls(of: CalendarDays.none)
      toTop(animated: false)
      // The reader's part: the lent index, `shown`, the last ask and `appliedOwner`.
      reader.accountChanged()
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
