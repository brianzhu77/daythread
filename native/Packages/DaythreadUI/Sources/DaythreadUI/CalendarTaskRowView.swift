#if canImport(UIKit)
  import DaythreadCore
  import SwiftUI
  import UIKit

  /// A Calendar row (§16.4), read-only: the `square` symbol, the words, and the tag at the line's end (under the words
  /// from the accessibility sizes). Nothing on it is a control; everything it draws is read from `look`.
  struct CalendarTaskRowView: View {
    let look: CalendarTaskRowLook

    /// Half the body's cap height at the text size: the square's middle stands this far above the words' baseline, on
    /// the middle of their first line.
    @ScaledMetric(relativeTo: .body) private var halfCap: CGFloat = 6

    var body: some View {
      let halfCap = halfCap
      HStack(alignment: .wordsLine, spacing: 0) {
        Image(systemName: "square")
          .font(.body)
          .imageScale(.medium)
          .foregroundStyle(Self.style(look.squareInk))
          .padding(.trailing, CalendarTaskRowLook.squareGap)
          .alignmentGuide(.wordsLine) { $0[VerticalAlignment.center] + halfCap }
        VStack(alignment: .leading, spacing: 2) {
          Text(look.row.words)
            .font(.body)
            .foregroundStyle(Self.style(look.wordsInk))
            .fixedSize(horizontal: false, vertical: true)
            .alignmentGuide(.wordsLine) { $0[.firstTextBaseline] }
          if look.tagUnderWords, let tag = look.tag {
            tagText(tag).fixedSize(horizontal: false, vertical: true)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !look.tagUnderWords, let tag = look.tag {
          tagText(tag)
            .fixedSize()
            .padding(.leading, 8)
            .alignmentGuide(.wordsLine) { $0[.firstTextBaseline] }
        }
      }
      .padding(.vertical, 9)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(look.spoken)
      .accessibilityAddTraits(.isStaticText)
    }

    private func tagText(_ tag: String) -> some View {
      Text(tag)
        .font(.footnote)
        .foregroundStyle(look.tagIsRed ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary))
    }

    private static func style(_ ink: CalendarTaskRowLook.Ink) -> HierarchicalShapeStyle {
      switch ink {
      case .label: .primary
      case .secondary: .secondary
      case .tertiary: .tertiary
      case .quaternary: .quaternary
      }
    }
  }
#endif
