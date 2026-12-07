#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The repeat editor over the Tasks screen (§17.5): presented filled from the reading shown, under this screen's
  /// checks; presented, read and sent by `RowSheets` (§18.6), each send begun and ended as a Tasks action by the sheets'
  /// site. The rest forwards to `sheets`, by the names the Tasks tests use.
  extension TasksViewController {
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
      sheets.presentRepeatEditor(
        taskId: taskId, owner: owner, value: value, shownAt: shown.readAt.published,
        awaiting: shown.readAt == now ? nil : now.published, anchor: sheetAnchor(of: itemID))
    }

    /// A sheet of this screen presented for the item's row (`RowSheets.present`): a popover from the row at regular
    /// width, a sheet at compact width. False, presenting nothing, while something is presented, an action is out or
    /// the screen is off its window.
    func presentSheet(_ navigation: UINavigationController, for itemID: TaskLists.ItemID) -> Bool {
      sheets.present(navigation, anchor: sheetAnchor(of: itemID))
    }

    /// The row's trailing square, read when the sheet is presented (`anchorRect(of:)`).
    func sheetAnchor(of itemID: TaskLists.ItemID) -> RowSheets.Anchor {
      RowSheets.Anchor(view: list.collectionView, rect: { [weak self] in self?.anchorRect(of: itemID) ?? .zero })
    }

    func closeRepeatEditor() { sheets.closeRepeatEditor() }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
      sheets.presentationControllerDidDismiss(presentationController)
    }

    func sheetStartable(owner: String) -> Bool { sheets.sheetStartable(owner: owner) }

    func sendRepeat(_ edit: RepeatEditor.Edit, editor: RepeatEditorModel) { sheets.sendRepeat(edit, editor: editor) }

    func repeatEditorRead(_ reading: TasksSheetReading?, at readAt: ReadAt) {
      sheets.repeatEditorRead(reading, at: readAt)
    }

    func dismissRepeatEditor() { sheets.dismissRepeatEditor() }
  }
#endif
