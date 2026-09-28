import AppKit
import SwiftUI

/// Plain-text editor for the Markdown source. Wraps NSTextView rather than using TextEditor
/// so smart quotes, dashes and autocorrect stay off; they would silently change the Markdown.
struct SourceEditor: NSViewRepresentable {
    @Binding var text: String
    var font: NSFont

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.textContainerInset = NSSize(width: 24, height: 24)
        textView.string = text
        textView.font = font
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView
        context.coordinator.text = $text
        // Only replace the contents when they changed elsewhere, e.g. a revert, so typing
        // doesn't lose the selection or undo history.
        if textView.string != text { textView.string = text }
        if textView.font != font { textView.font = font }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>

        init(text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
        }
    }
}
