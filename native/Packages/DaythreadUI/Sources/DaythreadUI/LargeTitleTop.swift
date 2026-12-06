#if canImport(UIKit)
  import UIKit

  extension UIViewController {
    /// The scroll view's top inset with the large title expanded, read now and remembered nowhere. While the title is
    /// collapsed the inset is the collapsed bar's, and going to it leaves the title collapsed (seen on the simulator);
    /// the bar sizes itself to its expanded height whatever it shows (106 points collapsed at 54, in a hosted test),
    /// and to its plain height where the traits show no large title (54 in a compact height). A refresh's inset,
    /// while it spins, is part of the inset as it is.
    func largeTitleTop(of scrollView: UIScrollView) -> CGFloat {
      let inset = scrollView.adjustedContentInset.top
      guard let bar = navigationController?.navigationBar, !bar.isHidden else { return inset }
      let expanded = bar.sizeThatFits(CGSize(width: bar.bounds.width, height: .greatestFiniteMagnitude)).height
      return inset + max(0, expanded - bar.frame.height)
    }

    /// Whether the scroll view is at that top or past it: what a tab tapped again reads to choose between going to the
    /// top and its second step.
    func isAtLargeTitleTop(_ scrollView: UIScrollView) -> Bool {
      scrollView.contentOffset.y <= -largeTitleTop(of: scrollView) + 0.5
    }

    /// To the scroll view's top, the large title expanded.
    func scrollToLargeTitleTop(_ scrollView: UIScrollView, animated: Bool) {
      scrollView.setContentOffset(CGPoint(x: 0, y: -largeTitleTop(of: scrollView)), animated: animated)
    }
  }
#endif
