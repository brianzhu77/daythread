import Testing

@testable import DaythreadCore

@Suite struct TaskActionTests {
  @Test func the_commands_are_written_as_the_web_writes_them() throws {
    let names = try Fixtures.taskActionNames()
    #expect(names.count == 2)
    for name in names {
      let entry = try Fixtures.taskActionCase(name)
      let date = try #require(entry.action.objectValue?["date"]?.stringValue.flatMap(LocalDate.init), "date: \(name)")
      let written = Command.planTask(taskId: entry.taskId, date: date, from: nil, today: entry.today)
      #expect(JSON.write(written) == JSON.write(entry.action), "action: \(name)")
      #expect(DayFacts.planNotice(date: date, today: entry.today) == entry.notice, "notice: \(name)")
      let marker = try #require(entry.after.undoMarker, "undo: \(name)")
      #expect(marker.operationId == "cmd-\(name)", "marker: \(name)")
      #expect(marker.revision == entry.after.revision, "revision: \(name)")
    }
  }
}
