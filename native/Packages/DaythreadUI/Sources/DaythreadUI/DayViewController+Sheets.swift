#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The readings of a row's sheet over the day page (D62): the screen's own reader, asked only while a sheet is up,
  /// with each state drawn and on opening; each reading handed to `RowSheets` only when it was asked for the opening
  /// up now, so a sheet reopened is a new ask.
  extension DayViewController {
    /// What the sheets' reader is asked: the sheet up and its opening (`RowSheets.sheetsPresented`). `TasksSheet`'s
    /// `==` compares ids by code units.
    struct DaySheetAsked: Equatable, Sendable {
      let sheet: TasksSheet
      let opening: Int
    }

    /// A reading of the sheet, with what it was asked for: `applied` hands no ask of its own.
    struct DaySheetReading: Sendable {
      let asked: DaySheetAsked
      let reading: TasksSheetReading
    }

    typealias SheetRead = OffMainReader<DaySheetAsked, DaySheetReading>.Read

    /// The index of the workspace drawn, reusing `previous` (no ancestry: neither sheet reads an outline), and the
    /// sheet's reading from it, off the main actor.
    @concurrent nonisolated static func readSheet(
      _ from: OffMainReader<DaySheetAsked, DaySheetReading>.ReadFrom, _ previous: TodoIndex?
    ) async -> (TodoIndex, DaySheetReading) {
      let index = TodoIndex(from.workspace, reusing: previous)
      let reading = TasksSheetReading.of(
        from.asked.sheet, workspace: from.workspace, index: index, today: from.today,
        weekStartsOnMonday: from.workspace.weekStartsOnMonday)
      return (index, DaySheetReading(asked: from.asked, reading: reading))
    }

    /// The sheet asked changed (`RowSheets.Site.sheetChanged`): one up is read; none up, the reader forgets what it
    /// read, so a closed sheet holds no year's index.
    func sheetChanged() {
      guard sheets.sheet != nil else { return sheetReader.forget() }
      askSheetReading()
    }

    /// A reading of the state drawn now for the sheet up, if any; nothing is asked with no sheet up.
    func askSheetReading() {
      guard let sheet = sheets.sheet else { return }
      sheetReader.ask(DaySheetAsked(sheet: sheet, opening: sheets.sheetsPresented))
    }

    /// A reading made under `owner` at `readAt`: handed to the sheets only when asked for the opening up now (an
    /// earlier opening's, of the same to-do, is applied to nothing).
    func sheetApplied(_ read: DaySheetReading, of owner: String?, at readAt: ReadAt) {
      guard read.asked.opening == sheets.sheetsPresented else { return }
      sheets.read(read.reading, for: read.asked.sheet, owner: owner, at: readAt)
    }

    /// A reading found the workspace unchanged: the sheet's reading stands, now of `readAt`, when the shown reading
    /// was asked for the opening up now (inside `moved`, `shown` is already of this state).
    func sheetMoved(to readAt: ReadAt) {
      let shown = sheetReader.shown?.from.asked
      sheets.moved(to: readAt, shownAskedFor: shown?.opening == sheets.sheetsPresented ? shown?.sheet : nil)
    }
  }
#endif
