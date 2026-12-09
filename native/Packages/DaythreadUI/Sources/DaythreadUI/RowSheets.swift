#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The two sheets a to-do's row opens, the repeat editor (§17.5) and the blocker picker (§17.6), for one host screen
  /// (§18.6, D61): their presentation (a popover from the row, adapted to a sheet at compact width), both models and
  /// navigation controllers, closing and UIKit's dismissal, the sends through `AppModel.change` and the keyed intake of
  /// readings. Lifted out of the Tasks screen so the day screen opens the same sheets by the same reviewed rules.
  ///
  /// What stays with the host is handed in as a `Site`: above all `began`, the only code that begins an action, once
  /// per send. No action is held while a sheet is merely up, so the editor's controls stay enabled and its sends start;
  /// this class never calls `model.beginAction` or `model.endAction`. The host keeps its reader, what it asks (with
  /// `sheet` and `sheetsPresented`: a sheet reopened is a new ask), its notice and what that notice is of.
  @MainActor
  final class RowSheets: NSObject, UIAdaptivePresentationControllerDelegate {
    /// Where a popover points: a view of the host and the rect in it, read when the sheet is presented.
    struct Anchor {
      let view: UIView
      let rect: @MainActor () -> CGRect
    }

    /// What a send names and to whom its answer goes.
    struct Sent {
      let taskId: String
      let pageId: String?
      let owner: String
    }

    /// The host's part of every presentation and send.
    struct Site {
      /// Presents and dismisses the sheets; nil once the host has gone.
      let host: @MainActor () -> UIViewController?
      /// Whether the host's readings may start: a sheet is presented only then.
      let inWindow: @MainActor () -> Bool
      /// The page a send for `taskId` names (Tasks: the to-do's `sourcePageId`; the day screen: the page shown).
      let pageId: @MainActor (_ taskId: String) -> String?
      /// Called at each send, once the sheet's own checks passed, before it goes: the only begin of an action. False
      /// sends nothing.
      let began: @MainActor (_ taskId: String) -> Bool
      /// Called with each send's answer, before `answered`: the action begun by `began` ends.
      let ended: @MainActor () -> Void
      /// The answer of a send, to be said with its `Undo` where the host still shows what it was sent under.
      let answered: @MainActor (_ changed: Changed, _ sent: Sent) -> Void
      /// `Not done · your text is kept`, with no `Undo`.
      let sayNotDone: @MainActor () -> Void
      /// The sheet asked changed: the host asks a reading.
      let sheetChanged: @MainActor () -> Void
    }

    let model: AppModel
    private let site: Site

    init(model: AppModel, site: Site) {
      self.model = model
      self.site = site
      super.init()
    }

    /// The sheet whose reading is asked; a change asks a reading, and forgets the reading of the sheet before it at
    /// once.
    var sheet: TasksSheet? {
      didSet {
        guard sheet != oldValue else { return }
        if sheetReading?.sheet != sheet { sheetReading = nil }
        site.sheetChanged()
      }
    }
    /// The last reading handed of the sheet open now, with that sheet and the state it is of (applied, or moved on by
    /// a reading found unchanged); nil with no sheet, and until the open sheet's first reading is applied.
    private(set) var sheetReading: (sheet: TasksSheet, reading: TasksSheetReading, readAt: ReadAt)?
    /// The repeat editor up (or going), and its navigation controller while presented.
    var repeatEditor: RepeatEditorModel?
    weak var repeatNavigation: UINavigationController?
    /// The blocker picker up, and its navigation controller while presented.
    var blockerPicker: BlockerPickerModel?
    weak var blockerNavigation: UINavigationController?
    /// The sheets presented so far, either: part of what the host asks, so a sheet reopened is a new ask.
    var sheetsPresented = 0
    /// How many times `dismissAll()` ran: `Done` sends once its sheet has gone only when none ran meanwhile.
    private(set) var dismissals = 0

    // MARK: Presenting

    /// The editor of `taskId` under `owner`, filled with `value` as of the published number `shownAt`; held until a
    /// reading at or past `awaiting` is handed. False, presenting nothing, when `present` refuses.
    @discardableResult
    func presentRepeatEditor(
      taskId: String, owner: String, value: RepeatEditor.Value, shownAt: Int, awaiting: Int?, anchor: Anchor
    ) -> Bool {
      let editor = RepeatEditorModel(
        taskId: taskId, owner: owner, value: value, shownAt: shownAt, awaiting: awaiting,
        actionIsOut: { [model] in model.actionIsOut })
      editor.onEdit = { [weak self, weak editor] edit in
        guard let self, let editor else { return }
        sendRepeat(edit, editor: editor)
      }
      let controller = RepeatEditorController(editor: editor)
      controller.onDone = { [weak self] in self?.closeRepeatEditor() }
      let navigation = UINavigationController(rootViewController: controller)
      guard present(navigation, anchor: anchor) else { return false }
      repeatEditor = editor
      repeatNavigation = navigation
      sheet = .repeatEditor(taskId: taskId)
      return true
    }

    /// The picker of `taskId` under `owner`, titled `subtitle`: an empty list at once, filled when its first reading
    /// lands (R3). False, presenting nothing, when `present` refuses.
    @discardableResult
    func presentBlockerPicker(taskId: String, owner: String, subtitle: String, anchor: Anchor) -> Bool {
      let picker = BlockerPickerModel(taskId: taskId, owner: owner)
      let controller = BlockerPickerViewController(model: picker, subtitle: subtitle)
      controller.onDone = { [weak self] in self?.closeBlockerPicker() }
      let navigation = UINavigationController(rootViewController: controller)
      guard present(navigation, anchor: anchor) else { return false }
      blockerPicker = picker
      blockerNavigation = navigation
      sheet = .blockerPicker(taskId: taskId)
      return true
    }

    /// A sheet presented from the anchor: a popover at regular width; at compact width UIKit adapts it to a sheet,
    /// which leaves the host in its window (a full-screen presentation would end its readings, and the hold with
    /// them). False, presenting nothing, while the host presents something, an action is out or the host is off its
    /// window.
    func present(_ navigation: UINavigationController, anchor: Anchor) -> Bool {
      guard let host = site.host(), host.presentedViewController == nil, !model.actionIsOut, site.inWindow() else {
        return false
      }
      navigation.navigationBar.prefersLargeTitles = false
      navigation.modalPresentationStyle = .popover
      if let popover = navigation.popoverPresentationController {
        popover.sourceView = anchor.view
        popover.sourceRect = anchor.rect()
        let sheet = popover.adaptiveSheetPresentationController
        sheet.detents = [.medium(), .large()]
        // At the accessibility sizes neither sheet fits the medium detent (Questions 12, 1e.3b's Questions 16).
        sheet.selectedDetentIdentifier =
          host.traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .large : .medium
        sheet.prefersGrabberVisible = true
      }
      navigation.presentationController?.delegate = self
      host.present(navigation, animated: true)
      sheetsPresented += 1
      return true
    }

    // MARK: Closing

    /// The editor's `Done`: a pending `Every` taken, the sheet dismissed, that edit sent once it has gone (at once when
    /// nothing presents it any more). Not sent when `dismissAll()` ran meanwhile (an account going away and back
    /// inside the dismissal), nor when another editor is up by then.
    func closeRepeatEditor() {
      guard let editor = repeatEditor else { return }
      let navigation = repeatNavigation
      let pending = editor.endEditingEvery()
      forgetRepeatEditor()
      let dismissed = dismissals
      let sendPending = { [weak self] in
        guard let self, let pending, dismissals == dismissed, repeatEditor == nil else { return }
        sendRepeat(pending, editor: editor)
      }
      if let presenting = navigation?.presentingViewController {
        presenting.dismiss(animated: true, completion: sendPending)
      } else {
        sendPending()
      }
    }

    /// The picker's `Done`: what he changed taken and the picker forgotten first, so a dismissal UIKit reports late
    /// finds no picker (1e.3b's Review Focus 2); the change sent once the sheet has gone (at once when nothing presents
    /// it any more), not when `dismissAll()` ran meanwhile, nor when another picker is up by then.
    func closeBlockerPicker() {
      guard let picker = blockerPicker else { return }
      let navigation = blockerNavigation
      let change = picker.change
      forgetBlockerPicker()
      let dismissed = dismissals
      let sendChange = { [weak self] in
        guard let self, let change, dismissals == dismissed, blockerPicker == nil else { return }
        sendLinks(change, picker: picker)
      }
      if let presenting = navigation?.presentingViewController {
        presenting.dismiss(animated: true, completion: sendChange)
      } else {
        sendChange()
      }
    }

    /// A swipe down or a tap outside (UIKit has dismissed it): the picker's change sent, or the editor's pending
    /// `Every`; the sheet forgotten first.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
      if let picker = blockerPicker, presentationController.presentedViewController === blockerNavigation {
        let change = picker.change
        forgetBlockerPicker()
        if let change { sendLinks(change, picker: picker) }
        return
      }
      guard let editor = repeatEditor, presentationController.presentedViewController === repeatNavigation else {
        return
      }
      let pending = editor.endEditingEvery()
      forgetRepeatEditor()
      if let pending { sendRepeat(pending, editor: editor) }
    }

    /// Both sheets dismissed from code, nothing sent or said, and the sheet and its reading forgotten (another
    /// account drawn, or the host's page gone). A `Done` whose sheet is still going sends nothing either.
    func dismissAll() {
      dismissBlockerPicker()
      dismissRepeatEditor()
      dismissals += 1
      sheet = nil
      sheetReading = nil
    }

    /// Dismissed from code, animated (UIKit tells no delegate then), and forgotten; nothing sent. Safe with no editor
    /// up and with the host's view not loaded.
    func dismissRepeatEditor() {
      guard let navigation = repeatNavigation else {
        forgetRepeatEditor()
        return
      }
      forgetRepeatEditor()
      navigation.presentingViewController?.dismiss(animated: true)
    }

    /// Dismissed from code, animated (UIKit tells no delegate then), and forgotten; nothing sent or said. Safe with no
    /// picker up and with the host's view not loaded.
    func dismissBlockerPicker() {
      let navigation = blockerNavigation
      forgetBlockerPicker()
      navigation?.presentingViewController?.dismiss(animated: true)
    }

    private func forgetRepeatEditor() {
      repeatEditor = nil
      repeatNavigation = nil
      sheet = nil
    }

    /// The open sheet is forgotten only when it is the picker's: called with no picker up, the editor's stands.
    private func forgetBlockerPicker() {
      blockerPicker = nil
      blockerNavigation = nil
      if case .blockerPicker = sheet { sheet = nil }
    }

    // MARK: Readings

    /// A reading's sheet part, made under `owner` at `readAt`, kept only when it was asked for the sheet open now: a
    /// reading out when the sheet changed or closed returns with the last one's, whose value (nil included) is not
    /// the open sheet's. Nil (no sheet part) is applied to nothing.
    func read(_ reading: TasksSheetReading?, for asked: TasksSheet, owner: String?, at readAt: ReadAt) {
      guard let reading, let sheet, asked == sheet else { return }
      sheetReading = (sheet, reading, readAt)
      switch sheet {
      case .repeatEditor: repeatEditorRead(reading, at: readAt)
      case .blockerPicker: blockerPickerRead(reading, of: owner, at: readAt)
      }
    }

    /// A reading found the workspace unchanged: when the shown reading was asked for the sheet open now
    /// (`shownAskedFor`), that sheet's reading stands, now of `readAt`.
    func moved(to readAt: ReadAt, shownAskedFor: TasksSheet?) {
      guard let sheetReading, sheetReading.sheet == sheet, shownAskedFor == sheet else { return }
      self.sheetReading = (sheetReading.sheet, sheetReading.reading, readAt)
      switch sheetReading.sheet {
      case .repeatEditor: repeatEditorRead(nil, at: readAt)
      // Found unchanged: the reading the picker's list shows stands.
      case .blockerPicker: break
      }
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

    // MARK: Sending

    /// The editor's own guard (§17.9): the owner it was made under, by code units as every owner check of the sheets,
    /// no action out (both silent: another account's choice, and a race the held controls make unreachable), a copy
    /// shown (else said). 1e.3b's Questions 13.
    func sheetStartable(owner: String) -> Bool {
      guard model.state.owner?.hasSameCodeUnits(as: owner) == true, !model.actionIsOut else { return false }
      guard model.state.workspace != nil else {
        site.sayNotDone()
        return false
      }
      return true
    }

    /// One change: the rule after `edit` built from the rule the form shows (nothing predicted; nil sends nothing),
    /// begun by the site, sent and waited for, naming the site's page so his words are saved first; the answer handed
    /// to the editor while it is the one up, then to the site.
    func sendRepeat(_ edit: RepeatEditor.Edit, editor: RepeatEditorModel) {
      let today = model.today
      let taskId = editor.taskId
      guard let rule = RepeatEditor.ruleAfter(editor.value.repeat, edit, today: today),
        sheetStartable(owner: editor.owner), site.began(taskId)
      else { return }
      editor.sent(rule)
      let owner = editor.owner
      let pageId = site.pageId(taskId)
      let command = Command.setTodoRepeat(taskId: taskId, repeat: rule, today: today, at: model.now())
      Task { [weak self, model] in
        let changed = await model.change(
          command, taskId: taskId, notOvertaking: pageId, owner: owner,
          notice: { receipt in
            // An `already-applied` answer has no receipt: the words of the rule sent, which the server stored as sent.
            guard let message = receipt?.objectValue?["message"]?.stringValue, !message.isEmpty else {
              return RepeatEditor.notice(rule)
            }
            return message
          },
          still: { [weak self] in self?.stillRepeatable(taskId, owner: owner, editor: editor) ?? false })
        guard let self else { return }
        site.ended()
        if repeatEditor === editor { editor.answered(changed) }
        site.answered(changed, Sent(taskId: taskId, pageId: pageId, owner: owner))
      }
    }

    /// Read once his words are handed over: the same account, the to-do open in the drawn workspace, and with words or
    /// a repeat (a to-do with no words can't repeat; one that repeats can still be turned off).
    private func stillRepeatable(_ taskId: String, owner: String, editor: RepeatEditorModel) -> Bool {
      guard model.state.owner?.hasSameCodeUnits(as: owner) == true, let task = model.workspace?.task(taskId),
        task.status == .open
      else {
        return false
      }
      return RepeatEditor.menuLabel(rule: editor.value.repeat?.rule, title: task.title) != nil
    }

    /// His change, begun by the site, sent and waited for, naming the site's page so his words are saved first.
    /// Another account's is dropped in silence; with no copy, or the site refusing to begin (a race no path reaches,
    /// §17.6), `Not done · your text is kept`, since his picks are lost otherwise.
    private func sendLinks(_ change: BlockerPicker.Change, picker: BlockerPickerModel) {
      let owner = picker.owner
      guard model.state.owner?.hasSameCodeUnits(as: owner) == true else { return }
      let taskId = picker.taskId
      guard model.state.workspace != nil, site.began(taskId) else { return site.sayNotDone() }
      let pageId = site.pageId(taskId)
      let command = Command.linkTasks(taskId: taskId, add: change.add, remove: change.remove, at: model.now())
      // The one added's title, from the reading the picker shows: the words of an answer with no receipt.
      let addedTitle = change.add.count == 1 ? Self.title(of: change.add[0], in: picker.value) : nil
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
            guard self != nil, model.state.owner?.hasSameCodeUnits(as: owner) == true else { return false }
            return model.workspace?.task(taskId) != nil
          })
        guard let self else { return }
        site.ended()
        site.answered(changed, Sent(taskId: taskId, pageId: pageId, owner: owner))
      }
    }

    private static func title(of taskId: String, in value: BlockerPicker.Value?) -> String? {
      value?.options.first { $0.taskId.hasSameCodeUnits(as: taskId) }?.words
    }
  }
#endif
