#if canImport(UIKit)
  import SwiftUI
  import UIKit

  /// The Calendar's three controls (§16.3, D26), the web's quiet pills in its order: `Earlier` (`arrow.left` before),
  /// `Later` (`arrow.right` after), `Today`. The system's bordered buttons at their default shape and size, tinted the
  /// secondary label colour. `Today` keeps its place while it is not drawn, so `Earlier` and `Later` never move. In a
  /// row while the three fit the width (the web's row does not wrap), else one under another at the leading edge.
  struct CalendarControlsView: View {
    let controls: CalendarList.Controls
    let earlier: @MainActor () -> Void
    let later: @MainActor () -> Void
    let today: @MainActor () -> Void

    var body: some View {
      ViewThatFits(in: .horizontal) {
        // The web's `gap: 4px`, and 4 more before `Today` (`.calendar-nav`, `styles.css:1221-1222`).
        HStack(spacing: 4) {
          earlierButton
          laterButton
          todayButton.padding(.leading, 4)
        }
        // One under another nothing moves when `Today` goes, so a hidden one takes no room here.
        VStack(alignment: .leading, spacing: 8) {
          earlierButton
          laterButton
          if controls.showsToday { todayButton }
        }
      }
      .buttonStyle(.bordered)
      .tint(Color(uiColor: .secondaryLabel))
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var earlierButton: some View {
      Button(action: earlier) {
        HStack(spacing: 6) {
          Image(systemName: "arrow.left").accessibilityHidden(true)
          Text("Earlier")
        }
      }
      .disabled(!controls.canGoEarlier)
    }

    private var laterButton: some View {
      Button(action: later) {
        HStack(spacing: 6) {
          Text("Later")
          Image(systemName: "arrow.right").accessibilityHidden(true)
        }
      }
      .disabled(!controls.canGoLater)
    }

    /// Not drawn while the first day shown is today (the web's `invisible`): no ink, no touch, nothing for VoiceOver.
    private var todayButton: some View {
      Button("Today", action: today)
        .opacity(controls.showsToday ? 1 : 0)
        .allowsHitTesting(controls.showsToday)
        .accessibilityHidden(!controls.showsToday)
    }
  }
#endif
