#if canImport(UIKit)
  import DaythreadCore
  import DaythreadSync
  import Observation
  import UIKit

  /// A screen's notice and its `Undo` (§15.6): what every screen shows the same way. One per screen.
  ///
  /// What only a screen knows stays with it: where an action came from, what its `Undo` sends, what it dims, the
  /// refusal's words.
  @MainActor
  final class ScreenNotice {
    /// The operation the shown `Undo` names, and whether that `Undo` is the server's slot (`.server`, `.snooze`) or not
    /// (a skip's `.reopen`).
    struct Offer: Equatable {
      let operationId: String
      let usesSlot: Bool
    }

    /// The notice, over the screen (on a phone under the status bar, at regular width under the navigation bar).
    let notice: NoticeView
    /// Set by `show`, cleared by `forget` (and by a withdrawal).
    private(set) var offer: Offer?
    /// What it last told the model of its hold of the server's Undo slot (`AppModel.holdUndoSlot`; tests read it).
    private(set) var holdsSlot = false

    private let model: AppModel
    private let actionIsOut: @MainActor () -> Bool
    private let onWithdrawn: @MainActor (String) -> Void

    /// `sleep`: how the notice waits out its time; `voiceOverRunning`: whether it takes VoiceOver as running;
    /// `announce`: how it speaks its words. `actionIsOut`: whether the screen has an action of its own out, which
    /// holds the slot for its round trip; `onWithdrawn`: the offer of that operation was withdrawn because the slot
    /// moved on.
    init(
      model: AppModel, sleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep,
      voiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning },
      announce: @escaping @MainActor (String) -> Void = {
        UIAccessibility.post(notification: .announcement, argument: $0)
      },
      actionIsOut: @escaping @MainActor () -> Bool, onWithdrawn: @escaping @MainActor (String) -> Void
    ) {
      self.model = model
      notice = NoticeView(sleep: sleep, voiceOverRunning: voiceOverRunning, announce: announce)
      self.actionIsOut = actionIsOut
      self.onWithdrawn = onWithdrawn
      notice.onChange = { [weak self] _ in self?.noteSlot() }
    }

    isolated deinit {
      // A screen gone holds no Undo slot: a `set-draft` waiting on it goes.
      if holdsSlot { model.holdUndoSlot(false, for: self) }
    }

    /// Shows `notice` and keeps `offer` (nil clears any offer kept). An offer that uses the slot is followed: once the
    /// model no longer offers it, it leaves the notice for good.
    func show(_ notice: Notice, offering offer: Offer?) {
      self.offer = offer
      self.notice.show(notice)
      if let offer, offer.usesSlot { follow(offer.operationId) }
      // Said after its screen left (an answer that came back meanwhile).
      giveUpUnseenSlotUndo()
    }

    func forget() {
      offer = nil
      noteSlot()
    }

    /// While the notice offers `Undo` for `operationId`, every change that may end it is looked at; once the model no
    /// longer offers it, the offer is forgotten, the screen told, and the `Undo` withdrawn.
    private func follow(_ operationId: String) {
      guard offer?.operationId == operationId, notice.shown?.undoing == operationId else { return }
      let offers = withObservationTracking {
        model.offersUndo(operationId)
      } onChange: { [weak self] in
        // Called before the change is made: it is read again on the main actor's next turn.
        Task { @MainActor in self?.follow(operationId) }
      }
      if !offers {
        forget()
        onWithdrawn(operationId)
        notice.withdrawUndo()
      }
    }

    /// Its screen stopped being shown: an `Undo` with no time limit that uses the server's slot is given up (see
    /// `giveUpUnseenSlotUndo`), and one said until the screen is placed again is given up as it is said.
    func screenLeft() {
      screenShown = false
      giveUpUnseenSlotUndo()
    }

    /// False from `screenLeft()` until `place(in:)`, which each screen calls as it appears.
    private var screenShown = true

    /// An `Undo` that uses the server's slot and has no time limit (VoiceOver keeps it open), while its screen is not
    /// shown, is given up as a withdrawal gives it up, so no slot is held for a button he cannot see; the words stay,
    /// on a timer now. A notice with its timer is left as it is (its time bounds the hold), and an `Undo` that uses no
    /// slot (a skip's, and its `Move to`) blocks nothing and stays.
    private func giveUpUnseenSlotUndo() {
      guard !screenShown, notice.undoHasNoTimeLimit, let offer, offer.usesSlot,
        notice.shown?.undoing == offer.operationId
      else { return }
      forget()
      onWithdrawn(offer.operationId)
      notice.withdrawUndo()
    }

    /// Tells the model whether the server's Undo slot is held here (§13.3): while the screen's action is out, or while
    /// the notice shown offers an `Undo` that uses the slot. A notice whose `Undo` does not use it (a skip's) holds
    /// nothing by itself; but once that Undo is tapped, its `reopen-draft` is an action out, and like any action out it
    /// holds `set-draft` for its round trip.
    func noteSlot() {
      let holds =
        actionIsOut() || offer.map { $0.usesSlot && notice.shown?.undoing == $0.operationId } ?? false
      guard holds != holdsSlot else { return }
      holdsSlot = holds
      model.holdUndoSlot(holds, for: self)
    }

    /// The notice of an action's answer: `.done`'s words with `Undo` while the server would take it (the offer
    /// returned), or `Not done · your text is kept`.
    @discardableResult
    func say(_ acted: RowActed) -> Offer? {
      switch acted {
      case .done(let text, let operationId):
        let offer = model.offersUndo(operationId) ? Offer(operationId: operationId, usesSlot: true) : nil
        show(Notice(text: text, kind: .done, undoing: offer?.operationId), offering: offer)
        return offer
      case .notDone:
        show(Notice(text: RowNotice.notDone, kind: .failed, undoing: nil), offering: nil)
        return nil
      }
    }

    /// An `Undo` tapped: false unless `operationId` is the offer kept. The offer is forgotten, then `committing` runs
    /// (what he composes would take the server's slot before the Undo reached it), and only then is an offer that
    /// uses the slot checked: the button can be tapped in the turn after it stopped being offered, before the
    /// observation withdraws it; then the `Undo` is withdrawn and nothing goes.
    func take(_ operationId: String, committing: () -> Void = {}) -> Bool {
      guard let offer, offer.operationId == operationId else { return false }
      forget()
      committing()
      if offer.usesSlot, !model.offersUndo(operationId) {
        notice.withdrawUndo()
        return false
      }
      return true
    }

    /// An `Undo`'s answer, shown with no offer.
    func said(_ answer: Notice) {
      show(answer, offering: nil)
    }

    /// Over `view`, pinned to its edges: the notice places itself under the safe area's top, and only its surface takes
    /// touches.
    func attach(to view: UIView) {
      notice.frame = view.bounds
      notice.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.addSubview(notice)
    }

    /// On a phone the notice sits under the status bar, over the navigation bar's band (`NoticeView`), so it is held
    /// by the navigation controller's view, above its bar; its place under the bar at regular width is still the
    /// controller's safe area. Called as the controller's view is appearing.
    func place(in controller: UIViewController) {
      screenShown = true
      let host = controller.navigationController?.view ?? controller.view!
      if notice.superview !== host {
        notice.removeFromSuperview()
        notice.frame = host.bounds
        host.addSubview(notice)
        notice.barGuide = host === controller.view ? nil : controller.view.safeAreaLayoutGuide
      } else {
        host.bringSubviewToFront(notice)
      }
    }

    func dismiss() {
      notice.dismiss()
    }
  }
#endif
