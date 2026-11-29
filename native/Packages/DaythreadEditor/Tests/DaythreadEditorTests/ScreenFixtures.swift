#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// Counts the times the keyboard goes down. The notification is the whole app's, and comes a turn after the line
  /// that lost the keyboard, so every other window (an earlier test's) is made to give the keyboard up first.
  @MainActor
  final class KeyboardWatch {
    private(set) var droppedWhileTyping = 0
    private var observer: NSObjectProtocol?

    init(_ screen: Screen) {
      let others = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        .filter { $0 !== screen.window }
      for window in others {
        window.endEditing(true)
        window.isHidden = true
      }
      _ = screen.wait(0.5) { false }
      observer = NotificationCenter.default.addObserver(
        forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main
      ) { [weak self] _ in MainActor.assumeIsolated { self?.droppedWhileTyping += 1 } }
    }

    isolated deinit {
      if let observer { NotificationCenter.default.removeObserver(observer) }
    }
  }

  /// A page being edited, in a window, as he sees it.
  @MainActor
  struct Screen {
    let window: UIWindow
    let controller: DocumentViewController

    /// A page of `blocks` shown for editing in a window of its own.
    ///
    /// With `today`, the page is that day's page and is in the workspace, beside `pages`, so its to-dos' rows draw
    /// their facts; `day` makes it another day's page instead; `rest` adds the workspace's other top-level fields
    /// (`todoRepeats`, `links`).
    static func editing(
      _ blocks: [Block], tasks: [JSONValue] = [], width: CGFloat = 390, height: CGFloat = 844, safeArea: CGFloat = 0,
      category: UIContentSizeCategory = .large, today: String? = nil, day: String? = nil, pages: [Page] = [],
      rest: [(String, JSONValue)] = []
    ) throws -> Screen {
      let controller = DocumentViewController()
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
      window.traitOverrides.preferredContentSizeCategory = category
      window.rootViewController = controller
      window.makeKeyAndVisible()
      controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: safeArea, bottom: 0, right: safeArea)
      controller.view.layoutIfNeeded()
      if let today {
        let date = day ?? today
        let page = try makePage(blocks, id: "day:\(date)", date: date, type: "daily")
        controller.today = LocalDate(today)
        controller.edit(page: page, in: try makeWorkspace(pages: [page] + pages, tasks: tasks, rest: rest))
      } else {
        controller.edit(page: try makePage(blocks), in: try makeWorkspace(tasks: tasks, rest: rest))
      }
      return Screen(window: window, controller: controller)
    }

    var list: UICollectionView {
      let list = controller.view as! UICollectionView
      list.layoutIfNeeded()
      return list
    }

    func cell(_ item: Int) throws -> UICollectionViewCell {
      try #require(list.cellForItem(at: IndexPath(item: item, section: 0)))
    }

    /// The text view that holds a row's words.
    func line(_ item: Int) throws -> LineTextView {
      try #require((try cell(item) as? LineBlockCell)?.line, "row \(item) has no text view")
    }

    /// Puts the caret in a row's line at `offset` (its end when nil).
    @discardableResult
    func focus(_ item: Int, at offset: Int? = nil) throws -> LineTextView {
      let line = try line(item)
      #expect(line.becomeFirstResponder())
      line.selectedRange = NSRange(location: offset ?? (line.text as NSString).length, length: 0)
      return line
    }

    /// Whether any view of the window has the keyboard: a line, or anything the screen holds it with.
    var holdsKeyboard: Bool {
      func holds(_ view: UIView) -> Bool { view.isFirstResponder || view.subviews.contains(where: holds) }
      return holds(window)
    }

    /// The page's blocks as the screen has them now.
    func blocks() throws -> [Block] {
      Document.blocks(try #require(controller.document))
    }

    /// Each top-level block's words, in order.
    func words() throws -> [String] {
      try blocks().map { InlineContent($0.content).plain }
    }

    /// Lets the run loop turn until `condition` holds, for what the system does after a turn (the keyboard, an
    /// animated scroll). Synchronous, so no other test runs on the main actor meanwhile.
    ///
    /// `seconds` are of the run loop's own turns, not of the clock: CI's simulator holds the main thread for seconds
    /// at a time, and a turn that long counts as one step, since what is waited for happens in the turns after it.
    /// For the same reason a wait never ends on a held turn: it takes one more. By the clock it still ends after
    /// `waitCeiling`.
    func wait(_ seconds: TimeInterval = 5, until condition: () -> Bool) -> Bool {
      var left = seconds
      var held = false
      let ceiling = Date().addingTimeInterval(Self.waitCeiling)
      while !condition(), left > 0 || held, Date() < ceiling {
        let began = Date()
        RunLoop.current.run(until: began.addingTimeInterval(Self.waitStep))
        let took = Date().timeIntervalSince(began)
        held = took > Self.waitStep * 2
        left -= min(took, Self.waitStep)
      }
      return condition()
    }

    private static let waitStep: TimeInterval = 0.05
    private static let waitCeiling: TimeInterval = 120

    /// The hardware key command a line answers to for `input` with `modifiers`.
    func keyCommand(_ line: LineTextView, _ input: String, _ modifiers: UIKeyModifierFlags = []) throws -> UIKeyCommand {
      try #require(
        line.keyCommands?.first { $0.input == input && $0.modifierFlags == modifiers },
        "the line has no key command for \(input)")
    }

    /// Whether the line takes the key itself (true) or leaves it to the system's own behaviour.
    func takesKey(_ line: LineTextView, _ input: String, _ modifiers: UIKeyModifierFlags = []) throws -> Bool {
      let command = try keyCommand(line, input, modifiers)
      return line.canPerformAction(try #require(command.action), withSender: command)
    }

    /// A hardware key, as the system sends it to the line when the line takes it.
    func press(_ line: LineTextView, _ input: String, _ modifiers: UIKeyModifierFlags = []) throws {
      let command = try keyCommand(line, input, modifiers)
      line.perform(command.action, with: command)
    }
  }
#endif
