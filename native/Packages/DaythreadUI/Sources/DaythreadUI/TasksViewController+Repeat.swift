#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The repeat editor over the Tasks screen (§17.5): presented filled from the reading shown, each change sent from
  /// here as a Tasks action is (the gate, `acting`, the notice and its `Undo`), the form handed every reading of its
  /// to-do and every answer, closed when its to-do is no longer open or the account changes.
  extension TasksViewController: UIAdaptivePresentationControllerDelegate {
    /// The editor of the item's to-do, its first value from the shown reading's index (an index lookup and one walk,
    /// no search), under the account shown; held until a reading of the state drawn now is handed when the shown
    /// reading is older. A to-do not open in that reading presents nothing and says `Not done · your text is kept`.
    /// Nothing while something is presented or an action is out (the gate, silent).
    func presentRepeatEditor(for itemID: TaskLists.ItemID) {
      guard !model.actionIsOut, presentedViewController == nil else { return }
      let taskId = itemID.taskId
      guard model.state.workspace != nil, let owner = model.state.owner, appliedOwner == owner, let shown = reader.shown,
        let value = RepeatEditor.Value.of(
          taskId: taskId, index: shown.index, today: model.today,
          weekStartsOnMonday: shown.from.workspace.weekStartsOnMonday)
      else { return sayNotDone() }
      let now = readAtNow
      let editor = RepeatEditorModel(
        taskId: taskId, owner: owner, value: value, shownAt: shown.readAt.published,
        awaiting: shown.readAt == now ? nil : now.published, actionIsOut: { [model] in model.actionIsOut })
      editor.onEdit = { [weak self, weak editor] edit in
        guard let self, let editor else { return }
        sendRepeat(edit, editor: editor)
      }
      let controller = RepeatEditorController(editor: editor)
      controller.onDone = { [weak self] in self?.closeRepeatEditor() }
      let navigation = UINavigationController(rootViewController: controller)
      guard presentSheet(navigation, for: itemID) else { return }
      repeatEditor = editor
      repeatNavigation = navigation
      sheet = .repeatEditor(taskId: taskId)
    }

    /// A sheet of this screen presented for the item's row: a popover from the row at regular width; at compact width
    /// UIKit adapts it to a sheet, which leaves this screen in its window (a full-screen presentation would end its
    /// readings, and the hold with them). False, presenting nothing, while something is presented, an action is out or
    /// the screen is off its window.
    func presentSheet(_ navigation: UINavigationController, for itemID: TaskLists.ItemID) -> Bool {
      guard presentedViewController == nil, !model.actionIsOut, inWindow else { return false }
      navigation.navigationBar.prefersLargeTitles = false
      navigation.modalPresentationStyle = .popover
      if let popover = navigation.popoverPresentationController {
        popover.sourceView = list.collectionView
        popover.sourceRect = anchorRect(of: itemID)
        let sheet = popover.adaptiveSheetPresentationController
        sheet.detents = [.medium(), .large()]
        // At the accessibility sizes neither sheet fits the medium detent (Questions 12, 1e.3b's Questions 16).
        sheet.selectedDetentIdentifier =
          traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .large : .medium
        sheet.prefersGrabberVisible = true
      }
      navigation.presentationController?.delegate = self
      present(navigation, animated: true)
      sheetsPresented += 1
      return true
    }

    /// The sheet's `Done`: a pending `Every` taken, the sheet dismissed, that edit sent once it has gone (at once when
    /// nothing presents it any more). Not sent when the account changed meanwhile, even back to the editor's own (an
    /// account going away and back inside the dismissal), nor when another editor is up by then.
    func closeRepeatEditor() {
      guard let editor = repeatEditor else { return }
      let navigation = repeatNavigation
      let pending = editor.endEditingEvery()
      forgetRepeatEditor()
      let resets = accountResets
      let sendPending = { [weak self] in
        guard let self, let pending, accountResets == resets, repeatEditor == nil else { return }
        sendRepeat(pending, editor: editor)
      }
      if let presenting = navigation?.presentingViewController {
        presenting.dismiss(animated: true, completion: sendPending)
      } else {
        sendPending()
      }
    }

    /// A swipe down or a tap outside (UIKit has dismissed it): the picker's change sent (`blockerPickerDismissed`), or
    /// the editor's pending `Every`; the sheet forgotten.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
      if blockerPickerDismissed(presentationController) { return }
      guard let editor = repeatEditor, presentationController.presentedViewController === repeatNavigation else {
        return
      }
      let pending = editor.endEditingEvery()
      forgetRepeatEditor()
      if let pending { sendRepeat(pending, editor: editor) }
    }

    /// The editor's own guard (§17.9): the owner it was made under, no action out (both silent: another account's
    /// choice, and a race the held controls make unreachable), a copy shown (else said). Questions 13.
    func sheetStartable(owner: String) -> Bool {
      guard model.state.owner == owner, !model.actionIsOut else { return false }
      guard model.state.workspace != nil else {
        sayNotDone()
        return false
      }
      return true
    }

    /// One change: the rule after `edit` built from the rule the form shows (nothing predicted; nil sends nothing),
    /// sent and waited for as a Tasks action, naming the to-do's own page so his words are saved first; the answer
    /// handed to the editor while it is the one up, and said in the notice under its account while the screen shows.
    func sendRepeat(_ edit: RepeatEditor.Edit, editor: RepeatEditorModel) {
      let today = model.today
      guard let sent = RepeatEditor.ruleAfter(editor.value.repeat, edit, today: today),
        sheetStartable(owner: editor.owner), model.beginAction(for: self)
      else { return }
      editor.sent(sent)
      // The command about to go takes the server's slot: an Undo of the action before would be refused.
      screenNotice.notice.withdrawUndo()
      noticeOf = nil
      let taskId = editor.taskId
      let owner = editor.owner
      acting = taskId
      let pageId = model.workspace?.task(taskId)?.sourcePageId
      let command = Command.setTodoRepeat(taskId: taskId, repeat: sent, today: today, at: model.now())
      let view = selectedView
      Task { [weak self, model] in
        let changed = await model.change(
          command, taskId: taskId, notOvertaking: pageId, owner: owner,
          notice: { receipt in
            // An `already-applied` answer has no receipt: the words of the rule sent, which the server stored as sent.
            guard let message = receipt?.objectValue?["message"]?.stringValue, !message.isEmpty else {
              return RepeatEditor.notice(sent)
            }
            return message
          },
          still: { [weak self] in self?.stillRepeatable(taskId, owner: owner, editor: editor) ?? false })
        guard let self else { return }
        model.endAction(for: self)
        acting = nil
        if repeatEditor === editor { editor.answered(changed) }
        guard model.state.owner == owner, inWindow else { return }
        if let offer = screenNotice.say(changed.acted) {
          noticeOf = Acted(taskId: taskId, view: view, pageId: pageId, owner: owner, operationId: offer.operationId)
        }
      }
    }

    /// Read once his words are handed over: the same account, the to-do open in the drawn workspace, and with words or
    /// a repeat (a to-do with no words can't repeat; one that repeats can still be turned off).
    private func stillRepeatable(_ taskId: String, owner: String, editor: RepeatEditorModel) -> Bool {
      guard model.state.owner == owner, let task = model.workspace?.task(taskId), task.status == .open else {
        return false
      }
      return RepeatEditor.menuLabel(rule: editor.value.repeat?.rule, title: task.title) != nil
    }

    /// A reading of the editor's to-do handed (applied, `value`; or moved on, nil): nil value closes it.
    func repeatEditorRead(_ reading: TasksSheetReading?, at readAt: ReadAt) {
      guard let editor = repeatEditor, sheet == .repeatEditor(taskId: editor.taskId) else { return }
      switch reading {
      case nil:
        editor.shown(at: readAt.published)
      case .repeatEditor(let value?):
        editor.show(value, at: readAt.published)
      case .repeatEditor(nil):
        // Ticked, cancelled or removed elsewhere: nothing sent, nothing said (the web's `over`).
        dismissRepeatEditor()
      case .blockerPicker:
        // Another sheet's reading: the guard above keeps it from here.
        break
      }
    }

    /// Dismissed from code, animated (UIKit tells no delegate then), and forgotten; nothing sent. Safe with no editor
    /// up and with the view not loaded.
    func dismissRepeatEditor() {
      guard let navigation = repeatNavigation else {
        forgetRepeatEditor()
        return
      }
      forgetRepeatEditor()
      navigation.presentingViewController?.dismiss(animated: true)
    }

    private func forgetRepeatEditor() {
      repeatEditor = nil
      repeatNavigation = nil
      sheet = nil
    }
  }
#endif
