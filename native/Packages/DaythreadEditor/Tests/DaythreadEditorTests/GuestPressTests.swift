#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// A finger on a guest row as the list takes it. A hosted test cannot make a touch; this asks the list's delegate what
  /// UIKit asks it, in the order a touch does: whether to highlight the row when the finger comes down, whether to select
  /// it when the finger lifts, and then selects it and says so, as the end of a touch does.
  @MainActor
  enum ListPress {
    /// The list the cell is drawn in, and where.
    private static func place(of cell: UICollectionViewCell) -> (list: UICollectionView, indexPath: IndexPath)? {
      guard let list = cell.superview as? UICollectionView, let indexPath = list.indexPath(for: cell) else { return nil }
      return (list, indexPath)
    }

    /// A finger down on the row: true when the list would highlight it.
    static func press(_ cell: UICollectionViewCell) -> Bool {
      guard let (list, indexPath) = place(of: cell) else { return false }
      return list.delegate?.collectionView?(list, shouldHighlightItemAt: indexPath) == true
    }

    /// The finger lifted on the row: true when the list selected it (and told its delegate).
    static func letGo(_ cell: UICollectionViewCell) -> Bool {
      guard let (list, indexPath) = place(of: cell) else { return false }
      return letGo(at: indexPath, in: list)
    }

    /// A finger down on whatever row is at `indexPath`.
    static func press(at indexPath: IndexPath, in list: UICollectionView) -> Bool {
      list.delegate?.collectionView?(list, shouldHighlightItemAt: indexPath) == true
    }

    /// The finger lifted on whatever row is at `indexPath` now.
    static func letGo(at indexPath: IndexPath, in list: UICollectionView) -> Bool {
      guard list.delegate?.collectionView?(list, shouldSelectItemAt: indexPath) == true else { return false }
      list.selectItem(at: indexPath, animated: false, scrollPosition: [])
      list.delegate?.collectionView?(list, didSelectItemAt: indexPath)
      return true
    }
  }

  private func openTodo(_ id: String) -> JSONValue {
    var object = JSONObject()
    object["id"] = .string(id)
    object["title"] = .string("A to-do")
    object["status"] = .string("open")
    object["paused"] = .bool(false)
    object["deadlineOn"] = .null
    object["attentionOn"] = .null
    return .object(object)
  }

  private func todoRow(_ id: String, _ taskId: String, _ words: String, children: [Block] = []) -> Block {
    var props = JSONObject()
    props["taskId"] = .string(taskId)
    return Block(
      id: id, type: "task", props: props, content: .array(words.isEmpty ? [] : [run(words)]), children: children)
  }

  /// The page of `GuestTapTests`: a heading `TODO`, a to-do `t1` with `n1` nested under it, an empty to-do `t2`, a
  /// bullet `b1`, a heading `Notes`, the lines `p1`…`p40`.
  private func dayBlocks() -> [Block] {
    [
      block("h1", "heading", ["level": .number("1")], text: "TODO"),
      todoRow("t1", "k1", "Call Mom", children: [block("n1", "paragraph", text: "Ask about the card")]),
      todoRow("t2", "k2", ""),
      block("b1", "bulletListItem", text: "A bullet of his"),
      block("h2", "heading", ["level": .number("1")], text: "Notes"),
    ] + (1...40).map { block("p\($0)", "paragraph", text: "Line \($0)") }
  }

  private let dayTasks = [openTodo("k1"), openTodo("k2")]

  /// The fold after `b1`, tapped as a whole.
  private let fold = GuestRow(
    id: "f1", place: .after(lineID: "b1"), kind: .line, words: "2 more open", detail: "", spokenKind: "", actions: [],
    tap: GuestRow.Tap(id: "toggle", disclosure: .folded))

  /// A suggestion after `t1`: only buttons, no tap.
  private let suggestion = GuestRow(
    id: "g1", place: .after(lineID: "t1"), kind: .todo, words: "Fix the bike", detail: "", spokenKind: "Suggestion",
    actions: [
      GuestRow.Action(id: "apply", symbol: "checkmark", label: "Apply Fix the bike", spokenName: "Apply"),
      GuestRow.Action(id: "skip", symbol: "xmark", label: "Skip Fix the bike", spokenName: "Skip"),
    ])

  extension OnScreen {
    /// A guest row tapped as a whole answers a press with the list's own highlight, and nothing stays selected (Task 4
    /// of 1d.3a).
    @MainActor
    @Suite struct GuestPressTests {
      private func item(_ name: String, in screen: Screen) throws -> ListItem {
        _ = screen.list
        let wanted: ListItem = name.hasPrefix("guest:") ? .guest(String(name.dropFirst(6))) : .line(name)
        return try #require(screen.controller.orderedItems.first { $0 == wanted }, "\(name) is not listed")
      }

      private func cell(_ name: String, in screen: Screen) throws -> UICollectionViewCell {
        let wanted = try item(name, in: screen)
        let index = try #require(screen.controller.orderedItems.firstIndex(of: wanted))
        return try screen.cell(index)
      }

      private func guestCell(_ id: String, in screen: Screen) throws -> GuestRowCell {
        try #require(try cell("guest:\(id)", in: screen) as? GuestRowCell, "guest \(id) has no cell")
      }

      /// The cell's background colour as its configuration resolves it for `state`.
      private func background(
        _ configuration: UIBackgroundConfiguration?, for state: UICellConfigurationState, tint: UIColor
      ) -> UIColor? {
        configuration?.updated(for: state).resolvedBackgroundColor(for: tint).resolvedColor(with: state.traitCollection)
      }

      @Test func a_guest_with_a_tap_draws_the_systems_highlight() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([fold])
        let cell = try guestCell("f1", in: screen)
        #expect(ListPress.press(cell), "the list does not highlight the fold")

        for style in [UIUserInterfaceStyle.light, .dark] {
          var resting = cell.configurationState
          resting.traitCollection = resting.traitCollection.modifyingTraits { $0.userInterfaceStyle = style }
          resting.isHighlighted = false
          resting.isSelected = false
          var pressed = resting
          pressed.isHighlighted = true
          let system = UIBackgroundConfiguration.listCell()
          let drawn = background(cell.backgroundConfiguration, for: pressed, tint: cell.tintColor)
          #expect(drawn != nil, "\(style): the fold has no background configuration")
          #expect(drawn == background(system, for: pressed, tint: cell.tintColor), "\(style): not the system's highlight")
          #expect(
            background(cell.backgroundConfiguration, for: resting, tint: cell.tintColor)
              == background(system, for: resting, tint: cell.tintColor), "\(style): not the system's resting background")
          #expect(drawn != background(cell.backgroundConfiguration, for: resting, tint: cell.tintColor), "\(style): no highlight")
        }
      }

      @Test func a_press_reports_the_tap_and_leaves_nothing_selected() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([fold])
        let cell = try guestCell("f1", in: screen)
        #expect(ListPress.press(cell))
        #expect(ListPress.letGo(cell))
        #expect(used == ["f1:toggle"])
        #expect(screen.wait { screen.list.indexPathsForSelectedItems?.isEmpty ?? true }, "the fold stayed selected")
        #expect(!cell.isSelected)
        #expect(used == ["f1:toggle"], "reported more than once")
      }

      @Test func a_line_is_never_highlighted_or_selected() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([fold])
        for name in ["t1", "p3", "h2"] {
          #expect(!screen.controller.takesPress(try item(name, in: screen)), "\(name) takes a press")
          let line = try cell(name, in: screen)
          #expect(!ListPress.press(line), "\(name) is highlighted")
          #expect(!ListPress.letGo(line), "\(name) is selected")
        }
        #expect(screen.list.indexPathsForSelectedItems?.isEmpty ?? true)
      }

      @Test func a_guest_with_only_buttons_is_never_highlighted() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([suggestion, fold])
        #expect(!screen.controller.takesPress(.guest("g1")))
        let cell = try guestCell("g1", in: screen)
        #expect(!ListPress.press(cell), "the suggestion is highlighted")
        #expect(!ListPress.letGo(cell), "the suggestion is selected")
        #expect(used.isEmpty)
        let apply = try #require(cell.button(symbol: "checkmark"))
        apply.sendActions(for: .primaryActionTriggered)
        #expect(used == ["g1:apply"])
      }

      @Test func a_held_guest_is_never_highlighted() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([fold])

        screen.controller.pausesRowActions = true
        screen.window.layoutIfNeeded()
        #expect(!screen.controller.takesPress(.guest("f1")), "paused")
        let paused = try guestCell("f1", in: screen)
        #expect(!ListPress.press(paused), "paused, the fold is highlighted")
        #expect(!ListPress.letGo(paused), "paused, the fold is selected")
        screen.controller.pausesRowActions = false

        screen.controller.actingRow = "f1"
        screen.window.layoutIfNeeded()
        #expect(!screen.controller.takesPress(.guest("f1")), "acting")
        let acting = try guestCell("f1", in: screen)
        #expect(!ListPress.press(acting), "acting, the fold is highlighted")
        #expect(!ListPress.letGo(acting), "acting, the fold is selected")
        #expect(used.isEmpty)
      }

      @Test func the_keyboard_stays_with_his_line_through_a_press() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var changes = 0
        screen.controller.onChange = { _, _ in changes += 1 }
        screen.controller.setGuestRows([fold])
        let line = try screen.focus(try #require(screen.controller.orderedItems.firstIndex(of: .line("p3"))))
        let cell = try guestCell("f1", in: screen)
        #expect(ListPress.press(cell))
        #expect(ListPress.letGo(cell))
        _ = screen.wait(0.3) { false }
        #expect(line.isFirstResponder, "the press took the keyboard from his line")
        #expect(screen.controller.focusedLine === line)
        #expect(changes == 0)
      }

      @Test func a_guest_no_longer_drawn_reports_nothing() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([fold])
        let cell = try guestCell("f1", in: screen)
        let list = screen.list
        let indexPath = try #require(list.indexPath(for: cell))
        #expect(ListPress.press(cell))
        screen.controller.setGuestRows([])
        _ = screen.list
        #expect(!ListPress.letGo(at: indexPath, in: list), "the list selected where the guest was")
        // The cell as it was, its tap reported late: the guest is no longer drawn.
        cell.rowWasTapped()
        #expect(used.isEmpty)
        #expect(screen.list.indexPathsForSelectedItems?.isEmpty ?? true)
      }

      /// The list's focus (Mac Catalyst, a hardware keyboard, Full Keyboard Access) goes where its press goes: never to a
      /// line's cell, whose text view is what takes the keyboard.
      @Test func a_lines_cell_is_never_focused() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([suggestion, fold])
        let list = screen.list
        func focusable(_ name: String) throws -> Bool {
          let wanted: ListItem = name.hasPrefix("guest:") ? .guest(String(name.dropFirst(6))) : .line(name)
          let index = try #require(screen.controller.orderedItems.firstIndex(of: wanted), "\(name) is not listed")
          return list.delegate?.collectionView?(list, canFocusItemAt: IndexPath(item: index, section: 0)) == true
        }
        #expect(try !focusable("t1"), "a line")
        #expect(try !focusable("p3"), "a line")
        #expect(try !focusable("guest:g1"), "a guest with only buttons")
        #expect(try focusable("guest:f1"), "a guest tapped whole")
        screen.controller.pausesRowActions = true
        #expect(try !focusable("guest:f1"), "a held guest")
      }

      /// A snapshot between the finger coming down and lifting puts another guest with a tap where it came down: the
      /// lift reports nothing, not the other guest's tap.
      @Test func a_press_that_ends_on_another_guest_reports_nothing() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([fold])
        let list = screen.list
        let index = try #require(screen.controller.orderedItems.firstIndex(of: .guest("f1")))
        let indexPath = IndexPath(item: index, section: 0)
        #expect(ListPress.press(at: indexPath, in: list))

        let other = GuestRow(
          id: "f2", place: .after(lineID: "b1"), kind: .line, words: "3 more open", detail: "", spokenKind: "",
          actions: [], tap: GuestRow.Tap(id: "toggle", disclosure: .folded))
        screen.controller.setGuestRows([other])
        _ = screen.list
        #expect(screen.controller.orderedItems[index] == .guest("f2"), "the other guest is where the press began")
        _ = ListPress.letGo(at: indexPath, in: list)
        #expect(used.isEmpty, "reported \(used)")
        #expect(screen.wait { list.indexPathsForSelectedItems?.isEmpty ?? true })

        // A press that begins on it is its own.
        #expect(ListPress.press(at: indexPath, in: list))
        #expect(ListPress.letGo(at: indexPath, in: list))
        #expect(used == ["f2:toggle"])
      }

      /// A press that ended with no tap (slid off, cancelled, a scroll) is forgotten: a later selection with no press (the
      /// keyboard's) of another guest put at that place is that guest's.
      @Test func an_abandoned_press_is_forgotten() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([fold])
        let list = screen.list
        let index = try #require(screen.controller.orderedItems.firstIndex(of: .guest("f1")))
        let indexPath = IndexPath(item: index, section: 0)
        #expect(ListPress.press(at: indexPath, in: list))
        list.delegate?.collectionView?(list, didUnhighlightItemAt: indexPath)

        let other = GuestRow(
          id: "f2", place: .after(lineID: "b1"), kind: .line, words: "3 more open", detail: "", spokenKind: "",
          actions: [], tap: GuestRow.Tap(id: "toggle", disclosure: .folded))
        screen.controller.setGuestRows([other])
        _ = screen.list
        #expect(screen.controller.orderedItems[index] == .guest("f2"))
        #expect(ListPress.letGo(at: indexPath, in: list))
        #expect(used == ["f2:toggle"], "reported \(used)")
      }

      @Test func voiceover_activation_is_the_cells() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([fold])
        let cell = try guestCell("f1", in: screen)
        #expect(cell.accessibilityActivate())
        #expect(used == ["f1:toggle"])
        #expect(screen.list.indexPathsForSelectedItems?.isEmpty ?? true, "activation selected the row")
      }
    }
  }
#endif
