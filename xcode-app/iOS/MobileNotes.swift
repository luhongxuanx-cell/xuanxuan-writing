import SwiftUI

struct MobileRelatedListView: View {
    let project: WritingProject
    let store: ICloudWritingStore
    let theme: MobileTheme
    @State private var docs: [RelatedDoc] = []
    @State private var errorText = ""
    @State private var showingNewDoc = false

    var body: some View {
        MobileLibraryList(theme: theme, isEmpty: docs.isEmpty, error: $errorText, isNotes: true,
                          reload: reload, create: { showingNewDoc = true }) {
            let groups = Dictionary(grouping: docs, by: \.category)
            ForEach(groups.keys.sorted(), id: \.self) { category in
                MobileSection(title: category, items: groups[category] ?? [], theme: theme, isNotes: true) { doc in
                    NavigationLink {
                        MobileRelatedEditorView(project: project, doc: doc, store: store, theme: theme)
                    } label: { MobileRelatedPaperRow(doc: doc, theme: theme) }
                    .mobileLink("note-\(doc.relativePath)")
                }
            }
        }.sheet(isPresented: $showingNewDoc) {
            MobileCreationSheet(theme: theme, isNote: true) { title, category, kind in
                do {
                    _ = try store.createRelatedDoc(project: project, title: title, category: category, fileKind: kind)
                    reload()
                    showingNewDoc = false
                } catch { errorText = error.localizedDescription }
            }
        }
    }

    private func reload() {
        do {
            docs = try store.listRelatedDocs(project: project)
            errorText = ""
        } catch {
            docs = []
            errorText = error.localizedDescription
        }
    }
}

struct MobileRelatedPaperRow: View {
    let doc: RelatedDoc
    let theme: MobileTheme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "doc.text").font(.callout).foregroundStyle(theme.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text(doc.fileKind.badge).font(.caption2.weight(.bold))
                        .foregroundStyle(doc.fileKind == .text ? theme.accent : theme.secondaryText)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .paperPanel(theme.subtlePaper, border: theme.line, radius: 5)
                    Text(doc.title).font(.callout.weight(.semibold)).foregroundStyle(theme.text).lineLimit(2)
                }
                Text(doc.category).font(.caption).foregroundStyle(theme.mutedText)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                .foregroundStyle(theme.mutedText.opacity(0.75))
        }.padding(.vertical, 14).contentShape(Rectangle())
    }
}

struct MobileCreationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var category = "灵感记录"
    @State private var kind: RelatedDocFileKind = .markdown
    let theme: MobileTheme
    let isNote: Bool
    let onCreate: (String, String, RelatedDocFileKind) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section(isNote ? "资料" : "作品名") {
                    TextField(isNote ? "标题" : "比如：雾港来信", text: $title)
                    if isNote {
                        Picker("分类", selection: $category) {
                            ForEach(relatedCategories, id: \.self) { Text($0).tag($0) }
                        }
                        Picker("格式", selection: $kind) {
                            ForEach(RelatedDocFileKind.allCases) { Text($0.title).tag($0) }
                        }
                    }
                }
            }.navigationTitle(isNote ? "新建资料" : "新建作品").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") { onCreate(title, category, kind) }.disabled(title.trimmed.isEmpty)
                }
            }.tint(theme.accent)
        }
    }
}
