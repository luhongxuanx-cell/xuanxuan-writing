import SwiftUI

struct MobileProjectView: View {
    let project: WritingProject
    let store: ICloudWritingStore
    let theme: MobileTheme

    var body: some View {
        TabView {
            MobileChapterListView(project: project, store: store, theme: theme)
                .tabItem { Label("章节", systemImage: "doc.text") }
            MobileRelatedListView(project: project, store: store, theme: theme)
                .tabItem { Label("相关", systemImage: "folder") }
        }.navigationTitle(project.name).navigationBarTitleDisplayMode(.inline).tint(theme.accent)
    }
}

extension View {

    func mobileLink(_ id: String) -> some View {
        buttonStyle(.plain).accessibilityIdentifier(id)
            .simultaneousGesture(TapGesture().onEnded { mobileTapFeedback() })
    }

    func paperPanel(_ color: Color, border: Color, radius: CGFloat = 18) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        return background(color, in: shape).overlay(shape.stroke(border))
    }
}

struct MobileLibraryList<Content: View>: View {
    let theme: MobileTheme
    let isEmpty: Bool
    @Binding var error: String
    let isNotes: Bool
    let reload, create: () -> Void
    @ViewBuilder let content: () -> Content
    var body: some View {
        ZStack {
            theme.shell.ignoresSafeArea()
            ScrollView {
                LazyVStack(alignment: isNotes ? .leading : .center, spacing: isNotes ? 18 : 0, content: content)
                    .padding(.horizontal, isNotes ? 18 : 20).padding(.top, isNotes ? 16 : 18).padding(.bottom, 30)
            }.refreshable { reload() }
        }.overlay { if isEmpty { emptyPanel } }.toolbar {
            Button {
                mobileTapFeedback()
                create()
            } label: { Label(isNotes ? "新资料" : "新章", systemImage: "plus") }
        }.task { reload() }
        .alert("操作失败", isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })) {
            Button("好", role: .cancel) {}
        } message: { Text(error) }
    }
    private var emptyPanel: some View {
        let hint = isNotes ? "可以新建设定、大纲、角色或灵感资料。" : "先建第一章，就可以在手机上随手写了。"
        return VStack(spacing: 12) {
            Image(systemName: isNotes ? "folder" : "doc.text").font(.system(size: 34)).foregroundStyle(theme.accent)
            Text(isNotes ? "暂无相关资料" : "暂无章节").font(.headline).foregroundStyle(theme.text)
            Text(error.orDefault(hint)).font(.callout).foregroundStyle(theme.secondaryText).multilineTextAlignment(.center)
            if !isNotes { Button("新建第一章", action: create).buttonStyle(.borderedProminent) }
        }.padding(24).paperPanel(theme.panel, border: theme.line).padding(24)
    }
}

struct MobileSection<Item: Identifiable, Row: View>: View {
    let title: String
    let items: [Item]
    let theme: MobileTheme
    let isNotes: Bool
    @ViewBuilder let row: (Item) -> Row
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(theme.mutedText)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 2).padding(.top, 6).padding(.bottom, 8)
            VStack(spacing: 0) {
                ForEach(items) { item in
                    row(item)
                    if item.id != items.last?.id { Divider().overlay(theme.line) }
                }
            }.padding(.horizontal, isNotes ? 16 : 14)
            .paperPanel(isNotes ? theme.panel : theme.panel.opacity(0.72),
                        border: isNotes ? theme.line : theme.line.opacity(0.82), radius: isNotes ? 18 : 14)
        }
    }
}

struct MobileContinueBookmark: View {
    let chapter: MobileChapter
    let theme: MobileTheme

    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(theme.accent).frame(width: 3).clipShape(Capsule())
            VStack(alignment: .leading, spacing: 7) {
                Text("继续写 · \(mobileChapterLabel(chapter))").font(.caption.weight(.semibold))
                    .foregroundStyle(theme.secondaryText)
                Text(chapter.title).font(mobileWritingFont(size: 22, weight: .semibold))
                    .foregroundStyle(theme.text).lineLimit(2)
                Text("\(chapter.wordCount) 字").font(.caption).foregroundStyle(theme.mutedText)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(theme.mutedText)
        }.padding(.horizontal, 16).padding(.vertical, 15)
        .paperPanel(theme.panel.opacity(0.82), border: theme.line, radius: 14)
    }
}

struct MobileChapterPaperRow: View {
    let chapter: MobileChapter
    let theme: MobileTheme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(mobileChapterLabel(chapter)).font(.caption.weight(.semibold))
                .foregroundStyle(theme.secondaryText).frame(width: 48, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Text(chapter.title).font(.callout.weight(.semibold)).foregroundStyle(theme.text).lineLimit(2)
                Text("\(chapter.wordCount) 字").font(.caption).foregroundStyle(theme.mutedText)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                .foregroundStyle(theme.mutedText.opacity(0.75))
        }.padding(.vertical, 12).contentShape(Rectangle())
    }
}

struct MobileChapterListView: View {
    @EnvironmentObject private var model: MobileStore
    let project: WritingProject
    let store: ICloudWritingStore
    let theme: MobileTheme
    @State private var chapters: [MobileChapter] = []
    @State private var errorText = ""
    @State private var recent: MobileChapter?

    var body: some View {
        MobileLibraryList(theme: theme, isEmpty: chapters.isEmpty, error: $errorText, isNotes: false,
                          reload: reload, create: createChapter) {
            if let recent { chapterLink(recent, resume: true).padding(.bottom, 20) }
            if !chapters.isEmpty {
                MobileSection(title: "章节", items: chapters, theme: theme, isNotes: false) { chapter in
                    chapterLink(chapter, resume: false)
                }
            }
        }
    }

    private func chapterLink(_ chapter: MobileChapter, resume: Bool) -> some View {
        NavigationLink {
            MobileChapterEditorView(project: project, chapter: chapter, store: store, theme: theme, onSave: didSave)
        } label: {
            if resume { MobileContinueBookmark(chapter: chapter, theme: theme) }
            else { MobileChapterPaperRow(chapter: chapter, theme: theme) }
        }.mobileLink("\(resume ? "resume" : "chapter")-\(chapter.chapterNumber)")
    }

    private func didSave(_ updated: MobileChapter) {
        guard let index = chapters.firstIndex(where: { $0.id == updated.id }) else { return }
        chapters[index] = updated
        recent = updated
        model.updateSummary(for: project.id, chapters: chapters)
    }

    private func reload() {
        do {
            chapters = try store.listChapters(project: project)
            recent = ChapterBookmark(project: project).resume(in: chapters)
            model.updateSummary(for: project.id, chapters: chapters)
            errorText = ""
        } catch {
            chapters = []
            recent = nil
            errorText = error.localizedDescription
        }
    }

    private func createChapter() {
        do {
            _ = try store.createChapter(project: project)
            reload()
        } catch { errorText = error.localizedDescription }
    }
}
