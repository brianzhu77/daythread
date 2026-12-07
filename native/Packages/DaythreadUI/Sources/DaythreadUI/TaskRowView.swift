#if canImport(UIKit)
  import DaythreadCore
  import SwiftUI

  /// A Tasks row's content in `UIHostingConfiguration`, §15.3's one line: the circle, the words in their column (the
  /// parent line above, `Blocked by` under), the tag at the line's end (under the words from the accessibility sizes),
  /// the repeat mark as a button (beside `⋯`, or from the accessibility sizes after the tag under the words), and `⋯`,
  /// level with the words' first line. Everything it draws is read from `look`; every choice, the mark's included, goes
  /// through `choose`, which `TasksList` points at `perform(_:on:)`; a tap on the `Blocked by` line (a
  /// control from 1e.3b, under the words and above the tag's line) through `openLine`.
  struct TaskRowView: View {
    let look: TaskRowLook
    let menu: RowMenu
    let tick: @MainActor () -> Void
    let choose: @MainActor (RowMenu.Item) -> Void
    /// A tap on the `Blocked by` line, or on an item of its menu: the blocker's day and line (no `RowAction`, no gate).
    let openLine: @MainActor (LocalDate, String) -> Void

    /// Half the body's cap height at the text size: a control's middle stands this far above the words' baseline, on
    /// the middle of their first line.
    @ScaledMetric(relativeTo: .body) private var halfCap: CGFloat = 6
    /// A footnote line's height at the text size, a little under what is drawn (`lineTargetGrowth`).
    @ScaledMetric(relativeTo: .footnote) private var footnoteLine: CGFloat = 15

    var body: some View {
      let halfCap = halfCap
      HStack(alignment: .wordsLine, spacing: 0) {
        circle
          .alignmentGuide(.wordsLine) { $0[VerticalAlignment.center] + halfCap }
        words
        if !look.tagUnderWords, hasMarks {
          marks
            .fixedSize()
            .padding(.leading, 8)
            .alignmentGuide(.wordsLine) { $0[.firstTextBaseline] }
        }
        if look.showsRepeat, !look.tagUnderWords {
          repeatMark
            .alignmentGuide(.wordsLine) { $0[VerticalAlignment.center] + halfCap }
        }
        more
          .alignmentGuide(.wordsLine) { $0[VerticalAlignment.center] + halfCap }
      }
      .padding(.leading, look.leadingPadding)
    }

    /// The circle's target is the step wide, so the words start one step in at every text size and a sub-task's circle
    /// stands under its parent's words; the glyph is centred in it, which keeps a gap before the words (`TasksList`
    /// makes the step wider than the glyph).
    private var circle: some View {
      Button(action: tick) {
        Image(systemName: look.circleSymbol)
          .font(.body)
          .imageScale(.medium)
          .contentTransition(.symbolEffect(.replace))
          .frame(width: look.step)
          .frame(minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .foregroundStyle(look.drawnDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
      .accessibilityLabel(look.row.circleLabel)
      .accessibilityValue(look.circleValue)
      // VoiceOver's order is set, not left to place (Questions 9): the circle 3, the words 2, the `Blocked by` line 1,
      // the repeat mark 0, `⋯` -1. At the smallest sizes the line's target reaches above the words' top (at
      // ExtraSmall by 2.67 points), and by place VoiceOver met the line before the words (measured).
      .accessibilitySortPriority(3)
    }

    /// The words' column: the words' element, the `Blocked by` line under it (its own element), and from the
    /// accessibility sizes the tag's line under both, holding the tag, then the repeat mark (Questions 10 as overruled
    /// in review: beside `⋯` its target took a third of the row there; Questions 8: the line above the tag, as the web's
    /// phone row). The mark and the line are siblings of the words' element, not inside it, so VoiceOver meets each as
    /// its own element after the words.
    private var words: some View {
      VStack(alignment: .leading, spacing: 2) {
        spokenWords
        blockedLine.accessibilitySortPriority(1)
        if look.tagUnderWords, look.showsRepeat || (hasMarks && !tagInsideWords) {
          HStack(alignment: .center, spacing: 0) {
            if hasMarks {
              marks.fixedSize(horizontal: false, vertical: true)
            }
            if look.showsRepeat { repeatMark }
          }
        }
      }
      .padding(.vertical, 9)
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// From the accessibility sizes, with no repeat mark and no line between, the tag stays drawn inside the words'
    /// element, as before 1e.3b (UI automation reads it there); a line takes the place under the words, so the tag goes
    /// to its own line after it. VoiceOver reads the tag with the words either way (`look.spoken`).
    private var tagInsideWords: Bool { look.tagUnderWords && hasMarks && !look.showsRepeat && look.blockedControl == .noLine }

    /// One VoiceOver element: the parent line, the words and the tag (`look.spoken`), with the menu's items as its
    /// custom actions.
    private var spokenWords: some View {
      VStack(alignment: .leading, spacing: 2) {
        if let parentLine = look.parentLine {
          Text(parentLine).font(.footnote).foregroundStyle(.tertiary).lineLimit(1)
        }
        Text(look.row.words)
          .font(.body)
          .foregroundStyle(Self.style(look.wordsInk))
          .strikethrough(look.struck)
          .fixedSize(horizontal: false, vertical: true)
          .alignmentGuide(.wordsLine) { $0[.firstTextBaseline] }
        if tagInsideWords {
          marks.fixedSize(horizontal: false, vertical: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(look.spoken)
      .accessibilitySortPriority(2)
      .accessibilityActions {
        // SwiftUI hands VoiceOver these in the reverse of their declaration (Task 6): declared last to first, they
        // reach him in the menu's order. Pinned only by an on-request test (`TasksVoiceOverTests`,
        // `TEST_RUNNER_TASKS_VOICEOVER_ORDER=1`) and his hand check with VoiceOver; the default suite does not run it.
        ForEach(Array(look.customActions(of: menu).reversed()), id: \.self) { item in
          Button(item.title) { choose(item) }
        }
      }
    }

    private var hasMarks: Bool { look.tag != nil }

    /// The `Blocked by` line (D43), its words and place those of the words it was (footnote, secondary; one line cut at
    /// its end, wrapping in full at the accessibility sizes): a plain button, a menu of the blockers' titles, or static
    /// text; a kept line its old words, hidden, so the row holds its height. Never disabled: opening a line is not an
    /// action (§17.4).
    @ViewBuilder private var blockedLine: some View {
      switch look.blockedControl {
      case .noLine:
        EmptyView()
      case .kept(let words):
        // Drawn empty at the height of the words it had: laid out, not shown.
        lineWords(words).hidden().accessibilityHidden(true)
      case .words(let words):
        lineWords(words)
      case .one(let words, let day, let blockId):
        Button {
          openLine(day, blockId)
        } label: {
          lineTarget(lineWords(words))
        }
        .buttonStyle(.plain)
        .padding(.top, -lineTargetGrowth.top)
        .padding(.bottom, -lineTargetGrowth.bottom)
        .accessibilityLabel(words)
      case .several(let words, let items):
        Menu {
          ForEach(Array(items.enumerated()), id: \.offset) { _, item in
            Button(item.title) {
              if let opens = item.opens { openLine(opens.day, opens.blockId) }
            }
            .disabled(item.opens == nil)
          }
        } label: {
          lineTarget(lineWords(words))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .padding(.top, -lineTargetGrowth.top)
        .padding(.bottom, -lineTargetGrowth.bottom)
        .accessibilityLabel(words)
      }
    }

    /// One line cut at its end below the accessibility sizes; from them it wraps (§17.10), as the words do.
    private func lineWords(_ words: String) -> some View {
      Text(words).font(.footnote).foregroundStyle(.secondary)
        .lineLimit(look.accessibilitySize ? nil : 1)
        .truncationMode(.tail)
        .fixedSize(horizontal: false, vertical: look.accessibilitySize)
    }

    /// The line's tap target at least 44 points tall (Questions 7): the label padded by `lineTargetGrowth` and the same
    /// taken back outside, so the line is laid out, and drawn, where its words were; the target lies over the words'
    /// last line above and the column's padding below.
    private func lineTarget(_ label: some View) -> some View {
      label
        .padding(.top, lineTargetGrowth.top)
        .padding(.bottom, lineTargetGrowth.bottom)
        .contentShape(Rectangle())
    }

    /// What the line's target grows by, above and below: 44 points less the footnote's line, at most the column's 9
    /// points of padding below so the target stays inside the row, the rest above. `footnoteLine` reads a little under
    /// the line drawn (15.67 points at the default size), so the target is never under 44.
    private var lineTargetGrowth: (top: CGFloat, bottom: CGFloat) {
      let growth = max(0, 44 - footnoteLine)
      let bottom = min(9, growth / 2)
      return (growth - bottom, bottom)
    }

    /// The tag and ` · Not today`, in the footnote; read by VoiceOver as part of the words.
    private var marks: some View {
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        if let tag = look.tag {
          Text(tagWords(tag)).font(.footnote).foregroundStyle(.secondary)
        }
      }
      .accessibilityHidden(true)
    }

    /// The repeat mark, a button (D46): the `repeat` symbol at the footnote's size in the tertiary colour, its target
    /// `TaskRowLook.repeatMarkWidth` wide and at least 44 points tall. A tap chooses the menu's `Repeat…` through the
    /// one entry point, as the menu does; its own element for VoiceOver, named for the repeat.
    private var repeatMark: some View {
      Button {
        if let item = look.repeatItem(of: menu) { choose(item) }
      } label: {
        Image(systemName: "repeat")
          .font(.footnote)
          .padding(.horizontal, TaskRowLook.moreInset)
          .frame(minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.borderless)
      .tint(Color(uiColor: .tertiaryLabel))
      .disabled(!look.markEnabled)
      .accessibilityLabel(look.row.repeatName ?? "")
    }

    /// The tag, red when its Due date has passed, then ` · Not today` in the secondary colour: the mark only ever
    /// follows a tag (an Upcoming row always has its label).
    private func tagWords(_ tag: String) -> AttributedString {
      var text = AttributedString(tag)
      if look.tagIsRed { text.foregroundColor = .red }
      if look.showsNotTodayMark { text += AttributedString(" · Not today") }
      return text
    }

    private var more: some View {
      Menu {
        ForEach(Array(menu.groups.enumerated()), id: \.offset) { _, group in
          if let title = group.title {
            Section(title) { buttons(group.items) }
          } else {
            Section { buttons(group.items) }
          }
        }
      } label: {
        // `TaskRowLook.moreWidth(glyph:)` as SwiftUI sizes it: the glyph padded `moreInset` each side, never under 44.
        Image(systemName: "ellipsis")
          .font(.body)
          .padding(.horizontal, TaskRowLook.moreInset)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }
      .tint(Color(uiColor: .secondaryLabel))
      .disabled(!look.actionsEnabled)
      .accessibilityLabel(look.row.menuLabel)
      // Last at every size (§17.10; the circle's comment): from the accessibility sizes the mark stands under the
      // words, below `⋯`, and by place would come after it.
      .accessibilitySortPriority(-1)
    }

    private func buttons(_ items: [RowMenu.Item]) -> some View {
      ForEach(items, id: \.self) { item in
        Button(item.title, role: item.destructive ? .destructive : nil) { choose(item) }
      }
    }

    private static func style(_ ink: TaskRowLook.Ink) -> HierarchicalShapeStyle {
      switch ink {
      case .label: .primary
      case .secondary: .secondary
      case .tertiary: .tertiary
      }
    }
  }

  extension VerticalAlignment {
    private enum TaskWordsLine: AlignmentID {
      static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.firstTextBaseline] }
    }

    /// A Tasks row's words' first baseline: the circle, the tag and `⋯` stand level with their first line.
    static let wordsLine = VerticalAlignment(TaskWordsLine.self)
  }
#endif
