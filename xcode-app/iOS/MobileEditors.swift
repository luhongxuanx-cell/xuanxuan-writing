import SwiftUI
import UIKit

private func mobileWritingUIFont(size: CGFloat) -> UIFont {
    for name in ["Songti SC", "STSongti-SC-Regular", "STSongti-SC-Light", "SongtiSC-Regular"] {
        if let font = UIFont(name: name, size: size) { return font }
    }
    return UIFont.systemFont(ofSize: size, weight: .regular)
}

private struct DraftActions: ViewModifier {
    @ObservedObject var draft: MobileDraft
    let write: MobileDraft.Write
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content.navigationBarBackButtonHidden(draft.dirty)
            .toolbar {
                if draft.dirty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("保存并返回") {
                            Task {
                                await draft.save(write: write)?.value
                                if !draft.dirty { dismiss() }
                            }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        mobileTapFeedback()
                        draft.save(write: write)
                    }
                }
            }.onChange(of: phase) { _, phase in
                if phase != .active { draft.save(write: write) }
            }.onDisappear { draft.save(write: write) }
    }
}

private struct MobileWritingTextView: UIViewRepresentable {
    let buffer: MobileDraft
    let theme: MobileTheme
    let isChapter: Bool
    let onTextChange: (String) -> Void

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.autocorrectionType = .default
        textView.smartQuotesType = .yes
        textView.smartDashesType = .yes
        textView.backgroundColor = .clear
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.widthTracksTextView = true
        textView.text = buffer.text
        applyStyle(to: textView)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        let previous = context.coordinator.parent
        context.coordinator.parent = self
        let reload = !textView.isFirstResponder && textView.text != buffer.text
        if reload { textView.text = buffer.text }
        if reload || previous.theme != theme || previous.isChapter != isChapter {
            applyStyle(to: textView)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    private func applyStyle(to textView: UITextView) {
        let font = mobileWritingUIFont(size: isChapter ? 22 : 21)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 13
        paragraphStyle.paragraphSpacing = isChapter ? 26 : 24
        paragraphStyle.alignment = .natural
        paragraphStyle.lineBreakMode = .byWordWrapping
        let foreground = UIColor(theme.text)
        textView.font = font
        textView.textColor = foreground
        textView.tintColor = UIColor(theme.accent)
        textView.backgroundColor = UIColor(theme.paper)
        textView.textContainerInset = UIEdgeInsets(top: isChapter ? 34 : 42, left: 30, bottom: 108, right: 30)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: foreground, .paragraphStyle: paragraphStyle
        ]
        let range = textView.selectedRange
        let styled = NSAttributedString(string: textView.text ?? "", attributes: attributes)
        textView.attributedText = styled
        textView.typingAttributes = attributes
        let start = min(range.location, styled.length)
        textView.selectedRange = NSRange(location: start, length: min(range.length, styled.length - start))
    }
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MobileWritingTextView
        init(_ parent: MobileWritingTextView) { self.parent = parent }
        func textViewDidChange(_ textView: UITextView) { parent.onTextChange(textView.text ?? "") }
    }
}

private struct DraftEditor: View {
    @ObservedObject var draft: MobileDraft
    let theme: MobileTheme
    let isChapter: Bool
    let write: MobileDraft.Write

    var body: some View {
        MobileWritingTextView(buffer: draft, theme: theme, isChapter: isChapter) {
            draft.changed($0, write: write)
        }.overlay(alignment: .bottom) {
            HStack(spacing: 10) {
                Text("\(draft.wordCount) 字")
                Circle().fill(theme.secondaryText.opacity(0.35)).frame(width: 4, height: 4)
                Text(draft.status)
            }.font(.caption).foregroundStyle(theme.secondaryText).padding(.horizontal, 14).padding(.vertical, 8)
            .background(theme.subtlePaper.opacity(0.78), in: Capsule()).overlay(Capsule().stroke(theme.line))
            .padding(.bottom, 16)
        }.background(theme.paper).modifier(DraftActions(draft: draft, write: write)).tint(theme.accent)
    }
}

struct MobileChapterEditorView: View {
    let project: WritingProject
    @State var chapter: MobileChapter
    let store: ICloudWritingStore
    let theme: MobileTheme
    let onSave: (MobileChapter) -> Void
    @StateObject private var bodyBuffer: MobileDraft

    init(project: WritingProject, chapter: MobileChapter, store: ICloudWritingStore, theme: MobileTheme,
         onSave: @escaping (MobileChapter) -> Void) {
        self.project = project
        self._chapter = State(initialValue: chapter)
        self.store = store
        self.theme = theme
        self.onSave = onSave
        self._bodyBuffer = StateObject(wrappedValue: MobileDraft(chapter.body))
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(mobileChapterLabel(chapter)).font(.caption.weight(.semibold))
                .foregroundStyle(theme.secondaryText).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 30).padding(.top, 18).background(theme.paper)
            TextField("章节标题", text: Binding(get: { chapter.title }, set: { title in
                chapter.title = title
                bodyBuffer.changed(bodyBuffer.text, write: write)
            })).font(mobileWritingFont(size: 19, weight: .semibold)).foregroundStyle(theme.text)
                .textFieldStyle(.plain).padding(.horizontal, 30).padding(.top, 4).padding(.bottom, 12)
                .background(theme.paper)
            DraftEditor(draft: bodyBuffer, theme: theme, isChapter: true, write: write)
        }.background(theme.paper).navigationTitle(chapter.title)
        .onAppear { ChapterBookmark(project: project).remember(chapter) }.navigationBarTitleDisplayMode(.inline)
    }

    private func write(_ text: String) async throws {
        var updated = chapter
        updated.body = text
        updated.wordCount = countWords(text)
        try await Task.detached { [store, project, updated] in
            try store.saveChapter(updated, project: project)
        }.value
        onSave(updated)
    }
}

struct MobileRelatedEditorView: View {
    let project: WritingProject
    let doc: RelatedDoc
    let store: ICloudWritingStore
    let theme: MobileTheme
    @StateObject private var bodyBuffer: MobileDraft

    init(project: WritingProject, doc: RelatedDoc, store: ICloudWritingStore, theme: MobileTheme) {
        self.project = project
        self.doc = doc
        self.store = store
        self.theme = theme
        self._bodyBuffer = StateObject(wrappedValue: MobileDraft(doc.body))
    }

    var body: some View {
        DraftEditor(draft: bodyBuffer, theme: theme, isChapter: false, write: write).navigationTitle(doc.title)
    }

    private func write(_ text: String) async throws {
        var updated = doc
        updated.body = text
        try await Task.detached { [store, project, updated] in
            try store.saveRelatedDoc(updated, project: project)
        }.value
    }
}
