#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The blocker picker over the Tasks screen (§17.6): presented at once from the reading shown, under this screen's
  /// checks; presented, read and sent by `RowSheets` (§18.6), one `link-tasks` on any way out with what he changed,
  /// begun and ended as a Tasks action by the sheets' site; closed from code it sends nothing. The rest forwards to
  /// `sheets`, by the names the Tasks tests use.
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
      sheets.presentBlockerPicker(taskId: taskId, owner: owner, subtitle: subtitle, anchor: sheetAnchor(of: itemID))
    }

    func closeBlockerPicker() { sheets.closeBlockerPicker() }

    func blockerPickerRead(_ reading: TasksSheetReading?, of owner: String?, at readAt: ReadAt) {
      sheets.blockerPickerRead(reading, of: owner, at: readAt)
    }

    func dismissBlockerPicker() { sheets.dismissBlockerPicker() }
  }
#endif
