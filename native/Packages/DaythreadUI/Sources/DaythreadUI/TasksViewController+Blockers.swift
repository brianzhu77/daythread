#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The blocker picker over the Tasks screen (§17.6): presented at once from the reading shown, its list filled by the
  /// readings of its to-do; nothing sent while it is up. On any way out (`Done`, a swipe down, a tap outside) it sends
  /// one `link-tasks` with what he changed, waited for as a Tasks action is (the gate, `acting`, the notice and its
  /// `Undo`); closed from code (its to-do gone, the account changed) it sends nothing.
  extension TasksViewController {
    /// The picker of the item's to-do, under the account shown, its subtitle from the shown reading's index (one
    /// lookup): an empty list at once, filled when its first reading lands (R3). A to-do not in that reading presents
    /// nothing and says `Not done · your text is kept`. Nothing while something is presented or an action is out (the
    /// gate, silent).
    func presentBlockerPicker(for itemID: TaskLists.ItemID) {
      guard !model.actionIsOut, presentedViewController == nil else { return }
      let taskId = itemID.taskId
      guard model.state.workspace != nil, let owner = model.state.owner,
        appliedOwner?.hasSameCodeUnits(as: owner) == true, let task = reader.shown?.index.task(taskId)
      else { return sayNotDone() }
      // Blank after JavaScript's trim exactly when its search key is empty: the reading's own `Untitled` rule.
      let subtitle = BlockerPicker.key(task.title).isEmpty ? BlockerPicker.untitled : task.title
      let picker = BlockerPickerModel(taskId: taskId, owner: owner)
      let controller = BlockerPickerViewController(model: picker, subtitle: subtitle)
      controller.onDone = { [weak self] in self?.closeBlockerPicker() }
      let navigation = UINavigationController(rootViewController: controller)
      guard presentSheet(navigation, for: itemID) else { return }
      blockerPicker = picker
      blockerNavigation = navigation
      sheet = .blockerPicker(taskId: taskId)
    }

    /// The picker's `Done`: what he changed taken and the picker forgotten first, so a dismissal UIKit reports late
    /// finds no picker (Review Focus 2); the change sent once the sheet has gone (at once when nothing presents it any
    /// more), not when the account changed meanwhile, even back to the picker's own.
    func closeBlockerPicker() {
      guard let picker = blockerPicker else { return }
      let navigation = blockerNavigation
      let change = picker.change
      forgetBlockerPicker()
      let resets = accountResets
      let sendChange = { [weak self] in
        guard let self, let change, accountResets == resets, blockerPicker == nil else { return }
        sendLinks(change, picker: picker)
      }
      if let presenting = navigation?.presentingViewController {
        presenting.dismiss(animated: true, completion: sendChange)
      } else {
        sendChange()
      }
    }

    /// A swipe down or a tap outside (UIKit has dismissed it): the change sent at once, the picker forgotten first.
    /// False when the presentation is not the picker's.
    func blockerPickerDismissed(_ presentationController: UIPresentationController) -> Bool {
      guard let picker = blockerPicker, presentationController.presentedViewController === blockerNavigation else {
        return false
      }
      let change = picker.change
      forgetBlockerPicker()
      if let change { sendLinks(change, picker: picker) }
      return true
    }

    /// A reading of the picker's to-do handed (applied, `value`; or found unchanged, nil), made under `owner`: shown
    /// only while the open sheet is this picker's and the reading is of its account; no to-do of the id closes it.
    func blockerPickerRead(_ reading: TasksSheetReading?, of owner: String?, at readAt: ReadAt) {
      guard let picker = blockerPicker, sheet == .blockerPicker(taskId: picker.taskId),
        owner?.hasSameCodeUnits(as: picker.owner) == true,
        let controller = blockerNavigation?.viewControllers.first as? BlockerPickerViewController
      else { return }
      switch reading {
      case nil:
        // Found unchanged: the reading the list shows stands.
        break
      case .blockerPicker(let value?):
        controller.show(value)
      case .blockerPicker(nil):
        // Removed elsewhere: nothing sent, nothing said.
        dismissBlockerPicker()
      case .repeatEditor:
        // Another sheet's reading: the guard above keeps it from here.
        break
      }
    }

    /// Dismissed from code, animated (UIKit tells no delegate then), and forgotten; nothing sent or said. Safe with no
    /// picker up and with the view not loaded.
    func dismissBlockerPicker() {
      let navigation = blockerNavigation
      forgetBlockerPicker()
      navigation?.presentingViewController?.dismiss(animated: true)
    }

    /// His change, sent and waited for as a Tasks action, naming the to-do's own page so his words are saved first;
    /// said in the notice under its account while the screen shows. Another account's is dropped in silence; with no
    /// copy, or the gate refusing (a race no path reaches, §17.6), `Not done · your text is kept`, since his picks are
    /// lost otherwise.
    func sendLinks(_ change: BlockerPicker.Change, picker: BlockerPickerModel) {
      let owner = picker.owner
      guard model.state.owner?.hasSameCodeUnits(as: owner) == true else { return }
      guard model.state.workspace != nil, model.beginAction(for: self) else { return sayNotDone() }
      // The command about to go takes the server's slot: an Undo of the action before would be refused.
      screenNotice.notice.withdrawUndo()
      noticeOf = nil
      let taskId = picker.taskId
      acting = taskId
      let pageId = model.workspace?.task(taskId)?.sourcePageId
      let command = Command.linkTasks(taskId: taskId, add: change.add, remove: change.remove, at: model.now())
      // The one added's title, from the reading the picker shows: the words of an answer with no receipt.
      let addedTitle = change.add.count == 1 ? Self.title(of: change.add[0], in: picker.value) : nil
      let view = selectedView
      Task { [weak self, model] in
        let changed = await model.change(
          command, taskId: taskId, notOvertaking: pageId, owner: owner,
          notice: { receipt in
            // An `already-applied` answer has no receipt: the server's words for the change sent.
            guard let message = receipt?.objectValue?["message"]?.stringValue, !message.isEmpty else {
              return BlockerPicker.notice(change, addedTitle: addedTitle)
            }
            return message
          },
          still: { [weak self] in
            guard let self, model.state.owner?.hasSameCodeUnits(as: owner) == true else { return false }
            return model.workspace?.task(taskId) != nil
          })
        guard let self else { return }
        model.endAction(for: self)
        acting = nil
        guard model.state.owner?.hasSameCodeUnits(as: owner) == true, inWindow else { return }
        if let offer = screenNotice.say(changed.acted) {
          noticeOf = Acted(taskId: taskId, view: view, pageId: pageId, owner: owner, operationId: offer.operationId)
        }
      }
    }

    private static func title(of taskId: String, in value: BlockerPicker.Value?) -> String? {
      value?.options.first { $0.taskId.hasSameCodeUnits(as: taskId) }?.words
    }

    /// The open sheet is forgotten only when it is the picker's: called with no picker up, the editor's stands.
    private func forgetBlockerPicker() {
      blockerPicker = nil
      blockerNavigation = nil
      if case .blockerPicker = sheet { sheet = nil }
    }
  }
#endif
