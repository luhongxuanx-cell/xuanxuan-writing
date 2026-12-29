import SwiftUI

enum ChapterFilter: String, CaseIterable {
    case all, drafting, ready, published
    var title: String {
        switch self {
        case .all: "全部"
        case .drafting: "写作"
        case .ready: "存稿"
        case .published: "已发"
        }
    }

    func matching(_ chapters: [Chapter], search: String) -> [Chapter] {
        chapters.filter { chapter in
            guard self == .all || chapter.meta.status == rawValue else { return false }
            return search.isEmpty || chapter.searchText.localizedCaseInsensitiveContains(search)
        }
    }
}

struct ChapterSearch: View {
    @EnvironmentObject var store: AppStore
    @Binding var search: String

    var body: some View {
        TextField("搜索章节", text: $search).textFieldStyle(.plain).font(.callout)
            .foregroundColor(store.theme.primaryText).padding(.horizontal, 12).padding(.vertical, 8)
            .background(store.theme.inputBackground).clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct ChapterStatusMenu: View {
    @EnvironmentObject var store: AppStore
    @Binding var selection: ChapterFilter

    var body: some View {
        Menu(selection.title) {
            ForEach(ChapterFilter.allCases, id: \.self) { option in
                Button(option.title) { selection = option }
            }
        }.menuStyle(.borderlessButton).font(.caption.weight(.semibold))
        .foregroundColor(store.theme.secondaryText)
    }
}

struct WorkspaceView: View {
    @EnvironmentObject var store: AppStore
    @State private var filter = ChapterFilter.all
    @State private var search = ""
    @State private var sidebarMode = "目录"

    var body: some View {
        HStack(spacing: 0) {
            if store.workspaceMode == .organizing {
                SidebarPane(filter: $filter, search: $search, sidebarMode: $sidebarMode)
                    .frame(width: store.settings.sidebarWidth)
                ResizableDivider(width: store.settings.sidebarWidth, range: 170...320) { store.settings.sidebarWidth = $0 }
            }
            VStack(spacing: 0) {
                DashboardBar()
                Divider()
                HStack(spacing: 0) {
                    EditorPane()
                    if store.workspaceMode == .organizing, store.editorTarget != .none {
                        ResizableDivider(width: store.settings.detailWidth, range: 220...380) { store.settings.detailWidth = $0 }
                        DetailPane().frame(width: store.settings.detailWidth)
                    }
                    if store.workspaceMode == .referencing, let reference = store.reference {
                        ResizableDivider(width: store.settings.drawerWidth, range: 360...620) { store.settings.drawerWidth = $0 }
                        ReferenceDrawerView(doc: reference.doc, text: reference.body)
                            .frame(width: store.settings.drawerWidth)
                    }
                }
            }
        }
    }
}

struct SidebarPane: View {
    @EnvironmentObject var store: AppStore
    @Binding var filter: ChapterFilter
    @Binding var search: String
    @Binding var sidebarMode: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextSegmentedControl(selection: $sidebarMode, items: ["目录", "相关"])
                if sidebarMode == "目录" { ChapterStatusMenu(selection: $filter) }
            }
            if sidebarMode == "目录" {
                ChapterSearch(search: $search)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(filter.matching(store.chapters, search: search)) { chapter in
                            ChapterRow(chapter: chapter).contentShape(Rectangle())
                                .onTapGesture { store.selectChapter(chapter) }
                            Divider().background(store.theme.border.opacity(0.45))
                        }
                    }.padding(.vertical, 8)
                }
            } else {
                HStack(spacing: 8) {
                    Button("+ 新建资料") { store.showingNewRelatedDoc = true }.buttonStyle(PrimaryButtonStyle())
                    Button("导入 TXT") { store.importTextDoc() }.buttonStyle(QuietButtonStyle())
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(relatedCategories, id: \.self) { category in
                            let docs = store.relatedDocs.filter { $0.category == category }
                            if !docs.isEmpty {
                                ThemedSectionTitle(category)
                                ForEach(docs) { doc in
                                    RelatedDocRow(doc: doc)
                                    Divider().background(store.theme.border.opacity(0.45))
                                }
                            }
                        }
                    }.padding(.vertical, 8)
                }
            }
        }.padding(12).background(store.theme.sidebarBackground)
    }
}

struct TextSegmentedControl: View {
    @EnvironmentObject var store: AppStore
    @Binding var selection: String
    let items: [String]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                Button(item) { selection = item }.buttonStyle(.plain).font(.callout.weight(.semibold))
                .foregroundColor(selection == item ? store.theme.primaryText : store.theme.secondaryText)
                .frame(maxWidth: .infinity).padding(.vertical, 7)
                .background(selection == item ? store.theme.inputBackground : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 7))
            }
        }.padding(2).background(store.theme.cardBackground.opacity(0.36))
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(store.theme.border.opacity(0.45)))
    }
}

struct ThemedSectionTitle: View {
    @EnvironmentObject var store: AppStore
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.caption.weight(.semibold)).foregroundColor(store.theme.secondaryText)
            .padding(.top, 6)
    }
}

struct ResizableDivider: View {
    @EnvironmentObject var store: AppStore
    let width: Double
    let range: ClosedRange<Double>
    let onChange: (Double) -> Void
    @State private var dragStartWidth: Double?

    var body: some View {
        Rectangle().fill(store.theme.border.opacity(0.8)).frame(width: 6)
            .overlay(Rectangle().fill(Color.clear).frame(width: 14)).gesture(
                DragGesture().onChanged { value in
                    let base = dragStartWidth ?? width
                    if dragStartWidth == nil { dragStartWidth = width }
                    onChange(min(range.upperBound, max(range.lowerBound, base + value.translation.width)))
                }.onEnded { _ in
                    dragStartWidth = nil
                    store.saveSettings()
                }
            )
    }
}

struct EditorPane: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ZStack {
            store.theme.appBackground.opacity(0.72)
            HStack(spacing: 0) {
                Spacer(minLength: 24)
                VStack(spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(editorEyebrow).font(.caption)
                                .foregroundColor(store.theme.secondaryText)
                            TextField("章节标题", text: $store.editorTitle).font(.title2.weight(.bold))
                                .textFieldStyle(.plain).foregroundColor(store.theme.editorText)
                                .disabled(store.editorTarget != .chapter)
                        }
                        Spacer()
                    }.padding(.horizontal, 28).padding(.top, 18).padding(.bottom, 12)
                    Divider().background(store.theme.border.opacity(0.45))
                    SelectableTextEditor(requests: store.editorRequests, settings: store.settings,
                        buffer: store.editorBuffer, onTextChange: store.markEditorChanged,
                        onStatsChange: store.applyEditorStats).disabled(store.editorTarget == .none)
                    Divider().background(store.theme.border.opacity(0.45))
                    WritingStatusBar()
                }.frame(maxWidth: 920).background(store.theme.editorBackground)
                .overlay(Rectangle().stroke(store.theme.border.opacity(0.48), lineWidth: 1))
                Spacer(minLength: 24)
            }
        }
    }
    private var editorEyebrow: String {
        if let chapter = store.selectedChapter { return "第 \(chapter.meta.chapter) 章" }
        if let doc = store.selectedRelatedDoc { return "相关 / \(doc.category)" }
        return "编辑"
    }
}

struct WritingStatusBar: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        HStack(spacing: 10) {
            Text(documentLabel)
            Text("\(store.wordCounts.totalWords) 字")
            Text("·").foregroundColor(store.theme.mutedText)
            Text("当前段落 \(store.wordCounts.paragraphWords) 字")
            if store.wordCounts.selectedWords > 0 {
                Text("·").foregroundColor(store.theme.mutedText)
                Text("已选 \(store.wordCounts.selectedWords) 字").foregroundColor(store.theme.primaryText)
            }
            Spacer()
            Text(store.saveState)
        }.font(.caption).foregroundColor(store.theme.secondaryText).padding(.horizontal, 18)
        .padding(.vertical, 7).background(store.theme.editorBackground)
    }
    private var documentLabel: String {
        switch store.editorTarget {
        case .chapter: return "本章"
        case .related: return "资料"
        case .none: return "未打开"
        }
    }
}

struct DetailPane: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if store.editorTarget == .chapter {
                    GroupBox("章节管理") {
                        VStack(alignment: .leading, spacing: 12) {
                            Picker("状态", selection: $store.editorStatus) {
                                ForEach(chapterStatuses, id: \.0) { status, label in
                                    Text(label).tag(status)
                                }
                            }
                            TextField("预计发布日期", text: $store.editorPublishAt)
                            TextField("目标字数", text: $store.editorTargetWords)
                            Toggle("已发布", isOn: $store.editorPublished)
                        }.padding(.top, 4)
                    }
                } else if let doc = store.selectedRelatedDoc {
                    GroupBox("相关资料") {
                        VStack(alignment: .leading, spacing: 8) {
                            InfoRow("类别", doc.category)
                            InfoRow("文件", doc.relativePath)
                        }
                    }
                }
                GroupBox(store.editorTarget == .chapter ? "本章数据" : "资料数据") {
                    VStack(alignment: .leading, spacing: 8) {
                        InfoRow("当前字数", "\(store.wordCounts.totalWords)")
                        if store.editorTarget == .chapter {
                            InfoRow("目标差额", store.wordGapText())
                            InfoRow("文件", store.selectedChapter?.fileName ?? "-")
                        } else { InfoRow("文件", store.selectedRelatedDoc?.relativePath ?? "-") }
                    }
                }
                GroupBox("本机保存") {
                    VStack(alignment: .leading, spacing: 8) {
                        InfoRow("保存状态", store.saveState)
                        InfoRow("最近保存", store.lastSavedAt.isEmpty ? "本次尚未手动保存" : store.lastSavedAt)
                        InfoRow("快照", store.snapshots.isEmpty ? "暂无快照" : "\(store.snapshots.count) 份")
                        Button("显示作品文件夹") { store.revealSelectedProjectFolder() }
                        .buttonStyle(QuietButtonStyle())
                    }
                }
                if store.editorTarget == .chapter {
                    GroupBox("待补信息") {
                        Text(store.missingFields()).foregroundColor(store.theme.secondaryText)
                    }
                }
                GroupBox("快照") {
                    if store.snapshots.isEmpty {
                        Text("暂无快照").foregroundColor(store.theme.secondaryText)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(store.snapshots.prefix(8)) { snapshot in
                                Button(snapshot.label) { store.restoreSnapshot(snapshot) }
                                    .buttonStyle(QuietButtonStyle())
                            }
                        }
                    }
                }
            }.padding(16)
        }.background(store.theme.panelBackground)
    }
}

struct ReferenceDrawerView: View {
    let doc: RelatedDoc
    let text: String
    @EnvironmentObject var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(doc.title).font(.title3.weight(.semibold)).foregroundColor(store.theme.primaryText)
                Spacer()
                Button("主编辑") { store.openReferenceInEditor() }.buttonStyle(QuietButtonStyle())
                Button("关闭") { store.reference = nil }.buttonStyle(QuietButtonStyle())
            }.padding(14)
            Divider()
            referenceText
        }.background(store.theme.panelBackground)
    }

    private var referenceText: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    RelatedKindBadge(kind: doc.fileKind)
                    Text(doc.category).font(.caption).foregroundColor(store.theme.secondaryText)
                }
                Text(doc.title).font(.title3.weight(.semibold)).foregroundColor(store.theme.primaryText)
                Divider()
                Text(text.isEmpty ? "暂无内容" : text).font(.body).foregroundColor(store.theme.primaryText)
                    .lineSpacing(6).textSelection(.enabled)
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
