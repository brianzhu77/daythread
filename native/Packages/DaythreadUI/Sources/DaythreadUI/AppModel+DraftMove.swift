import DaythreadCore
import DaythreadSync
import Foundation

/// What a move from the draft came to (§14.5, §14.6).
public enum MoveActed: Sendable, Equatable {
  /// The server did it: the notice's words (`DraftMove.movedNotice`), and the operation its Undo undoes.
  case moved(text: String, operationId: String)
  /// `DraftMove.notMovedLater` / `.notMovedElsewhere`.
  case refused(text: String)
  /// Offline, failed, not sent, another account, his words not saved, or today changed: `Not done · your text is kept`.
  case notDone
}

extension AppModel {
  /// §14.5: hands his words over (today unchanged since the call, else `.notDone`), sends `snooze-draft` with the ticket,
  /// `pageId` not overtaken, and words the answer from the state that holds it (`DraftMove.moved`, then `movedNotice` with
  /// `left` the ticket's to-dos less those moved). A refusal reads `DraftMove.refusal(_:)`, else `.notDone`.
  public func snooze(_ ticket: DraftTicket, to date: LocalDate, pageId: String, owner: String) async -> MoveActed {
    let today = today
    // A ticket with no to-do has nothing the server could move (the notice offers no `Move to` for it).
    guard !ticket.seen.isEmpty, await handOverHisWords(owner: owner), self.today == today else { return .notDone }
    let command = Command.snoozeDraft(ticket: ticket, pageId: pageId, date: date, today: today)
    switch await engine.perform(action: command, expectedOwner: owner, notOvertaking: pageId) {
    case .applied(let answer):
      // Read from the state that holds the answer, not a newer one that arrived before this resumed.
      // With no copy in it, nothing can be read of what moved (as `decide`'s skip reads its ticket).
      guard let held = await stateReached(answer.published, madeUnder: owner), let workspace = held.workspace
      else { return .notDone }
      let moved = DraftMove.moved(ticket, to: date, by: answer.operationId, in: workspace.dayDraft(of: pageId))
      let text = DraftMove.movedNotice(moved: moved, date: date, left: DraftMove.left(ticket: ticket, moved: moved))
      return .moved(text: text, operationId: answer.operationId)
    case .refused(let reason):
      return DraftMove.refusal(reason).map { .refused(text: $0) } ?? .notDone
    case .offline, .signedOut, .notSent:
      return .notDone
    }
  }
}
