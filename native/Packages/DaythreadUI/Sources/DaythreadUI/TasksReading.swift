import DaythreadCore

/// A sheet over the Tasks screen whose reading rides on the lists' (§17.8).
enum TasksSheet: Equatable, Sendable {
  case repeatEditor(taskId: String)
  case blockerPicker(taskId: String)

  /// The same sheet of the same id by code units: a synthesised `==` would compare the ids canonically, and keep a
  /// reading asked for one to-do for another whose id differs only in its Unicode form.
  static func == (lhs: TasksSheet, rhs: TasksSheet) -> Bool {
    switch (lhs, rhs) {
    case (.repeatEditor(let one), .repeatEditor(let other)), (.blockerPicker(let one), .blockerPicker(let other)):
      one.hasSameCodeUnits(as: other)
    default:
      false
    }
  }
}

/// That sheet's part of a reading: nil value, the to-do gone or not open (the editor closes), or no to-do of the id
/// (the picker).
enum TasksSheetReading: Equatable, Sendable {
  case repeatEditor(RepeatEditor.Value?)
  case blockerPicker(BlockerPicker.Value?)

  /// Off the main actor, from the reading's index; the picker's options are one pass over `workspace.tasks`.
  static func of(
    _ sheet: TasksSheet, workspace: Workspace, index: TodoIndex, today: LocalDate, weekStartsOnMonday: Bool
  ) -> TasksSheetReading {
    switch sheet {
    case .repeatEditor(let taskId):
      .repeatEditor(
        RepeatEditor.Value.of(taskId: taskId, index: index, today: today, weekStartsOnMonday: weekStartsOnMonday))
    case .blockerPicker(let taskId):
      .blockerPicker(BlockerPicker.Value.of(taskId: taskId, in: workspace, index: index))
    }
  }
}

/// What one reading of the Tasks screen hands: its lists and, when a sheet was asked, that sheet's part, both read
/// from the same index of the same workspace.
struct TasksReading: Sendable {
  /// A sheet's part of a reading, with the sheet it was asked for: the screen keeps it only while that sheet is still
  /// the one open (a reading out when the sheet changes returns with the last one's).
  struct Sheet: Equatable, Sendable {
    let asked: TasksSheet
    let reading: TasksSheetReading
  }

  let lists: TaskLists
  let sheet: Sheet?
}
