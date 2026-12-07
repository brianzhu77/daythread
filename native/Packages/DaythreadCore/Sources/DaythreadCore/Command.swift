import Foundation

/// The actions the client sends, as the JSON values the server reads. Keys are written in the order the web app
/// writes them, so a stored action and a rebuilt one are the same text.
public enum Command {
  /// `today` is left out when nil.
  public static func taskStatus(taskId: String, status: TodoTask.Status, today: LocalDate?) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("task-status")
    action["taskId"] = .string(taskId)
    action["status"] = .string(status.rawValue)
    if let today { action["today"] = .string(today.value) }
    return .object(action)
  }

  /// `at` is written as `Date.toISOString()` does, in UTC with milliseconds; `singleDeleteIds` is left out when empty.
  public static func saveEditor(
    pageId: String, expectedContent: String, document: String, singleDeleteIds: [String], today: LocalDate,
    at: Date
  ) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("save-editor")
    action["pageId"] = .string(pageId)
    action["expectedContent"] = .string(expectedContent)
    action["document"] = .string(document)
    if !singleDeleteIds.isEmpty { action["singleDeleteIds"] = .array(singleDeleteIds.map { .string($0) }) }
    action["today"] = .string(today.value)
    action["at"] = .string(isoTime(at))
    return .object(action)
  }

  /// `{ type, taskId, repeat, today, at }` (`todo-repeat.tsx:73`); `repeat` is `null` for off; `at` as `isoTime`.
  public static func setTodoRepeat(taskId: String, repeat: RepeatEditor.Sent, today: LocalDate, at: Date) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("set-todo-repeat")
    action["taskId"] = .string(taskId)
    action["repeat"] = `repeat`.json
    action["today"] = .string(today.value)
    action["at"] = .string(isoTime(at))
    return .object(action)
  }

  /// `{ type, taskId, add, remove, at }` (`blockers.tsx:72`); `at` as `isoTime`.
  public static func linkTasks(taskId: String, add: [String], remove: [String], at: Date) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("link-tasks")
    action["taskId"] = .string(taskId)
    action["add"] = .array(add.map { .string($0) })
    action["remove"] = .array(remove.map { .string($0) })
    action["at"] = .string(isoTime(at))
    return .object(action)
  }

  private static func isoTime(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: date)
  }

  public static func ensureDay(_ date: LocalDate) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("ensure-day")
    action["date"] = .string(date.value)
    return .object(action)
  }

  public static func restoreBatch(trashId: String) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("restore-batch")
    action["trashId"] = .string(trashId)
    return .object(action)
  }

  /// `from` is the day of the page the row is on, and is left out when nil: a row brought to today from a past day
  /// stays there as history.
  public static func planTask(taskId: String, date: LocalDate, from: LocalDate?, today: LocalDate) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("plan-task")
    action["taskId"] = .string(taskId)
    action["date"] = .string(date.value)
    if let from { action["from"] = .string(from.value) }
    action["today"] = .string(today.value)
    return .object(action)
  }

  /// `date` is the day of the page the row is on; `onlyThisDay` is always sent, as the web sends it.
  public static func notToday(taskId: String, date: LocalDate) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("not-today")
    action["taskId"] = .string(taskId)
    action["date"] = .string(date.value)
    action["onlyThisDay"] = .bool(true)
    return .object(action)
  }

  /// `{ type, pageId, itemIds, today }` (`applyDraftAction`; the app sends no `edits`).
  /// The caller must not send an empty `itemIds`: the server's reader requires at least one.
  public static func applyDraft(pageId: String, itemIds: [String], today: LocalDate) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("apply-draft")
    action["pageId"] = .string(pageId)
    action["itemIds"] = .array(itemIds.map { .string($0) })
    action["today"] = .string(today.value)
    return .object(action)
  }

  /// The caller must not send an empty `itemIds`: the server's reader requires at least one.
  public static func skipDraft(pageId: String, itemIds: [String]) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("skip-draft")
    action["pageId"] = .string(pageId)
    action["itemIds"] = .array(itemIds.map { .string($0) })
    return .object(action)
  }

  /// `seen` keeps the ticket's order, and a day that is nil is written as `null`. The caller must not send a ticket
  /// with empty `itemIds`: the server's reader requires at least one.
  public static func reopenDraft(_ ticket: DraftTicket, pageId: String) -> JSONValue {
    var seen = JSONObject()
    for entry in ticket.seen { seen[entry.itemId] = entry.plannedOn.map { .string($0.value) } ?? .null }
    var action = JSONObject()
    action["type"] = .string("reopen-draft")
    action["pageId"] = .string(pageId)
    action["itemIds"] = .array(ticket.itemIds.map { .string($0) })
    action["skippedBy"] = .string(ticket.skippedBy)
    action["seen"] = .object(seen)
    return .object(action)
  }

  /// `{ type, pageId, itemIds, date, today, skippedBy, seen }` (`snoozeDraftAction`); `seen` as `reopenDraft` writes it.
  /// The caller sends a ticket with at least one to-do (`seen` not empty).
  public static func snoozeDraft(ticket: DraftTicket, pageId: String, date: LocalDate, today: LocalDate) -> JSONValue {
    var seen = JSONObject()
    for entry in ticket.seen { seen[entry.itemId] = entry.plannedOn.map { .string($0.value) } ?? .null }
    var action = JSONObject()
    action["type"] = .string("snooze-draft")
    action["pageId"] = .string(pageId)
    action["itemIds"] = .array(ticket.itemIds.map { .string($0) })
    action["date"] = .string(date.value)
    action["today"] = .string(today.value)
    action["skippedBy"] = .string(ticket.skippedBy)
    action["seen"] = .object(seen)
    return .object(action)
  }

  /// `{ type, pageId, itemId, date, today }` (`moveDraftAction`).
  public static func moveDraft(pageId: String, itemId: String, date: LocalDate, today: LocalDate) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("move-draft")
    action["pageId"] = .string(pageId)
    action["itemId"] = .string(itemId)
    action["date"] = .string(date.value)
    action["today"] = .string(today.value)
    return .object(action)
  }

  public static func undo(targetOperationId: String) -> JSONValue {
    var action = JSONObject()
    action["type"] = .string("undo")
    action["targetOperationId"] = .string(targetOperationId)
    return .object(action)
  }

  /// `rowAction`: what a row action sends, from the day of the page the row is on. Nil for `pickDate` (the screen turns
  /// it into `move` once a day is picked), `editRepeat` and `pickBlockers` (the screen presents their sheets, which send
  /// their own commands).
  public static func forRow(_ action: RowAction, taskId: String, pageDate: LocalDate, today: LocalDate) -> JSONValue? {
    switch action {
    case .move(let date): planTask(taskId: taskId, date: date, from: pageDate, today: today)
    case .bringToToday, .planForTodayButton: planTask(taskId: taskId, date: today, from: nil, today: today)
    case .notToday: notToday(taskId: taskId, date: pageDate)
    case .cancel: taskStatus(taskId: taskId, status: .cancelled, today: today)
    case .restore: taskStatus(taskId: taskId, status: .open, today: today)
    case .pickDate, .editRepeat, .pickBlockers: nil
    }
  }

  public static func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

  /// The to-do a `task-status` names; nil for any other action.
  public static func taskId(of action: JSONValue) -> String? {
    guard type(of: action) == "task-status" else { return nil }
    return action.objectValue?["taskId"]?.stringValue
  }

  /// False for `task-status`, which touches only its own to-do's row; true for every other action, known or not,
  /// since this build cannot say what else the server changes for it.
  public static func readsBeyond(_ action: JSONValue) -> Bool { type(of: action) != "task-status" }
}
