/// A day's to-dos on the Calendar (`getCalendarTasks`, `workspace.ts:1985-1990`) with each row's tag, from the index
/// alone: it takes no workspace, so it reads and searches no page.
public enum CalendarTasks {
  public struct Row: Hashable, Sendable {
    public let taskId: String
    /// The title as stored.
    public let words: String
    /// `DateTag.text` on today's page with the to-do's planned day; nil where the web draws none.
    public let tag: String?
    /// `deadlinePassed`: drawn red.
    public let tagPassed: Bool

    /// `Buy paint, Due Fri`; the words alone with no tag.
    public var spoken: String { tag.map { "\(words), \($0)" } ?? words }
  }

  /// First, when the index walked for ancestry and the day has a live page: its plan rows' to-dos in document order
  /// (`tasksOnDay`), each once, open and not blank (`getDayView`'s `planned`: `paused` is not read); then the to-dos due
  /// that day, open, not blank and not among the first. Without ancestry, the second part only.
  public static func rows(on day: LocalDate, index: TodoIndex, today: LocalDate) -> [Row] {
    var met = Set<CodeUnitKey>()
    var tasks: [TodoTask] = []
    if let pageId = index.dayPageId(on: day) {
      for id in index.planRows(onPage: pageId) {
        // `tasksOnDay` takes an id once, whatever the to-do turns out to be; a row of no to-do is passed over.
        guard let task = index.task(id), met.insert(CodeUnitKey(id)).inserted else { continue }
        if isListed(task) { tasks.append(task) }
      }
    }
    let planned = Set(tasks.map { CodeUnitKey($0.id) })
    for id in index.due(on: day) {
      guard let task = index.task(id), isListed(task), !planned.contains(CodeUnitKey(id)) else { continue }
      tasks.append(task)
    }
    return tasks.map { task in
      let tag = DateTag.text(for: task, today: today, pageDate: today, planned: index.plannedOn(task.id))
      return Row(
        taskId: task.id, words: task.title, tag: tag.isEmpty ? nil : tag, tagPassed: task.deadlinePassed(today: today))
    }
  }

  private static func isListed(_ task: TodoTask) -> Bool {
    task.status == .open && !Workspace.isBlankInJavaScript(task.title)
  }
}
