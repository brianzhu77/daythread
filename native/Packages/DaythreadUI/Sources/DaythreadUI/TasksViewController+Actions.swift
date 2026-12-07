#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// A Tasks row's actions (§15.6): each sent and waited for as the strip's are, the notice and its `Undo`.
  ///
  /// Every guard between a choice and a send says `Not done · your text is kept`, but one: a choice the app-wide gate
  /// refuses while another action is out, which is silent, as on the day page (where a row's actions are drawn held
  /// only while the day screen's own action is out). An account changed under an action or a calendar says nothing
  /// either: what was chosen was another account's.
  extension TasksViewController {
    /// What the notice shown is of: the to-do and the list it was chosen in, the page its command did not overtake
    /// (`pageNamed`'s: today's or the target day's live page, the to-do's own only when that day has none; nil: none),
    /// the account it was made under, and the operation its `Undo` undoes.
    struct Acted: Equatable {
      let taskId: String
      let view: TaskLists.View
      let pageId: String?
      let owner: String
      let operationId: String
    }

    /// What a choice sends: `plan-task` for a day, or the day row's `not-today`.
    private enum Sending {
      case plan(LocalDate)
      case notToday
    }

    /// An item of a row's menu, swipe, context menu, custom actions or repeat mark (`TasksList.onChoose`); `madeFor` the
    /// lists' today. `Repeat…` presents the repeat editor (`presentRepeatEditor(for:)`), `Blocked by…` the blocker
    /// picker (`presentBlockerPicker(for:)`).
    func choose(_ item: RowMenu.Item, on itemID: TaskLists.ItemID, madeFor: LocalDate) {
      guard let owner = startable(itemID.taskId) else { return }
      let today = model.today
      // A menu left open across the account's midnight holds days worded for the day before.
      guard madeFor == today, list.lists?.today == today else { return sayNotDone() }
      // A menu left open keeps its items through a redraw: the row may have left the list, or its menu changed.
      guard let lists = list.lists, let shownRow = lists.row(itemID), Self.offers(lists.menu(of: shownRow), item)
      else { return sayNotDone() }
      switch item.action {
      case .bringToToday, .notToday:
        // The first group's item stands for whether the to-do is planned today, as the row showed it.
        let plannedToday = shownRow.menuKey.plannedToday
        let sending: Sending = item.action == .notToday ? .notToday : .plan(today)
        send(sending, itemID, plannedToday: plannedToday, owner: owner, today: today)
      case .move(let day):
        send(.plan(day), itemID, plannedToday: nil, owner: owner, today: today)
      case .pickDate:
        presentCalendar(for: itemID)
      case .planForTodayButton, .cancel, .restore:
        // Never in a Tasks row's menu.
        sayNotDone()
      case .editRepeat:
        presentRepeatEditor(for: itemID)
      case .pickBlockers:
        presentBlockerPicker(for: itemID)
      }
    }

    /// Whether the row's menu now still offers `item`: the third group's items by their action alone, since their words
    /// are live (`Repeat · Every week…` changes with the rule, `Blocked by 2…` with the links, while the menu is open,
    /// §17.4's R6); every other item whole, title included (a menu made for another today holds other days under the
    /// same actions).
    private static func offers(_ menu: RowMenu, _ item: RowMenu.Item) -> Bool {
      let byActionAlone = item.action == .editRepeat || item.action == .pickBlockers
      return menu.groups.contains { group in
        group.items.contains { offered in
          byActionAlone ? offered.action == item.action : offered == item
        }
      }
    }

    /// The swipe's `More`: the system's action sheet with the menu's `more` items (`Another day`'s, then `Repeat…` after
    /// `Pick date…`, D49) and `Cancel`; a popover from the row's trailing square on a wide screen.
    func presentMore(_ itemID: TaskLists.ItemID) {
      guard startable(itemID.taskId) != nil else { return }
      guard let lists = list.lists, let shown = lists.row(itemID) else { return sayNotDone() }
      let rowMenu = lists.menu(of: shown)
      let owner = model.state.owner
      let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
      for item in rowMenu.more {
        sheet.addAction(
          UIAlertAction(title: item.title, style: item.destructive ? .destructive : .default) { [weak self] _ in
            self?.choseInSheet(item, on: itemID, owner: owner)
          })
      }
      sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
      if let popover = sheet.popoverPresentationController {
        popover.sourceView = list.collectionView
        popover.sourceRect = anchorRect(of: itemID)
      }
      present(sheet, animated: true)
    }

    /// An item of `More`'s sheet, through the list's one entry point; `choose` checks that the row still offers it (the
    /// sheet keeps the items it was made with).
    private func choseInSheet(_ item: RowMenu.Item, on itemID: TaskLists.ItemID, owner: String?) {
      // Made for another account: nothing of it is this one's to act on, or to speak of.
      guard model.state.owner == owner else { return }
      list.perform(item, on: itemID)
    }

    /// `Pick date…`: the system's calendar, nothing selected, today the first day; a day picked is sent once the
    /// calendar has gone (nothing is presented then, as a send requires), cancelling sends nothing. Anchored on the
    /// row's trailing square, or the middle of the list when the row is not drawn.
    private func presentCalendar(for itemID: TaskLists.ItemID) {
      let owner = model.state.owner
      let picker = DayCalendar.picker(
        selected: nil, notBefore: model.today, in: model.workspace,
        contentSize: traitCollection.preferredContentSizeCategory,
        anchor: .view(list.collectionView, anchorRect(of: itemID)),
        onPick: { [weak self] day in
          self?.dismiss(animated: true) { [weak self] in
            // The calendar keeps the account it was made for (1d.3b's M1).
            guard let self, self.model.state.owner == owner else { return }
            self.picked(day, for: itemID)
          }
        })
      present(picker, animated: true)
    }

    /// A day picked: today and the to-do are read again, since the calendar can stay open for as long as he likes.
    private func picked(_ day: LocalDate, for itemID: TaskLists.ItemID) {
      guard let owner = startable(itemID.taskId) else { return }
      let today = model.today
      guard !(day < today) else { return sayNotDone() }
      send(.plan(day), itemID, plannedToday: nil, owner: owner, today: today)
    }

    /// The row's trailing square, or a point in the middle of the list's visible part when the row is not drawn.
    func anchorRect(of itemID: TaskLists.ItemID) -> CGRect {
      let bounds = list.collectionView.bounds
      return list.sourceRect(of: itemID) ?? CGRect(x: bounds.midX, y: bounds.midY, width: 0, height: 0)
    }

    /// The account an action on `taskId` may start under now; nil when it may not, said: silent only for the gate.
    private func startable(_ taskId: String) -> String? {
      guard !model.actionIsOut else { return nil }
      guard presentedViewController == nil, held[taskId] == nil, model.state.workspace != nil,
        let owner = model.state.owner
      else {
        sayNotDone()
        return nil
      }
      return owner
    }

    /// The page a command writing on `day` for `taskId` must not overtake: that day's live page (`DayContent`, the day
    /// screen's reading), whose unsaved words a command landing first could double or undo a row under; with none, the
    /// to-do's own page (`sourcePageId`), so a to-do whose save is behind is not acted on before the server knows it;
    /// nil when it has neither. One page only: the engine guards one (`notOvertaking: String?`).
    func pageNamed(onDay day: LocalDate, taskId: String) -> String? {
      guard let workspace = model.workspace else { return nil }
      if case .page(let page) = DayContent.content(for: day, today: model.today, in: workspace) { return page.id }
      return workspace.task(taskId)?.sourcePageId
    }

    /// Sends `sending` for the item's to-do and waits for it: the action held for the whole app, the to-do's rows
    /// dimmed, then the notice, under the account it was made under only and while the screen is shown (as the day
    /// screen says an answer only on the page it was made on, `DayViewController.run` and `sendPlan`). The page not
    /// overtaken is `pageNamed`'s. `plannedToday`: for the first group's item, whether the to-do was planned today as
    /// the row showed it.
    private func send(
      _ sending: Sending, _ itemID: TaskLists.ItemID, plannedToday: Bool?, owner: String, today: LocalDate
    ) {
      let taskId = itemID.taskId
      guard model.workspace?.task(taskId) != nil else { return sayNotDone() }
      let day: LocalDate
      switch sending {
      case .plan(let planned): day = planned
      case .notToday: day = today
      }
      let pageId = pageNamed(onDay: day, taskId: taskId)
      guard model.beginAction(for: self) else { return }
      // The command about to go takes the server's slot: an Undo of the action before would be refused.
      screenNotice.notice.withdrawUndo()
      noticeOf = nil
      acting = taskId
      let view = itemID.view
      Task { [weak self, model] in
        let still: @MainActor () -> Bool = { [weak self] in
          self?.stillLists(taskId, in: view, today: today, owner: owner, plannedToday: plannedToday) ?? false
        }
        let acted: RowActed
        switch sending {
        case .plan(let day):
          acted = await model.plan(
            taskId, on: day, notOvertaking: pageId, owner: owner,
            notice: DayFacts.planNotice(date: day, today: today), still: still)
        case .notToday:
          acted = await model.act(
            .notToday, taskId: taskId, pageId: pageId, pageDate: today, owner: owner, still: still)
        }
        guard let self else { return }
        model.endAction(for: self)
        acting = nil
        // Under another account the screen shows that account's lists: nothing of this one's is said there. Nor once
        // he has left the screen: a notice off screen would hold the server's slot for an Undo he cannot see.
        guard model.state.owner == owner, inWindow else { return }
        if let offer = screenNotice.say(acted) {
          noticeOf = Acted(taskId: taskId, view: view, pageId: pageId, owner: owner, operationId: offer.operationId)
        }
      }
    }

    /// Read once his words are handed over: today has not moved on, the account is the same, the list he chose in
    /// still lists the to-do as drawn now, and the first group's item is still the one offered.
    private func stillLists(
      _ taskId: String, in view: TaskLists.View, today: LocalDate, owner: String, plannedToday: Bool?
    ) -> Bool {
      guard model.today == today, model.state.owner == owner, let workspace = model.workspace else { return false }
      // The shown lists' index when they were read at the state drawn now (its published number and replayed records:
      // no workspace is compared on the main actor) under this account (`shown` has no owner of its own: it is of
      // `appliedOwner`'s lists, and goes with an account change); else one built now, with no outline: membership
      // needs none.
      let index: TodoIndex
      if let shown, appliedOwner == owner, shown.readAt == readAtNow {
        index = shown.index
        stillIndexesReused += 1
      } else {
        index = TodoIndex(workspace)
        stillIndexesBuilt += 1
      }
      guard
        TaskLists.holds(
          taskId, in: view, workspace: workspace, index: index, today: today, holding: Set(held.keys))
      else { return false }
      guard let plannedToday else { return true }
      return (index.plannedOn(taskId) == today) == plannedToday
    }

    /// The notice's `Undo`: the server's `undo` of the action the notice is of, sent and waited for as the action was,
    /// its to-do's rows dimmed again meanwhile.
    func undo(_ operationId: String) {
      guard !model.actionIsOut, let acted = noticeOf, acted.operationId == operationId else { return }
      noticeOf = nil
      // False when the slot moved on in the turn before: the notice's Undo is withdrawn then, and nothing goes.
      guard screenNotice.take(operationId), model.beginAction(for: self) else { return }
      // Its rows are dimmed where they are still listed; the slot is held while it is out either way.
      acting = acted.taskId
      Task { [weak self, model] in
        let answer = await model.undo(
          operationId, pageId: acted.pageId, owner: acted.owner, refused: RowNotice.cantUndo)
        guard let self else { return }
        model.endAction(for: self)
        acting = nil
        guard model.state.owner == acted.owner, inWindow else { return }
        screenNotice.said(answer)
      }
    }

    /// `Not done · your text is kept`, with no `Undo`.
    func sayNotDone() {
      screenNotice.say(.notDone)
      noticeOf = nil
    }
  }
#endif
