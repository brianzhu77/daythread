#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The signed-in app: the system's tab bar, with its default appearance, holding four of the web's places and the
  /// system's search tab (`native-phase-1.md` §6). Today holds the day screen, Tasks the Tasks screen, Calendar the
  /// Calendar screen; a place not built yet says so.
  @MainActor
  final class AppTabBarController: UITabBarController, UITabBarControllerDelegate {
    private let model: AppModel
    let dayScreen: DayViewController
    /// Made with the tab bar, as the day screen is, so the Tasks tab's reselect rule reaches it (§15.7).
    let tasksScreen: TasksViewController
    /// Made with the tab bar, so its reselect rule reaches it and it can open a day on the Today tab (§16.3, §16.5).
    let calendarScreen: CalendarViewController
    private let todayTab: UITab
    private let tasksTab: UITab
    private let calendarTab: UITab

    init(model: AppModel) {
      self.model = model
      dayScreen = DayViewController(model: model)
      tasksScreen = TasksViewController(model: model)
      calendarScreen = CalendarViewController(model: model)
      let navigation = UINavigationController(rootViewController: dayScreen)
      let tasksNavigation = UINavigationController(rootViewController: tasksScreen)
      tasksNavigation.navigationBar.prefersLargeTitles = true
      let calendarNavigation = UINavigationController(rootViewController: calendarScreen)
      calendarNavigation.navigationBar.prefersLargeTitles = true
      let places = AppTabs.places(today: model.today)
      let today = places[0]
      todayTab = UITab(title: today.title, image: UIImage(systemName: today.symbol), identifier: today.id) { _ in
        navigation
      }
      let tasks = places[1]
      tasksTab = UITab(title: tasks.title, image: UIImage(systemName: tasks.symbol), identifier: tasks.id) { _ in
        tasksNavigation
      }
      let calendar = places[2]
      calendarTab = UITab(title: calendar.title, image: UIImage(systemName: calendar.symbol), identifier: calendar.id) {
        _ in calendarNavigation
      }
      super.init(nibName: nil, bundle: nil)
      let others = places.dropFirst(3).map { place in
        UITab(title: place.title, image: UIImage(systemName: place.symbol), identifier: place.id) { _ in
          NotInTheAppYetViewController(title: place.title, symbol: place.symbol)
        }
      }
      // The system draws its search tab apart, the round button at the end of the bar, where the web has its round
      // Search button; it does so only while the bar has room, which is why there are four places (see `AppTabs`).
      let search = UISearchTab { _ in NotInTheAppYetViewController(title: "Search", symbol: "magnifyingglass") }
      tabs = [todayTab, tasksTab, calendarTab] + others + [search]
      delegate = self
      // Set here, not in the screen's init: the closure names the tab bar, which exists only from `super.init`.
      calendarScreen.onOpenDay = { [weak self] day in self?.openDay(day) }
      calendarScreen.onCreatePage = { [weak self] day in self?.createPage(day) }
      tasksScreen.onOpenLine = { [weak self] day, blockId in self?.openLine(blockId, on: day) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// UIKit calls this again when `model.today` changes (the Today tab shows the day of the month) and when
    /// `model.drawnOwner` does: Tasks and the Calendar are reset for another account at once, whichever tab is shown,
    /// since a screen off its window does not update itself (§17.3). The reset rides on this update, which UIKit runs
    /// only while the tab bar's view is in a window: every presentation the app makes today keeps it there, and a
    /// full-screen presentation over the tab bar would delay the reset to its dismissal.
    override func updateProperties() {
      super.updateProperties()
      let symbol = AppTabs.places(today: model.today)[0].symbol
      todayTab.image = UIImage(systemName: symbol)
      let owner = model.drawnOwner
      tasksScreen.accountShown(owner)
      calendarScreen.accountShown(owner)
    }

    /// A day opened from the Calendar: shown on the Today tab, in place, by the day screen's own change of day (D30).
    /// A tab set from code asks no delegate, so the Today tab's "back to today" rule does not run for it.
    func openDay(_ day: LocalDate) {
      selectedTab = todayTab
      dayScreen.open(day == model.today ? nil : day)
    }

    /// `Create page` in the Calendar's prompt (D32): the day opens at once and its page is made there, by the day
    /// screen's own `Create page` path; the day screen decides from the day's content now, so a page made meanwhile
    /// is only opened.
    func createPage(_ day: LocalDate) {
      openDay(day)
      dayScreen.createPage(on: day)
    }

    /// A Tasks row's `Blocked by` line (§17.7): the Today tab first, which makes Tasks disappear and never the day
    /// screen, so nothing clears the jump set after; the day screen takes it at its first draw in its window.
    func openLine(_ blockId: String, on day: LocalDate) {
      selectedTab = todayTab
      dayScreen.openLine(blockId, on: day)
    }

    // MARK: UITabBarControllerDelegate

    /// The web's Today tab is `/`: it goes back to today from another day, and tapped again on today, to the top. The
    /// Tasks tab tapped again while shown goes to the top, and at the top to `Today` (D2); the Calendar tab the same,
    /// to the top, then to today's ten days (D31).
    func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
      if tab === tasksTab {
        if selectedTab === tasksTab { tasksScreen.reselected() }
        return true
      }
      if tab === calendarTab {
        if selectedTab === calendarTab { calendarScreen.reselected() }
        return true
      }
      guard tab === todayTab else { return true }
      if dayScreen.shownDate != nil {
        dayScreen.open(nil)
      } else if selectedTab === todayTab {
        dayScreen.scrollToTop()
      }
      return true
    }
  }

  /// A place the app does not have yet: its symbol, its name, and that it is not here yet. Nothing to press.
  @MainActor
  final class NotInTheAppYetViewController: UIViewController {
    private let place: String
    private let symbol: String

    init(title: String, symbol: String) {
      place = title
      self.symbol = symbol
      super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
      super.viewDidLoad()
      view.backgroundColor = .systemBackground
      var configuration = UIContentUnavailableConfiguration.empty()
      configuration.image = UIImage(systemName: symbol)
      configuration.text = place
      configuration.secondaryText = "Not in the app yet"
      contentUnavailableConfiguration = configuration
    }
  }
#endif
