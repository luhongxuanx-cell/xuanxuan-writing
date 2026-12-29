import SwiftUI
import AppKit

struct EditorRequests {
    var reload = UUID(), format = UUID(), proofread = UUID()
    var find = FindReplaceRequest()
}

struct SelectableTextEditor: NSViewRepresentable {
    let requests: EditorRequests
    var settings: AppSettings
    var buffer: EditorBuffer
    var onTextChange: () -> Void
    var onStatsChange: (EditorStats) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = true
        scroll.backgroundColor = settings.editorBackgroundNSColor
        scroll.contentInsets = editorContentInsets
        guard let textView = scroll.documentView as? NSTextView else { return scroll }
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.insertionPointColor = settings.editorTextNSColor
        textView.drawsBackground = true
        textView.backgroundColor = settings.editorBackgroundNSColor
        textView.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 56, height: 32)
        textView.textContainer?.lineFragmentPadding = 0
        textView.delegate = context.coordinator
        textView.string = buffer.text
        applyTextAppearance(textView)
        context.coordinator.textView = textView
        context.coordinator.lastLayoutWidth = scroll.contentSize.width
        context.coordinator.reportStats(throttled: false)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        let previous = coordinator.parent
        coordinator.parent = self
        guard let textView = coordinator.textView else { return }
        let visibleOrigin = scroll.contentView.bounds.origin
        updateStableLayoutIfNeeded(scroll: scroll, textView: textView, coordinator: coordinator)
        let reloading = previous.requests.reload != requests.reload
        if reloading {
            coordinator.undoHistory.removeAllActions()
            textView.string = buffer.text
        }
        if reloading || previous.styleSignature != styleSignature {
            applyTextAppearance(textView, preservingSelection: true)
        }
        if reloading { coordinator.reportStats(throttled: false) }
        restoreVisibleOrigin(visibleOrigin, in: scroll)
        if previous.requests.format != requests.format { coordinator.formatSelection() }
        if previous.requests.proofread != requests.proofread { coordinator.startProofreading() }
        if previous.requests.find.id != requests.find.id {
            coordinator.performFindReplace(requests.find)
        }
    }

    private func applyTextAppearance(_ textView: NSTextView, preservingSelection: Bool = false) {
        let selection = textView.selectedRange()
        let length = textView.string.utf16.count
        let attributes: [NSAttributedString.Key: Any] = [
            .font: settings.editorFont, .foregroundColor: settings.editorTextNSColor
        ]
        textView.textColor = settings.editorTextNSColor
        textView.font = settings.editorFont
        textView.typingAttributes = attributes
        if length > 0 {
            textView.textStorage?.addAttributes(attributes, range: NSRange(location: 0, length: length))
        }
        if preservingSelection { textView.setSelectedRange(clampedRange(selection, length: length)) }
    }
    private var styleSignature: String { "\(settings.themeId)|\(settings.fontName)|\(settings.fontSize)" }

    private func updateStableLayoutIfNeeded(scroll: NSScrollView, textView: NSTextView, coordinator: Coordinator) {
        if scroll.backgroundColor != settings.editorBackgroundNSColor {
            scroll.backgroundColor = settings.editorBackgroundNSColor
        }
        if !sameInsets(scroll.contentInsets, editorContentInsets) { scroll.contentInsets = editorContentInsets }
        if textView.backgroundColor != settings.editorBackgroundNSColor {
            textView.backgroundColor = settings.editorBackgroundNSColor
        }
        textView.insertionPointColor = settings.editorTextNSColor
        textView.textContainer?.widthTracksTextView = true
        let width = scroll.contentSize.width
        if abs(width - coordinator.lastLayoutWidth) > 1 {
            coordinator.lastLayoutWidth = width
            textView.textContainer?.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        }
    }
    private var editorContentInsets: NSEdgeInsets { NSEdgeInsets(top: 0, left: 0, bottom: 150, right: 0) }

    private func sameInsets(_ lhs: NSEdgeInsets, _ rhs: NSEdgeInsets) -> Bool {
        abs(lhs.top - rhs.top) < 0.5
            && abs(lhs.left - rhs.left) < 0.5
            && abs(lhs.bottom - rhs.bottom) < 0.5
            && abs(lhs.right - rhs.right) < 0.5
    }

    private func restoreVisibleOrigin(_ origin: NSPoint, in scroll: NSScrollView) {
        scroll.contentView.scroll(to: origin)
        scroll.reflectScrolledClipView(scroll.contentView)
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SelectableTextEditor
        weak var textView: NSTextView?
        var lastLayoutWidth: CGFloat = 0
        let undoHistory = UndoManager()
        private var pendingStatsWorkItem: DispatchWorkItem?
        private var lastReportedStats = EditorStats()

        init(_ parent: SelectableTextEditor) {
            self.parent = parent
            super.init()
            // AppKit can undo text without sending textDidChange.
            for event: Notification.Name in [.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(self, selector: #selector(historyChanged), name: event, object: undoHistory)
            }
        }
        func undoManager(for view: NSTextView) -> UndoManager? { undoHistory }

        @objc private func historyChanged(_ notification: Notification) {
            guard let textView, textView.string != parent.buffer.text else { return }
            syncBuffer(textView)
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            syncBuffer(textView)
        }

        private func syncBuffer(_ textView: NSTextView) {
            parent.buffer.text = textView.string
            reportStats(throttled: false)
            parent.onTextChange()
        }
        func textViewDidChangeSelection(_ notification: Notification) { reportStats(throttled: true) }

        func reportStats(throttled: Bool) {
            guard let textView else { return }
            pendingStatsWorkItem?.cancel()
            let send = { [weak self, weak textView] in
                guard let self, let textView else { return }
                let stats = editorStats(for: textView.string, selectedRange: textView.selectedRange())
                guard stats != self.lastReportedStats else { return }
                self.lastReportedStats = stats
                self.parent.onStatsChange(stats)
            }
            if throttled {
                let work = DispatchWorkItem(block: send)
                pendingStatsWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
            } else { send() }
        }

        func formatSelection() {
            guard let textView else { return }
            let nsText = textView.string as NSString
            let selected = textView.selectedRange()
            let range = selected.length > 0 ? selected : NSRange(location: 0, length: nsText.length)
            let source = nsText.substring(with: range)
            let formatted = formatParagraphs(source)
            textView.replaceCharacters(in: range, with: formatted)
            let cursor = min(range.location + (formatted as NSString).length, (textView.string as NSString).length)
            textView.setSelectedRange(NSRange(location: cursor, length: 0))
            syncBuffer(textView)
        }

        func startProofreading() {
            guard let textView else { return }
            configureChineseProofreading(for: textView)
            textView.isContinuousSpellCheckingEnabled = true
            textView.checkSpelling(nil)
            NSSpellChecker.shared.spellingPanel.makeKeyAndOrderFront(nil)
        }

        private func configureChineseProofreading(for textView: NSTextView) {
            let checker = NSSpellChecker.shared
            let preferredLanguages = ["zh-Hans", "zh_CN", "zh-Hans_CN", "zh"]
            for language in preferredLanguages {
                if checker.setLanguage(language) { break }
            }
            textView.isAutomaticSpellingCorrectionEnabled = false
            textView.isGrammarCheckingEnabled = false
            textView.enabledTextCheckingTypes = NSTextCheckingResult.CheckingType.spelling.rawValue
        }

        func performFindReplace(_ request: FindReplaceRequest) {
            guard let textView, !request.find.isEmpty else { return }
            let selected = textView.selectedRange()

            func matches(in range: NSRange? = nil) -> [NSRange] {
                rangesForFind(request.find, in: textView.string, selectedRange: range, options: request.options)
            }
            if request.action == .replaceCurrent, matches(in: selected) == [selected] {
                textView.replaceCharacters(in: selected, with: request.replacement)
                syncTextViewChange(textView)
                return
            }
            let ranges = matches(in: request.action == .replaceSelection ? selected : nil)
            guard let first = ranges.first, let last = ranges.last else {
                NSSound.beep()
                return
            }
            let target: NSRange
            switch request.action {
            case .replaceAll, .replaceSelection:
                // Work backwards so the remaining ranges keep their original offsets.
                for range in ranges.reversed() {
                    textView.replaceCharacters(in: range, with: request.replacement)
                }
                syncTextViewChange(textView)
                let end = min(first.location + request.replacement.utf16.count, textView.string.utf16.count)
                target = NSRange(location: end, length: 0)
            case .findPrevious:
                target = ranges.last { $0.location < selected.location } ?? last
            case .findNext, .replaceCurrent:
                let start = selected.location + (selected.length == 0 ? 0 : 1)
                target = ranges.first { $0.location >= start } ?? first
            }
            textView.setSelectedRange(target)
            textView.scrollRangeToVisible(target)
            if target.length > 0 { textView.window?.makeFirstResponder(textView) }
        }

        private func syncTextViewChange(_ textView: NSTextView) {
            parent.applyTextAppearance(textView)
            syncBuffer(textView)
        }
    }
}
