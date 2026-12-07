#if canImport(UIKit)
  import DaythreadCore
  import SwiftUI

  /// A Tasks row's content in `UIHostingConfiguration`, §15.3's one line: the circle, the words in their column (the
  /// parent line above, `Blocked by` under), the tag at the line's end (under the words from the accessibility sizes),
  /// the repeat mark as a button (beside `⋯`, or from the accessibility sizes after the tag under the words), and `⋯`,
  /// level with the words' first line. Everything it draws is read from `look`; every choice, the mark's included, goes
  /// through `choose`, which `TasksList` points at `perform(_:on:)`.
  struct TaskRowView: View {
    let look: TaskRowLook
    let menu: RowMenu
    let tick: @MainActor () -> Void
    let choose: @MainActor (RowMenu.Item) -> Void

    /// Half the body's cap height at the text size: a control's middle stands this far above the words' baseline, on
    /// the middle of their first line.
    @ScaledMetric(relativeTo: .body) private var halfCap: CGFloat = 6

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
    }

    /// The words' column. From the accessibility sizes the tag's line under the words holds the tag, then the repeat
    /// mark (Questions 10 as overruled in review: beside `⋯` its target took a third of the row there); the mark is a
    /// sibling of the words' element, not inside it, so VoiceOver still meets it as its own button after the words.
    private var words: some View {
      VStack(alignment: .leading, spacing: 2) {
        spokenWords
        if tagAndMarkUnderWords {
          HStack(alignment: .center, spacing: 0) {
            if hasMarks {
              marks.fixedSize(horizontal: false, vertical: true)
            }
            repeatMark
          }
        }
      }
      .padding(.bottom, tagAndMarkUnderWords ? 9 : 0)
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// From the accessibility sizes a repeating row's tag and mark stand on their own line under the words: the words'
    /// bottom padding goes under that line, so no gap opens between the words and it.
    private var tagAndMarkUnderWords: Bool { look.tagUnderWords && look.showsRepeat }

    /// One VoiceOver element: the parent line, the words, `Blocked by …` and the tag (`look.spoken`), with the menu's
    /// items as its custom actions.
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
        if let blockedLine = look.blockedLine {
          // A kept line is drawn empty at the footnote's height: a space holds it.
          Text(blockedLine.isEmpty ? " " : blockedLine).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
        }
        if look.tagUnderWords, hasMarks, !look.showsRepeat {
          marks.fixedSize(horizontal: false, vertical: true)
        }
      }
      // The element's frame (VoiceOver's focus ring and touch area) holds the words' padding: inside it, and the
      // element's shape the whole padded column (measured: without the shape SwiftUI frames the text alone).
      .padding(.top, 9)
      .padding(.bottom, tagAndMarkUnderWords ? 0 : 9)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(.accessibility, Rectangle())
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(look.spoken)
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
      // VoiceOver orders by place: from the accessibility sizes the mark stands under the words, below `⋯`, and would
      // come after it. `⋯` is the row's last element at every size (§17.10).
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
