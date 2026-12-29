import SwiftUI

struct DashboardBar: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        HStack(spacing: 12) {
            Button("书架") { store.backToShelf() }.buttonStyle(QuietButtonStyle())
            ChapterToolbarControl()
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(store.selectedProject?.name ?? appDisplayName).font(.headline.weight(.semibold))
                        .foregroundColor(store.theme.primaryText).lineLimit(1)
                    if let project = store.selectedProject {
                        Button("改名") { store.editingProject = project }.font(.caption)
                            .buttonStyle(BorderlessButtonStyle())
                            .foregroundColor(store.theme.secondaryText)
                    }
                }
                Text(subtitle).font(.caption).foregroundColor(store.theme.secondaryText).lineLimit(1)
            }.frame(minWidth: 220, alignment: .leading)
            Spacer(minLength: 16)
            SaveStatePill()
            Button("保存") { store.saveNow() }.buttonStyle(PrimaryButtonStyle())
            Button("预览") { store.openPhonePreview() }.buttonStyle(QuietButtonStyle())
            Button("命令") { store.showingCommandPalette = true }.buttonStyle(QuietButtonStyle())
                .keyboardShortcut("k", modifiers: [.command])
            MoreToolsMenu()
        }.padding(.horizontal, 16).padding(.vertical, 9).background(store.theme.appBackground)
    }
    private var subtitle: String {
        if let chapter = store.selectedChapter { return "第 \(chapter.meta.chapter) 章 · \(chapter.meta.title)" }
        if let doc = store.selectedRelatedDoc { return "相关 · \(doc.category) · \(doc.title)" }
        return store.stats.nextChapterTitle.isEmpty ? "暂无下一章" : "下一章：\(store.stats.nextChapterTitle)"
    }
}

struct ChapterToolbarControl: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        HStack(spacing: 6) {
            Button {
                store.showingChapterNavigator.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text("章节").font(.callout.weight(.semibold))
                    Text(currentChapterText).font(.caption).lineLimit(1)
                    Text("▾").font(.caption.weight(.bold))
                }.frame(maxWidth: 260, alignment: .leading)
            }.buttonStyle(QuietButtonStyle()).keyboardShortcut("j", modifiers: [.command])
            .popover(isPresented: $store.showingChapterNavigator, arrowEdge: .bottom) {
                ChapterNavigatorPanel().environmentObject(store).frame(width: 430, height: 560)
            }
            Button("新章") { store.showingNewChapter = true }.buttonStyle(PrimaryButtonStyle())
            Button("删除") {
                if let chapter = store.selectedChapter { store.requestDeleteChapter(chapter) }
            }.buttonStyle(QuietButtonStyle(destructive: true)).disabled(store.selectedChapter == nil)
        }
    }
    private var currentChapterText: String {
        guard let chapter = store.selectedChapter else { return "未打开章节" }
        let title = chapter.displayTitle
        return "第 \(chapter.meta.chapter) 章 · \(title)"
    }
}

struct ChapterNavigatorPanel: View {
    @EnvironmentObject var store: AppStore
    @State private var search = ""
    @State private var filter = ChapterFilter.all

    var body: some View {
        let filteredChapters = filter.matching(store.chapters, search: search)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("章节目录").font(.headline.weight(.semibold))
                        .foregroundColor(store.theme.primaryText)
                    Text(store.selectedChapter.map { "当前：第 \($0.meta.chapter) 章 \($0.meta.title)" } ?? "当前未打开章节")
                        .font(.caption).foregroundColor(store.theme.secondaryText).lineLimit(1)
                }
                Spacer()
                Button("+ 新章") { store.showingNewChapter = true }.buttonStyle(PrimaryButtonStyle())
            }
            HStack(spacing: 8) {
                Button("上一章") { store.selectAdjacentChapter(offset: -1) }.buttonStyle(QuietButtonStyle())
                    .disabled(store.adjacentChapter(offset: -1) == nil)
                Button("下一章") { store.selectAdjacentChapter(offset: 1) }.buttonStyle(QuietButtonStyle())
                    .disabled(store.adjacentChapter(offset: 1) == nil)
                Spacer()
                ChapterStatusMenu(selection: $filter)
            }
            ChapterSearch(search: $search)
            Divider().background(store.theme.border.opacity(0.5))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(filteredChapters) { chapter in
                        HStack(spacing: 6) {
                            Button {
                                store.selectChapter(chapter)
                                store.showingChapterNavigator = false
                            } label: { ChapterRow(chapter: chapter) }.buttonStyle(.plain)
                            Button("删除") { store.requestDeleteChapter(chapter) }.buttonStyle(.plain)
                            .font(.caption.weight(.semibold)).foregroundColor(.red).padding(.horizontal, 6)
                            .padding(.vertical, 5).background(store.theme.cardBackground.opacity(0.72))
                            .outlined(radius: 7, color: store.theme.border.opacity(0.55))
                        }
                        Divider().background(store.theme.border.opacity(0.45))
                    }
                }.padding(.vertical, 4)
            }
            if filteredChapters.isEmpty {
                Text("没有匹配的章节。").font(.caption).foregroundColor(store.theme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 12)
            }
        }.padding(14).background(store.theme.panelBackground)
    }
}

struct MoreToolsMenu: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        Menu("更多") {
            Menu("模式") {
                Button("写作模式（专注）") { store.setWorkspaceMode(.writing) }
                Button("整理模式") { store.setWorkspaceMode(.organizing) }
                Button("参照模式") { store.setWorkspaceMode(.referencing) }
            }
            Button("打开命令盘") { store.showingCommandPalette = true }.keyboardShortcut("k", modifiers: [.command])
            Divider()
            Button("分段") { store.requestFormat() }
            Button("查找替换") { store.showingFindReplace = true }.keyboardShortcut("f", modifiers: [.command])
            Button("校对") { store.requestProofread() }
            Button("导出图片") { store.exportChapterImage() }
            Button("导入 TXT") { store.importTextDoc() }
            Divider()
            Menu("主题") {
                ForEach(writingThemes) { theme in
                    Button(theme.name) { store.setTheme(theme.id) }
                }
            }
            Menu("字号") {
                Button("A-") { store.adjust(\.fontSize, by: -1) }.disabled(store.settings.fontSize <= 14)
                Button("A+") { store.adjust(\.fontSize, by: 1) }.disabled(store.settings.fontSize >= 28)
                Text("当前 \(Int(store.settings.fontSize))")
            }
            Divider()
            Button(store.settings.syncEnabled ? "同步设置" : "开启同步") { store.showingSyncSettings = true }
        }.menuStyle(.borderlessButton).foregroundColor(store.theme.primaryText).padding(.horizontal, 10)
        .padding(.vertical, 6).background(store.theme.cardBackground)
        .outlined(radius: 8, color: store.theme.border.opacity(0.7))
    }
}

struct SaveStatePill: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        Text(store.saveState).font(.caption.weight(.semibold))
            .foregroundColor(store.saveState == "保存失败" ? .red : store.theme.secondaryText)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(store.theme.cardBackground.opacity(0.78))
            .overlay(Capsule().stroke(store.theme.border)).clipShape(Capsule())
    }
}
