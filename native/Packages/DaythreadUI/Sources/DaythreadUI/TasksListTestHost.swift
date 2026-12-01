#if DEBUG && canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// TEMPORARY, a Debug build only: a test host for `TasksListUITests`, which goes with slice 1e.1's Task 11 (that
  /// task moves the UI tests onto the real Tasks screen and deletes this file, `AppDelegate.Launch` and the switch in
  /// `SceneDelegate`). A Tasks list of four to-dos on Thursday 2026-11-26, shown in place of the app when the process
  /// is launched with the argument `-DaythreadTasksListTestHost YES` (the argument domain only, never a stored
  /// default). Only a UI test can open a swipe by a drag and read what the app hands VoiceOver (a hosted unit test gets
  /// no accessibility tree from SwiftUI). With it on, `AppDelegate` never starts or makes the model (no store opened,
  /// no engine made, no server asked) and `SceneDelegate` never builds `RootViewController`. A tick holds its row done;
  /// a choice is reported, never run. Its last report is the label `TasksListTestHost.report`; the toolbar's `Read`
  /// reports the first row's accessibility elements, walked as VoiceOver walks a container.
  public enum TasksListTestHost {
    public static var isOn: Bool {
      isOn(arguments: UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain))
    }

    /// Whether launch arguments (the argument domain's values) turn the host on: `-DaythreadTasksListTestHost YES`.
    public static func isOn(arguments: [String: Any]) -> Bool {
      (arguments["DaythreadTasksListTestHost"] as? String).map { ($0 as NSString).boolValue } ?? false
    }

    @MainActor
    public static func makeScreen() -> UIViewController {
      UINavigationController(rootViewController: TasksListTestHostViewController())
    }
  }

  @MainActor
  private final class TasksListTestHostViewController: UIViewController {
    private let list = TasksList()
    private let report = UILabel()
    private var lists: TaskLists?

    override func viewDidLoad() {
      super.viewDidLoad()
      view.backgroundColor = .systemBackground
      list.collectionView.frame = view.bounds
      list.collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.addSubview(list.collectionView)
      report.text = "none"
      report.numberOfLines = 0
      report.font = .preferredFont(forTextStyle: .caption2)
      report.accessibilityIdentifier = "TasksListTestHost.report"
      report.backgroundColor = .secondarySystemBackground
      report.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(report)
      NSLayoutConstraint.activate([
        report.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
        report.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
        report.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      ])
      // In the toolbar, not the navigation bar, where the system folds items into an overflow button named `More`,
      // the swipe's own action's name.
      toolbarItems = [UIBarButtonItem(title: "Read", primaryAction: UIAction { [weak self] _ in self?.read() })]
      list.onTick = { [weak self] taskId in
        guard let self else { return }
        list.state.held[taskId] = .done
        say("ticked \(taskId)")
      }
      list.onChoose = { [weak self] item, choice, _ in self?.say("chose \(choice.title) on \(item.taskId)") }
      guard let world = (try? JSON.parse(Self.world)).flatMap(Workspace.init), let today = LocalDate("2026-11-26")
      else {
        say("no world")
        return
      }
      let made = TaskLists.of(.today, in: world, index: TodoIndex(world, ancestry: true), today: today, holding: [])
      lists = made
      list.apply(made)
    }

    override func viewWillAppear(_ animated: Bool) {
      super.viewWillAppear(animated)
      navigationController?.setToolbarHidden(false, animated: false)
    }

    private func say(_ text: String) {
      report.text = text
      report.accessibilityLabel = text
    }

    private func read() {
      guard let first = lists?.sections.first?.rows.first,
        let path = list.dataSource.indexPath(for: .row(first.id)), let cell = list.collectionView.cellForItem(at: path)
      else {
        say("a11y no cell")
        return
      }
      let found = Self.elements(in: cell)
      let parts = found.map { element in
        let actions = (element.accessibilityCustomActions ?? []).map(\.name).joined(separator: ";")
        return "\(element.accessibilityLabel ?? "")=\(element.accessibilityValue ?? ""){\(actions)}"
      }
      say("a11y \(found.count) | " + parts.joined(separator: " | "))
    }

    /// An element ends the walk; a container's listed elements, its counted ones, or a view's subviews, in order.
    private static func elements(in object: NSObject) -> [NSObject] {
      if let view = object as? UIView, view.isHidden { return [] }
      if object.accessibilityElementsHidden { return [] }
      if object.isAccessibilityElement { return [object] }
      var children: [NSObject] = []
      if let listed = object.accessibilityElements as? [NSObject] {
        children = listed
      } else {
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
          children = (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
        } else if let view = object as? UIView {
          children = view.subviews
        }
      }
      return children.flatMap { elements(in: $0) }
    }

    private static let world = #"""
      {"revision":1,"timezone":"UTC","tasks":[
      {"id":"pack","title":"Pack the bag","status":"open","paused":false,"deadlineOn":null,"attentionOn":null},
      {"id":"bank","title":"Call the bank","status":"open","paused":false,"deadlineOn":"2026-11-26","attentionOn":null},
      {"id":"bins","title":"Take out the bins","status":"open","paused":false,"deadlineOn":null,"attentionOn":null},
      {"id":"ferns","title":"Water the ferns","status":"open","paused":false,"deadlineOn":null,"attentionOn":null}],
      "pages":[{"id":"day:2026-11-26","type":"daily","date":"2026-11-26","title":"","document":"[{\"id\":\"a\",\"type\":\"task\",\"props\":{\"taskId\":\"pack\",\"role\":\"plan\"},\"children\":[]},{\"id\":\"b\",\"type\":\"task\",\"props\":{\"taskId\":\"bank\",\"role\":\"plan\"},\"children\":[]},{\"id\":\"c\",\"type\":\"task\",\"props\":{\"taskId\":\"bins\",\"role\":\"plan\"},\"children\":[]},{\"id\":\"d\",\"type\":\"task\",\"props\":{\"taskId\":\"ferns\",\"role\":\"plan\"},\"children\":[]}]"}]}
      """#
  }
#endif
