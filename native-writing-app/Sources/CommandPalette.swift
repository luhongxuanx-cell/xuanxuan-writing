import SwiftUI

struct FindReplacePanel: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var findText = ""
    @State private var replacement = ""
    @State private var caseSensitive = false
    @State private var wholeWord = false
    @State private var message = ""
    private var options: FindReplaceOptions {
        FindReplaceOptions(caseSensitive: caseSensitive, wholeWord: wholeWord)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("查找替换").font(.title2.weight(.bold)).foregroundColor(store.theme.primaryText)
                Spacer()
                Button("完成") { dismiss() }.buttonStyle(QuietButtonStyle())
            }
            VStack(alignment: .leading, spacing: 10) {
                TextField("查找内容", text: $findText).textFieldStyle(.roundedBorder)
                TextField("替换为", text: $replacement).textFieldStyle(.roundedBorder)
                HStack {
                    Toggle("区分大小写", isOn: $caseSensitive)
                    Toggle("完整词匹配", isOn: $wholeWord)
                }.font(.caption).foregroundColor(store.theme.secondaryText)
            }
            HStack(spacing: 8) {
                Button("上一个") { run(.findPrevious) }
                Button("下一个") { run(.findNext) }
                Button("替换当前") { run(.replaceCurrent) }
                Button("替换选区") { run(.replaceSelection) }
                Button("全部替换") { confirmReplaceAll() }.buttonStyle(PrimaryButtonStyle())
            }.buttonStyle(QuietButtonStyle()).disabled(findText.isEmpty)
            Text(message.isEmpty ? "只作用于当前打开的章节或资料；全部替换前会确认数量。" : message).font(.caption)
                .foregroundColor(store.theme.mutedText).fixedSize(horizontal: false, vertical: true)
        }.padding(22).background(store.theme.panelBackground)
    }

    private func run(_ action: FindReplaceAction) {
        store.runFindReplace(action: action, find: findText, replacement: replacement, options: options)
        if action == .replaceSelection { message = "已尝试替换当前选区。" }
    }

    private func confirmReplaceAll() {
        let count = store.findReplaceCount(find: findText, options: options)
        guard count > 0 else {
            message = "没有找到匹配内容。"
            return
        }
        let alert = NSAlert()
        alert.messageText = "确认全部替换？"
        alert.informativeText = "将在当前文本中替换 \(count) 处。这个操作可以用 Command+Z 撤回。"
        alert.addButton(withTitle: "替换")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            run(.replaceAll)
            message = "已替换 \(count) 处。"
        }
    }
}

struct CommandPaletteView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let keyword = query.trimmed.lowercased()

        func matches<T>(_ items: [T], initial: Int, text: (T) -> String) -> [T] {
            if keyword.isEmpty { return Array(items.prefix(initial)) }
            return items.filter { text($0).lowercased().contains(keyword) }
        }
        let matchingChapters = matches(store.chapters, initial: 6) { $0.searchText }
        let matchingDocs = matches(store.relatedDocs, initial: 8) {
            "\($0.title) \($0.category) \($0.relativePath) \($0.fileKind.badge)"
        }
        let matchingTools = matches(PaletteTool.defaults, initial: .max) { "\($0.title) \($0.note)" }
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("命令").font(.title2.weight(.bold)).foregroundColor(store.theme.primaryText)
                Spacer()
                Button("关闭") { dismiss() }.buttonStyle(QuietButtonStyle())
                    .keyboardShortcut(.escape, modifiers: [])
            }
            TextField("搜索章节、资料、TXT 或工具", text: $query).textFieldStyle(.plain).font(.title3)
                .foregroundColor(store.theme.primaryText).padding(.horizontal, 14)
                .padding(.vertical, 11).background(store.theme.inputBackground)
                .outlined(radius: 12, color: store.theme.border.opacity(0.75))
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !matchingChapters.isEmpty {
                        CommandSectionTitle("章节")
                        ForEach(matchingChapters.prefix(12)) { chapter in
                            CommandRow(
                                icon: "第 \(chapter.numberLabel)",
                                title: chapter.displayTitle,
                                note: "\(chapter.wordCount) 字 · \(statusLabels[chapter.meta.status] ?? "待补")",
                                actionTitle: "打开"
                            ) {
                                store.selectChapter(chapter)
                                dismiss()
                            }
                        }
                    }
                    if !matchingDocs.isEmpty {
                        CommandSectionTitle("资料")
                        ForEach(matchingDocs.prefix(14)) { doc in
                            CommandRow(
                                icon: doc.fileKind.badge,
                                title: doc.title,
                                note: "\(doc.category) · \(doc.relativePath)",
                                actionTitle: "参照",
                                secondaryTitle: "编辑",
                                secondaryAction: {
                                    store.selectRelatedDoc(doc)
                                    dismiss()
                                }
                            ) {
                                store.openRelatedReference(doc)
                                dismiss()
                            }
                        }
                    }
                    if !matchingTools.isEmpty {
                        CommandSectionTitle("工具")
                        ForEach(matchingTools) { tool in
                            CommandRow(icon: tool.icon, title: tool.title, note: tool.note, actionTitle: "执行") {
                                tool.perform(store)
                                dismiss()
                            }
                        }
                    }
                }.padding(.vertical, 6)
            }
        }.padding(22).background(store.theme.panelBackground)
    }
}

private struct PaletteTool: Identifiable {
    var id: String { title }
    let icon, title, note: String
    let perform: (AppStore) -> Void
    static let defaults: [PaletteTool] = [
        .init(icon: "写", title: "写作模式", note: "只保留正文纸面") { $0.setWorkspaceMode(.writing) },
        .init(icon: "整", title: "整理模式", note: "打开目录和管理栏") { $0.setWorkspaceMode(.organizing) },
        .init(icon: "参", title: "参照模式", note: "右侧呼出资料") { $0.setWorkspaceMode(.referencing) },
        .init(icon: "+", title: "新建章节", note: "创建下一章") { $0.showingNewChapter = true },
        .init(icon: "+", title: "新建资料", note: "创建 MD 或 TXT 资料") { $0.showingNewRelatedDoc = true },
        .init(icon: "TXT", title: "导入 TXT", note: "复制 txt 到当前作品") { $0.importTextDoc() },
        .init(icon: "段", title: "自动分段", note: "整理当前选区或全文段落") { $0.requestFormat() },
        .init(icon: "找", title: "查找替换", note: "只处理当前文档") { $0.showingFindReplace = true },
        .init(icon: "校", title: "中文校对", note: "打开系统拼写检查") { $0.requestProofread() },
        .init(icon: "预", title: "手机预览", note: "查看手机阅读效果") { $0.openPhonePreview() },
        .init(icon: "图", title: "导出章节图片", note: "生成当前章节图片") { $0.exportChapterImage() },
        .init(icon: "云", title: "同步设置", note: "查看或开启 iCloud Drive") { $0.showingSyncSettings = true }
    ]
}

struct CommandSectionTitle: View {
    @EnvironmentObject var store: AppStore
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.caption.weight(.bold)).foregroundColor(store.theme.secondaryText)
            .padding(.top, 4)
    }
}

struct CommandRow: View {
    @EnvironmentObject var store: AppStore
    let icon: String
    let title: String
    let note: String
    let actionTitle: String
    var secondaryTitle: String?
    var secondaryAction: (() -> Void)?
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(icon).font(.caption.weight(.bold)).foregroundColor(store.theme.accent)
                .frame(width: 34, height: 28).background(store.theme.cardBackground)
                .outlined(radius: 8, color: store.theme.border.opacity(0.65))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.callout.weight(.semibold)).foregroundColor(store.theme.primaryText)
                    .lineLimit(1)
                Text(note).font(.caption).foregroundColor(store.theme.secondaryText).lineLimit(1)
            }
            Spacer()
            if let secondaryTitle, let secondaryAction {
                Button(secondaryTitle, action: secondaryAction).buttonStyle(QuietButtonStyle())
            }
            Button(actionTitle, action: action).buttonStyle(PrimaryButtonStyle())
        }.padding(10).background(store.theme.cardBackground.opacity(0.56))
        .outlined(radius: 12, color: store.theme.border.opacity(0.45))
    }
}
