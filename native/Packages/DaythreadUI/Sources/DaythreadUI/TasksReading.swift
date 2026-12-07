import DaythreadCore

/// A sheet over the Tasks screen whose reading rides on the lists' (§17.8). 1e.3b adds `.blockerPicker(taskId:)`.
enum TasksSheet: Equatable, Sendable {
  case repeatEditor(taskId: String)
}

/// That sheet's part of a reading: nil value, the to-do gone or not open (the editor closes).
enum TasksSheetReading: Equatable, Sendable {
  case repeatEditor(RepeatEditor.Value?)

  /// Off the main actor, from the reading's index.
  static func of(_ sheet: TasksSheet, index: TodoIndex, today: LocalDate, weekStartsOnMonday: Bool)
    -> TasksSheetReading
  {
    switch sheet {
    case .repeatEditor(let taskId):
      .repeatEditor(
        RepeatEditor.Value.of(taskId: taskId, index: index, today: today, weekStartsOnMonday: weekStartsOnMonday))
    }
  }
}

/// What one reading of the Tasks screen hands: its lists and, when a sheet was asked, that sheet's part, both read
/// from the same index of the same workspace.
struct TasksReading: Sendable {
  let lists: TaskLists
  let sheet: TasksSheetReading?
}
