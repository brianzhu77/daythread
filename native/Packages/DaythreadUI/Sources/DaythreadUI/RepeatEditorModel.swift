import DaythreadCore
import Observation

/// What the repeat editor shows and lets him change (§17.5): the value of the last reading handed to it, the change out
/// drawn on its control, and the phase that holds the form from a send until a reading SHOWS its answer (R1). It knows
/// nothing of the app model: the screen sets `onEdit` and answers `actionIsOut`, and hands it every reading of its
/// to-do and every answer.
@MainActor
@Observable
final class RepeatEditorModel {
  enum Phase: Equatable {
    /// Every control enabled, unless another action is out.
    case open
    /// `Every` is first responder: the field and `Done` only.
    case editingEvery
    /// A change is out.
    case sending
    /// The answer is in, as the state numbered `published`; held until a reading at or past it is handed.
    case awaitingShow(published: Int)
  }

  /// The form's rows, in the web's order (`todo-repeat.tsx:78-104`); `.next` is the section's footer.
  enum Row: Equatable { case `repeat`, every, weekdays, from, ends, endsOn, next }

  let taskId: String
  /// The account the editor was made under: nothing it does goes to another.
  let owner: String
  private(set) var value: RepeatEditor.Value
  private(set) var phase: Phase
  /// The change out, drawn on its control until a reading shows the answer.
  private(set) var pending: RepeatEditor.Sent?
  /// The published number of the last reading handed.
  private(set) var shownAt: Int
  /// `Every`'s text: the shown interval, except while it is edited.
  var everyText: String
  /// Set by the screen: send this edit.
  @ObservationIgnored var onEdit: ((RepeatEditor.Edit) -> Void)?
  @ObservationIgnored private let actionIsOut: @MainActor () -> Bool

  /// `awaiting`: held until a reading at or past that published number is handed (presented over a reading older than
  /// the state drawn).
  init(
    taskId: String, owner: String, value: RepeatEditor.Value, shownAt: Int, awaiting published: Int?,
    actionIsOut: @escaping @MainActor () -> Bool
  ) {
    self.taskId = taskId
    self.owner = owner
    self.value = value
    self.shownAt = shownAt
    self.actionIsOut = actionIsOut
    phase = published.map { .awaitingShow(published: $0) } ?? .open
    everyText = String(value.fields.interval)
  }

  /// `Fields.of(pending, slot:)` while a change is out, else `value.fields`.
  var shownFields: RepeatEditor.Fields {
    guard let pending else { return value.fields }
    return RepeatEditor.Fields.of(pending, slot: value.repeat?.slot)
  }

  /// `value.weekdays` with `isOn` from `shownFields.daysOn` and the last one on not enabled.
  var shownWeekdays: [RepeatEditor.WeekdayToggle] {
    let daysOn = shownFields.daysOn
    return value.weekdays.map { toggle in
      let isOn = daysOn.contains(toggle.day)
      return RepeatEditor.WeekdayToggle(
        day: toggle.day, letter: toggle.letter, name: toggle.name, isOn: isOn,
        isEnabled: !(isOn && daysOn.count == 1))
    }
  }

  var rows: [Row] {
    let fields = shownFields
    guard fields.every != nil, value.repeat != nil else { return [.repeat] }
    var rows: [Row] = [.repeat, .every]
    if fields.showsWeekdays { rows.append(.weekdays) }
    rows += [.from, .ends]
    if fields.ends == .onADate { rows.append(.endsOn) }
    rows.append(.next)
    return rows
  }

  /// `.open` and no action out.
  var controlsEnabled: Bool { phase == .open && !actionIsOut() }

  /// The field: `.open` or `.editingEvery`, and no action out. The sheet's `Done` is always enabled.
  var everyEnabled: Bool { (phase == .open || phase == .editingEvery) && !actionIsOut() }

  /// A control changed: in `.open`, `onEdit(edit)`; in `.editingEvery`, `commitEvery()` only (one gesture never both
  /// commits the number and fires another control); otherwise nothing.
  func choose(_ edit: RepeatEditor.Edit) {
    switch phase {
    case .open:
      // A menu picker hands back the value it shows when it is chosen again; the web's `<select>` sends only on a
      // change, and `ruleAfter` would read `Weekly` again as "no weekdays".
      guard !shows(edit) else { return }
      onEdit?(edit)
    case .editingEvery: commitEvery()
    case .sending, .awaitingShow: break
    }
  }

  /// Whether a picker's edit is the value its picker shows now.
  private func shows(_ edit: RepeatEditor.Edit) -> Bool {
    let fields = shownFields
    switch edit {
    case .every(let every): return every == fields.every
    case .from(let from): return from == fields.from
    case .ends(let ends): return ends == fields.ends
    case .interval, .weekdays, .until: return false
    }
  }

  func beginEditingEvery() {
    guard phase == .open else { return }
    phase = .editingEvery
  }

  /// Ends the field's editing; `onEdit(.interval(n))` when its text reads a whole number from 1 to 999 other than the
  /// one shown. Nothing in a held phase.
  func commitEvery() {
    guard let edit = endEditingEvery() else { return }
    onEdit?(edit)
  }

  /// Ends the field's editing and returns its edit instead of sending it (the sheet going: sent once it has gone); the
  /// text goes back to the interval shown either way, and nil when there is nothing to send.
  func endEditingEvery() -> RepeatEditor.Edit? {
    guard phase == .open || phase == .editingEvery else { return nil }
    let text = everyText
    phase = .open
    everyText = String(shownFields.interval)
    // "Empty or out of range on leaving goes back to what's stored" (`repeat-fields.tsx:8`).
    guard let number = RepeatEditor.interval(from: text), (1...999).contains(number),
      number != value.fields.interval
    else { return nil }
    return .interval(number)
  }

  /// A change sent: the form held, the control showing it.
  func sent(_ sent: RepeatEditor.Sent) {
    pending = sent
    phase = .sending
    everyText = String(shownFields.interval)
  }

  /// The answer. Done: open at once when a reading at or past its state was already handed (it can land before
  /// `change` returns), else held until one is. Not done: open at once, the control back to the value shown.
  func answered(_ changed: Changed) {
    guard phase == .sending else { return }
    switch (changed.acted, changed.published) {
    case (.done, let published?) where shownAt < published:
      phase = .awaitingShow(published: published)
    case (.done, _), (.notDone, _):
      release()
    }
  }

  /// A reading of the to-do handed, as the state numbered `published`.
  func show(_ value: RepeatEditor.Value, at published: Int) {
    self.value = value
    shownAt = published
    if phase == .open || phase == .sending { everyText = String(shownFields.interval) }
    releaseIfShown()
  }

  /// A reading found the workspace unchanged, now of the state numbered `published`: the same release, `value` kept.
  func shown(at published: Int) {
    shownAt = published
    releaseIfShown()
  }

  private func releaseIfShown() {
    guard case .awaitingShow(let published) = phase, shownAt >= published else { return }
    release()
  }

  private func release() {
    pending = nil
    phase = .open
    everyText = String(value.fields.interval)
  }
}
