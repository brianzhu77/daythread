#if canImport(UIKit)
  import DaythreadCore
  import SwiftUI

  /// The repeat editor's form (§17.5's table): the system's grouped `Form`, its rows in the web's order
  /// (`todo-repeat.tsx:78-104`), each change through `editor.choose(_:)`. Every control is disabled unless
  /// `controlsEnabled` (the field: `everyEnabled`); while `Every` is edited, a tap on a held row only ends the editing.
  struct RepeatEditorView: View {
    @Bindable var editor: RepeatEditorModel
    @FocusState private var everyFocused: Bool
    /// Room for three digits at the text size: a field sized to its text left no room for the unit at the
    /// accessibility sizes, which went off the row's end (seen on the simulator).
    @ScaledMetric(relativeTo: .body) private var everyWidth: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
      Form {
        Section {
          ForEach(editor.rows.filter { $0 != .next }, id: \.self) { row in
            switch row {
            case .repeat: repeatRow
            case .every: everyRow
            case .weekdays: weekdaysRow
            case .from: fromRow
            case .ends: endsRow
            case .endsOn: endsOnRow
            case .next: EmptyView()
            }
          }
        } footer: {
          if editor.rows.contains(.next), let line = editor.value.nextLine { Text(line) }
        }
      }
      .onChange(of: everyFocused) { _, focused in
        if focused { editor.beginEditingEvery() } else { editor.commitEvery() }
      }
      .onChange(of: editor.phase) { _, phase in
        // Ended by the model (a tap on another control, the sheet's `Done`): the keyboard goes with it.
        if phase != .editingEvery, everyFocused { everyFocused = false }
      }
      .toolbar {
        // D50: the number pad has no Return.
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button(RepeatEditor.done) { editor.commitEvery() }
        }
      }
    }

    private var repeatRow: some View {
      Picker(
        RepeatEditor.title,
        selection: Binding(get: { editor.shownFields.every }, set: { editor.choose(.every($0)) })
      ) {
        ForEach(Self.everyChoices, id: \.self) { every in
          Text(RepeatEditor.everyName(every)).tag(every)
        }
      }
      .pickerStyle(.menu)
      .disabled(!editor.controlsEnabled)
      .endsEveryOnTap(editor)
    }

    private var everyRow: some View {
      LabeledContent(RepeatEditor.everyLabel) {
        HStack {
          TextField(RepeatEditor.everyHowMany, text: $editor.everyText)
            .keyboardType(.numberPad)
            // From the accessibility sizes the row stacks its value under its label, at the leading edge: a digit at
            // the field's far end read as centred there.
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            .focused($everyFocused)
            .frame(width: everyWidth)
            .accessibilityLabel(RepeatEditor.everyHowMany)
            .disabled(!editor.everyEnabled)
          if let every = editor.shownFields.every {
            Text(RepeatEditor.unit(every, interval: editor.shownFields.interval))
          }
        }
      }
    }

    private var weekdaysRow: some View {
      let toggles = editor.shownWeekdays
      // D48: from the accessibility sizes seven do not fit a phone's width: four, then three.
      return ViewThatFits(in: .horizontal) {
        HStack { ForEach(toggles, id: \.day) { toggle($0) } }
        Grid {
          GridRow { ForEach(toggles.prefix(4), id: \.day) { toggle($0) } }
          GridRow { ForEach(toggles.dropFirst(4), id: \.day) { toggle($0) } }
        }
      }
      .frame(maxWidth: .infinity)
      // The row's separator starts where the others do, not at its first letter.
      .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(RepeatEditor.onTheseDays)
      .endsEveryOnTap(editor)
    }

    private func toggle(_ day: RepeatEditor.WeekdayToggle) -> some View {
      Toggle(
        isOn: Binding(
          get: { day.isOn },
          set: { _ in editor.choose(.weekdays(editor.value.weekdays(toggling: day.day))) })
      ) {
        Text(day.letter)
      }
      .toggleStyle(.button)
      .accessibilityLabel(day.name)
      .disabled(!editor.controlsEnabled || !day.isEnabled)
    }

    private var fromRow: some View {
      Picker(
        RepeatEditor.fromLabel,
        selection: Binding(get: { editor.shownFields.from }, set: { editor.choose(.from($0)) })
      ) {
        ForEach([RepeatRule.From.schedule, .done], id: \.self) { from in
          Text(RepeatEditor.fromName(from)).tag(from)
        }
      }
      .pickerStyle(.menu)
      .disabled(!editor.controlsEnabled)
      .endsEveryOnTap(editor)
    }

    private var endsRow: some View {
      Picker(
        RepeatEditor.endsLabel,
        selection: Binding(get: { editor.shownFields.ends }, set: { editor.choose(.ends($0)) })
      ) {
        ForEach([RepeatEditor.Ends.never, .onADate], id: \.self) { ends in
          Text(RepeatEditor.endsName(ends)).tag(ends)
        }
      }
      .pickerStyle(.menu)
      .disabled(!editor.controlsEnabled)
      .endsEveryOnTap(editor)
    }

    @ViewBuilder private var endsOnRow: some View {
      // D47: days from the later of the repeat's slot and today.
      if let until = editor.shownFields.until, let from = editor.value.untilFrom {
        DatePicker(
          RepeatEditor.endsOn,
          selection: Binding(
            get: { Self.date(until) },
            set: { editor.choose(.until(LocalDate.today(in: Self.zone, at: $0))) }),
          in: Self.date(min(from, until))...,
          displayedComponents: .date
        )
        .datePickerStyle(.compact)
        .environment(\.timeZone, TimeZone(identifier: Self.zone) ?? .gmt)
        .disabled(!editor.controlsEnabled)
        .endsEveryOnTap(editor)
      }
    }

    private static let everyChoices: [RepeatRule.Every?] = [nil, .day, .week, .month, .year]

    /// The date picker counts days in UTC, where a `LocalDate`'s start is midnight: its days are the dates' own,
    /// whatever the device's zone.
    private static let zone = "UTC"

    private static func date(_ day: LocalDate) -> Date { day.start(in: zone) }
  }

  extension View {
    /// While `Every` is edited the other rows are held; a tap on one ends the editing (one commit or none) and does
    /// nothing else (D37).
    fileprivate func endsEveryOnTap(_ editor: RepeatEditorModel) -> some View {
      overlay {
        if editor.phase == .editingEvery {
          Color.clear
            .contentShape(Rectangle())
            .onTapGesture { editor.commitEvery() }
            .accessibilityHidden(true)
        }
      }
    }
  }
#endif
