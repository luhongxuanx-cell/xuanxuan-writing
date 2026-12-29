import SwiftUI

struct SyncSettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("iCloud 同步").font(.title2.weight(.bold)).foregroundColor(store.theme.primaryText)
                Spacer()
                Button("完成") { dismiss() }.buttonStyle(QuietButtonStyle())
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(store.settings.syncEnabled ? "已连接共享文件夹" : "当前只保存在这台 Mac").font(.headline)
                    .foregroundColor(store.theme.primaryText)
                Text(store.settings.syncEnabled
                    ? "当前使用手动选择的作品文件夹。跨设备时，两端应选择同一个 iCloud Drive 文件夹。"
                    : "选择含 projects.json 和 projects 的文件夹。不会自动复制或合并本机作品。")
                    .foregroundColor(store.theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if store.settings.syncEnabled {
                    Text(store.settings.syncRootPath).font(.caption)
                        .foregroundColor(store.theme.mutedText).lineLimit(3)
                    Text("已连接文件夹，跨设备同步进度请在 iCloud Drive 确认。").font(.caption)
                        .foregroundColor(store.theme.secondaryText)
                }
            }.padding(14).background(store.theme.cardBackground)
            .outlined(radius: 10, color: store.theme.border)
            HStack {
                if store.settings.syncEnabled {
                    Button("显示同步文件夹") { store.revealSyncFolder() }.buttonStyle(QuietButtonStyle())
                    Button("返回本机演示库") { store.disableICloudSync() }.buttonStyle(QuietButtonStyle())
                } else { Button("选择共享文件夹") { store.enableICloudSync() }.buttonStyle(PrimaryButtonStyle()) }
                Spacer()
            }
            Text("两端选择同一文件夹后，请等文件传输完成再接续编辑。").font(.caption).foregroundColor(store.theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }.padding(22).background(store.theme.panelBackground)
    }
}

struct ProjectForm: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    private let editing: Bool
    @State private var name: String
    @State private var description: String

    init(project: WritingProject? = nil) {
        editing = project != nil
        _name = State(initialValue: project?.name ?? "")
        _description = State(initialValue: project?.description ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(editing ? "编辑书名" : "新建作品").font(.title2.weight(.bold))
            TextField(editing ? "书名" : "作品名", text: $name)
            TextField("简介（可选）", text: $description, axis: .vertical).lineLimit(3...5)
            if editing { Text("只改显示名称，不移动作品文件夹。").font(.caption).foregroundStyle(.secondary) }
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button(editing ? "保存" : "创建并进入") {
                    if editing {
                        store.updateProjectDetails(name: name, description: description)
                    } else {
                        store.showingNewProject = false
                        store.createProject(name: name, description: description)
                    }
                }.buttonStyle(PrimaryButtonStyle()).disabled(name.trimmed.isEmpty)
            }
        }.padding(22)
    }
}

struct NewDocumentForm: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let chapter: Bool
    @State private var title: String
    @State private var category = relatedCategories[0]
    @State private var fileKind: RelatedDocKind = .markdown

    init(chapter: Bool) {
        self.chapter = chapter
        _title = State(initialValue: chapter ? "新章节" : "新资料")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(chapter ? "新建章节" : "新建资料").font(.title2.weight(.bold))
            TextField(chapter ? "章节标题" : "资料标题", text: $title)
            if !chapter { noteOptions }
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button(chapter ? "创建" : "创建并打开") {
                    if chapter {
                        store.showingNewChapter = false
                        store.createChapter(title: title)
                    } else { store.createRelatedDoc(title: title, category: category, fileKind: fileKind) }
                }.buttonStyle(PrimaryButtonStyle()).disabled(!chapter && title.trimmed.isEmpty)
            }
        }.padding(22)
    }

    @ViewBuilder private var noteOptions: some View {
        Picker("分类", selection: $category) {
            ForEach(relatedCategories, id: \.self) { Text($0).tag($0) }
        }.pickerStyle(.segmented)
        Picker("格式", selection: $fileKind) {
            ForEach(RelatedDocKind.allCases) { Text($0.title).tag($0) }
        }.pickerStyle(.segmented)
        Text(fileKind == .markdown ? "Markdown 适合写设定和大纲；TXT 会保持纯文本格式。" : "TXT 会创建为纯文本文件，之后像正文一样编辑。")
            .font(.caption).foregroundStyle(.secondary)
    }
}

struct PhonePreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppStore
    let title: String
    let bodyText: String
    var paragraphs: [String] { readingParagraphs(bodyText) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title.isEmpty ? "未命名章节" : title).font(.headline)
                    .foregroundColor(store.theme.editorText).lineLimit(1)
                Spacer()
                Button("返回编辑") { dismiss() }.buttonStyle(QuietButtonStyle())
                .keyboardShortcut(.escape, modifiers: [])
            }.padding()
            Divider()
            HStack(spacing: 8) {
                PreviewAdjustButton("A-") { store.adjust(\.phonePreviewFontSize, by: -1) }
                Text("\(Int(store.settings.phonePreviewFontSize))").font(.caption.weight(.semibold))
                    .foregroundColor(store.theme.secondaryText).frame(width: 28)
                PreviewAdjustButton("A+") { store.adjust(\.phonePreviewFontSize, by: 1) }
                Divider().frame(height: 18)
                PreviewAdjustButton("窄") { store.adjust(\.phonePreviewHorizontalPadding, by: -4) }
                Text("边距").font(.caption).foregroundColor(store.theme.secondaryText)
                PreviewAdjustButton("宽") { store.adjust(\.phonePreviewHorizontalPadding, by: 4) }
                Divider().frame(height: 18)
                PreviewAdjustButton("紧") { store.adjust(\.phonePreviewLineSpacing, by: -1) }
                Text("行距").font(.caption).foregroundColor(store.theme.secondaryText)
                PreviewAdjustButton("松") { store.adjust(\.phonePreviewLineSpacing, by: 1) }
                Spacer()
            }.padding(.horizontal, 14).padding(.vertical, 8).background(store.theme.panelBackground)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                        Text("　　\(paragraph)")
                            .font(Font.custom(store.settings.fontName, size: store.settings.phonePreviewFontSize))
                            .foregroundColor(store.theme.editorText)
                            .lineSpacing(store.settings.phonePreviewLineSpacing)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.padding(.horizontal, store.settings.phonePreviewHorizontalPadding).padding(.top, 46)
                .padding(.bottom, 90)
            }
        }.background(store.theme.editorBackground)
    }
}

struct PreviewAdjustButton: View {
    @EnvironmentObject var store: AppStore
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(title, action: action).font(.caption.weight(.semibold)).buttonStyle(.plain)
            .foregroundColor(store.theme.primaryText).padding(.horizontal, 9).padding(.vertical, 5)
            .background(store.theme.cardBackground)
            .outlined(radius: 7, color: store.theme.border)
    }
}
