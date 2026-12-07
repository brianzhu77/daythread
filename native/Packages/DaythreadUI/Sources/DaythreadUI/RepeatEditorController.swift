#if canImport(UIKit)
  import DaythreadCore
  import SwiftUI
  import UIKit

  /// The repeat editor's root (§17.5): the form in a hosting controller (`native-app.md` §4: forms are SwiftUI,
  /// structure and sheets UIKit); its navigation item `Repeat` over the to-do's words, iOS 26's own subtitle, and one
  /// plain bar button `Done`, the web's quiet link (D38: the system's `.done` item draws a prominent checkmark).
  final class RepeatEditorController: UIHostingController<RepeatEditorView> {
    /// The form's size in the popover at regular width (§17.5's width; the height the form's at the default size with
    /// `Ends on` shown, rounded up; the form scrolls beyond), Questions 11. Set on this controller, not on its
    /// navigation controller: UIKit adds the bar's height to the navigation controller's own.
    static let popoverSize = CGSize(width: 320, height: 480)

    let editor: RepeatEditorModel
    /// The bar's `Done`, enabled always: it ends `Every`'s editing too.
    var onDone: (() -> Void)?

    init(editor: RepeatEditorModel) {
      self.editor = editor
      super.init(rootView: RepeatEditorView(editor: editor))
      preferredContentSize = Self.popoverSize
      navigationItem.title = RepeatEditor.title
      navigationItem.largeTitleDisplayMode = .never
      navigationItem.rightBarButtonItem = UIBarButtonItem(
        title: RepeatEditor.done, style: .plain, target: self, action: #selector(doneTapped))
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not used") }

    /// UIKit calls this again when what it reads of the editor changes: its words, read from every reading.
    override func updateProperties() {
      super.updateProperties()
      navigationItem.subtitle = editor.value.title
    }

    @objc private func doneTapped() { onDone?() }
  }
#endif
