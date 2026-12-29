import SwiftUI
import AppKit
import Foundation

typealias TestLibrary = FileService

@main
struct MacSmoke {
    private static func checkWorkspaceTransitions() throws {
        var errors: [String] = []
        let store = AppStore { title, _ in errors.append(title) }
        store.boot()
        store.createProject(name: "临时灯塔", description: "")
        let project = try require(store.selectedProject)
        precondition(store.chapters.isEmpty && store.editorTarget == .related)
        store.createChapter(title: "初稿")
        store.editorTitle = "  潮声  "
        store.editorTargetWords = "300"
        store.editorPublishAt = "2027-03-01"
        store.editorStatus = "ready"
        store.editorBuffer.text = "潮水退去"
        store.createChapter(title: "夜航")
        precondition(store.stats.totalChapters == 2 && store.stats.supportUpdates == 1)
        precondition(store.adjacentChapter(offset: 1) == nil)
        store.selectAdjacentChapter(offset: -1)
        precondition(store.editorTitle == "潮声" && store.editorBuffer.text == "潮水退去")
        precondition(store.editorTargetWords == "300" && store.editorPublishAt == "2027-03-01")
        precondition(store.wordGapText() == "-296" && store.adjacentChapter(offset: -1) == nil)
        store.editorStatus = "published"
        store.selectAdjacentChapter(offset: 1)
        precondition(store.chapters[0].meta.published && !store.chapters[0].meta.publishedAt.isEmpty)
        precondition(store.editorTitle == "夜航" && store.stats.totalWords == 4)

        store.createRelatedDoc(title: "潮汐表", category: "作品设定", fileKind: .text)
        let note = try require(store.selectedRelatedDoc)
        precondition(store.selectedChapter == nil && store.editorTargetWords.isEmpty)
        store.setWorkspaceMode(.referencing)
        store.editorBuffer.text = "八点"
        precondition(store.saveNow() && store.reference?.body == "八点")
        store.editorBuffer.text = "九点"
        precondition(store.saveNow())
        let snapshot = try require(store.snapshots.first { $0.fileName == "latest.md" })
        store.editorBuffer.text = "十点"
        store.restoreSnapshot(snapshot)
        precondition(store.editorBuffer.text == "八点" && store.reference?.body == "八点")
        let restored = try FileService().readRelatedDoc(project: project, doc: note)
        precondition(restored.body == "八点")
        store.setWorkspaceMode(.organizing)
        precondition(store.reference == nil)
        store.backToShelf()
        precondition(store.selectedProject == nil && store.editorTarget == .none && store.snapshots.isEmpty)
        store.openProject(project)
        precondition(store.editorTitle == "夜航" && store.stats.totalChapters == 2)

        store.adjust(\.phonePreviewFontSize, by: 100)
        store.adjust(\.phonePreviewHorizontalPadding, by: -100)
        store.adjust(\.phonePreviewLineSpacing, by: 100)
        let settings = try FileService().loadSettings()
        precondition(settings.phonePreviewFontSize == 28 && settings.phonePreviewHorizontalPadding == 18)
        precondition(settings.phonePreviewLineSpacing == 20 && errors.isEmpty)
    }

    private static func require<T>(_ value: T?, line: UInt = #line) throws -> T {
        guard let value else { throw AppError("Unexpected nil in workspace test at line \(line)") }
        return value
    }

    static func main() throws {
        precondition(ProcessInfo.processInfo.environment["XUANXUAN_DEMO_ROOT"] != nil)
        _ = NSApplication.shared
        let service = FileService()
        let projects = try service.loadProjects()
        precondition(projects.count == 1 && projects[0].id == "lighthouse-demo")
        let project = projects[0]
        precondition(project.path.hasPrefix(appSupportRoot.path + "/projects/"))
        let chapters = try service.listChapters(project: project)
        precondition(chapters.count == 3)
        let original = chapters[0]
        precondition(ChapterFilter.drafting.matching(chapters, search: "灯室").map(\.id) == [chapters[1].id])
        precondition(ChapterFilter.published.matching(chapters, search: "").isEmpty)
        try service.saveChapter(project: project, fileName: original.fileName, meta: original.meta, body: original.body + "\nSAVE_ROUNDTRIP")
        let reread = try service.readChapter(project: project, fileName: original.fileName)
        precondition(reread.body.contains("SAVE_ROUNDTRIP"))
        try service.saveChapter(project: project, fileName: original.fileName, meta: original.meta, body: original.body)
        let docs = try service.listRelatedDocs(project: project)
        precondition(docs.contains { $0.fileKind == .text })
        let txt = docs.first { $0.fileKind == .text }!
        let before = try service.readRelatedDoc(project: project, doc: txt)
        try service.saveRelatedDoc(project: project, doc: txt, body: before.body + "\nTXT_ROUNDTRIP")
        let updatedTXT = try service.readRelatedDoc(project: project, doc: txt)
        precondition(updatedTXT.body.contains("TXT_ROUNDTRIP"))
        try service.saveRelatedDoc(project: project, doc: txt, body: before.body)
        let matches = rangesForFind("收音机", in: original.body, options: FindReplaceOptions())
        precondition(matches.count == 1)
        let sample = "🌙 word wordy WORD"
        let exact = FindReplaceOptions(caseSensitive: false, wholeWord: true)
        let fullMatches = rangesForFind("word", in: sample, options: exact)
        precondition(fullMatches == [NSRange(location: 3, length: 4), NSRange(location: 14, length: 4)])
        precondition(rangesForFind("word", in: sample, selectedRange: fullMatches[1], options: exact) == [fullMatches[1]])
        let editor = AppStore()
        editor.boot()
        editor.openProject(project)
        editor.openRelatedReference(txt)
        precondition(editor.reference?.body == before.body)
        let host = NSHostingView(rootView: EditorPane().environmentObject(editor))
        host.frame = NSRect(x: 0, y: 0, width: 800, height: 650)
        // Attach the real editor to an offscreen window so AppKit provides its undo manager.
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        func renderedTextView(_ view: NSView) -> NSTextView? {
            if let text = view as? NSTextView, text.delegate is SelectableTextEditor.Coordinator { return text }
            return view.subviews.lazy.compactMap(renderedTextView).first
        }
        func render() {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        render()
        guard let textView = renderedTextView(host) else { preconditionFailure("Missing editor") }
        let beforeDrag = try Data(contentsOf: settingsURL)
        for width in 190...265 { editor.settings.sidebarWidth = Double(width) }
        let duringDrag = try Data(contentsOf: settingsURL)
        precondition(beforeDrag == duringDrag)
        editor.saveSettings()
        let widthAfter = try service.loadSettings().sidebarWidth
        precondition(widthAfter == 265)
        editor.setTheme("xuanye")
        editor.adjust(\.fontSize, by: 2)
        render()
        func runFind(_ action: FindReplaceAction) {
            editor.runFindReplace(action: action, find: "收音机", replacement: "无线电", options: FindReplaceOptions())
            render()
        }
        let beforeFind = textView.string
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        runFind(.replaceSelection)
        precondition(textView.string == beforeFind, "An empty selection must not replace the entire chapter")
        runFind(.findPrevious)
        precondition(textView.selectedRange() == matches[0])
        runFind(.findNext)
        precondition(textView.selectedRange() == matches[0])
        editor.runFindReplace(action: .replaceAll, find: "收音机", replacement: "无线电", options: FindReplaceOptions())
        render()
        precondition(textView.string.contains("无线电") && editor.editorBuffer.text == textView.string)
        textView.setSelectedRange((textView.string as NSString).range(of: "无线电"))
        render()
        precondition(editor.wordCounts.selectedWords == 3 && editor.wordCounts.totalWords == countWords(textView.string))
        precondition(textView.font?.pointSize == editor.settings.editorFont.pointSize)
        precondition(textView.textColor == editor.settings.editorTextNSColor)
        let selected = textView.selectedRange()
        let beforeEdit = textView.string
        // A command-line test has no AppKit event loop to delimit typing events.
        precondition(window.makeFirstResponder(textView))
        let undo = try require(textView.undoManager)
        undo.removeAllActions()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        textView.insertText("广播站", replacementRange: selected)
        textView.breakUndoCoalescing()
        undo.endUndoGrouping()
        render()
        let cursor = textView.selectedRange()
        let afterEdit = textView.string
        precondition(afterEdit != beforeEdit && editor.saveNow())
        render()
        precondition(textView.selectedRange() == cursor && textView.undoManager?.canUndo == true)
        undo.undo()
        render()
        precondition(textView.string == beforeEdit, "Undo did not restore the selection")
        precondition(editor.editorBuffer.text == beforeEdit, "Undo did not update the buffer")
        precondition(editor.saveState == "未保存" && editor.saveNow())
        let undone = try service.readChapter(project: project, fileName: original.fileName)
        precondition(undone.body == beforeEdit)
        undo.redo()
        undo.groupsByEvent = true
        render()
        precondition(textView.string == afterEdit && editor.editorBuffer.text == afterEdit)
        precondition(editor.saveNow())
        let redone = try service.readChapter(project: project, fileName: original.fileName)
        precondition(redone.body == afterEdit)
        textView.string = ""
        textView.didChangeText()
        render()
        precondition(editor.editorBuffer.text.isEmpty && textView.string.isEmpty)
        precondition(editor.wordCounts == EditorStats())
        editor.openReferenceInEditor()
        render()
        precondition(!undo.canUndo && !undo.canRedo)
        precondition(editor.editorTarget == .related && editor.reference == nil)
        precondition(textView.string == before.body && editor.lastSavedAt.isEmpty)
        editor.selectChapter(original)
        render()
        precondition(editor.editorTarget == .chapter && textView.string.isEmpty)
        textView.string = original.body
        textView.didChangeText()
        precondition(editor.saveNow())
        let imageURL = appSupportRoot.appendingPathComponent("export.png")
        try service.exportChapterImage(title: original.meta.title, body: original.body, settings: .defaults, to: imageURL)
        precondition(NSImage(contentsOf: imageURL) != nil)
        // Imported registries must never retain paths pointing outside the selected root.
        var object = try JSONSerialization.jsonObject(with: Data(contentsOf: service.registryFileURL)) as! [String: Any]
        var entries = object["projects"] as! [[String: Any]]
        entries[0]["path"] = "/unselected-private-location/lighthouse-demo"
        object["projects"] = entries
        try JSONSerialization.data(withJSONObject: object).write(to: service.registryFileURL)
        let normalized = try service.loadProjects()
        precondition(normalized[0].path == project.path)
        var selectedSettings = AppSettings.defaults
        selectedSettings.syncEnabled = true
        selectedSettings.syncRootPath = appSupportRoot.appendingPathComponent("selected-empty").path
        let selectedProjects = try FileService(settings: selectedSettings).loadProjects()
        precondition(selectedProjects.isEmpty, "Selecting an empty root must not merge local projects")
        let dataBefore = try Data(contentsOf: service.registryFileURL)
        _ = try FileService().loadProjects()
        let dataAfter = try Data(contentsOf: service.registryFileURL)
        precondition(dataAfter == dataBefore)
        let extended = "---\ntitle: 测试\nchapter: 1\ncustom:\n  title: 保留\n  tags: [A, B]\n# note\n---\n\n  正文\n"
        try extended.write(to: original.url, atomically: true, encoding: .utf8)
        let custom = try service.readChapter(project: project, fileName: original.fileName)
        precondition(custom.meta.title == "测试")
        try service.saveChapter(project: project, fileName: original.fileName, meta: custom.meta, body: custom.body)
        let rewritten = try String(contentsOf: original.url, encoding: .utf8)
        guard rewritten.contains("custom:\n  title: 保留\n  tags: [A, B]\n# note"), rewritten.hasSuffix("\n\n  正文\n") else {
            print("FAIL metadata/whitespace", rewritten)
            exit(1)
        }
        let missing = Snapshot(fileName: "missing.md", createdAt: Date(), url: appSupportRoot.appendingPathComponent("missing.md"))
        do {
            try service.restoreSnapshot(project: project, key: original.fileName, targetURL: original.url, snapshot: missing)
            preconditionFailure("A missing snapshot cannot succeed")
        } catch {
            guard (try? Data(contentsOf: original.url)) == Data(rewritten.utf8) else {
                print("FAIL missing snapshot removed original")
                exit(1)
            }
        }
        let snapshot = try service.listSnapshots(project: project, key: original.fileName).first!
        try service.restoreSnapshot(project: project, key: original.fileName, targetURL: original.url, snapshot: snapshot)
        let restored = try String(contentsOf: original.url, encoding: .utf8)
        precondition(restored == extended)
        let backups = try service.listSnapshots(project: project, key: original.fileName)
        precondition(backups.contains { (try? String(contentsOf: $0.url, encoding: .utf8)) == rewritten })
        let shared = appSupportRoot.appendingPathComponent("shared")
        try DemoWorkspace.installIfNeeded(at: shared)
        selectedSettings.syncRootPath = shared.path
        try service.saveSettings(selectedSettings)
        let model = AppStore()
        model.boot()
        model.openProject(model.projects[0])
        model.editorBuffer.text = "切换前的测试内容"
        model.disableICloudSync()
        guard model.selectedProject == nil, model.editorBuffer.text.isEmpty, !model.settings.syncEnabled else {
            print("FAIL switched roots with old editor")
            exit(1)
        }
        let other = FileService(settings: selectedSettings)
        let sharedProject = try other.loadProjects()[0]
        let switched = try other.listChapters(project: sharedProject)
        precondition(switched[0].body == "切换前的测试内容")
        let untouched = try String(contentsOf: original.url, encoding: .utf8)
        precondition(untouched == extended)
        var alerts = 0
        let failing = AppStore { _, _ in alerts += 1 }
        failing.boot()
        failing.openProject(failing.projects[0])
        let current = failing.selectedChapter!
        failing.editorBuffer.text = "不能丢的草稿"
        let fm = FileManager.default
        let drafts = current.url.deletingLastPathComponent()
        let moved = drafts.appendingPathExtension("offline")
        try fm.moveItem(at: drafts, to: moved)
        let offlineChapters = try service.listChapters(project: project)
        precondition(offlineChapters.isEmpty && !fm.fileExists(atPath: drafts.path))
        failing.selectChapter(failing.chapters[1])
        failing.selectRelatedDoc(failing.relatedDocs[0])
        failing.backToShelf()
        failing.switchLibrary(to: shared)
        let delegate = AppDelegate(store: failing)
        precondition(delegate.windowShouldClose(NSWindow()) == false)
        precondition(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateCancel)
        precondition(!failing.saveNow() && alerts == 7)
        precondition(failing.selectedChapter?.id == current.id && !failing.settings.syncEnabled)
        precondition(failing.editorBuffer.text == "不能丢的草稿")
        try fm.moveItem(at: moved, to: drafts)
        precondition(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateNow)
        precondition(failing.saveNow())
        let retried = try service.readChapter(project: project, fileName: current.fileName)
        precondition(retried.body == "不能丢的草稿")
        failing.switchLibrary(to: original.url)
        precondition(!failing.settings.syncEnabled && failing.selectedChapter != nil)
        failing.switchLibrary(to: shared)
        precondition(failing.settings.syncEnabled && failing.selectedChapter == nil)
        failing.openProject(failing.projects[0])
        let earlier = failing.selectedChapter!
        failing.editorBuffer.text = "保存作为快照"
        precondition(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateNow)
        precondition(failing.saveNow())
        failing.editorBuffer.text = "待恢复章节"
        precondition(delegate.applicationShouldTerminate(NSApplication.shared) == .terminateNow)
        precondition(failing.saveNow())
        guard let latest = failing.snapshots.first(where: { $0.fileName == "latest.md" }) else {
            print("FAIL snapshot list not refreshed")
            exit(1)
        }
        failing.editorBuffer.text = "恢复前仍未保存的正文"
        failing.restoreSnapshot(latest)
        guard failing.editorBuffer.text == "保存作为快照",
              failing.chapters.first(where: { $0.id == earlier.id })?.body == "保存作为快照" else {
            print("FAIL restored editor and chapter list disagree")
            exit(1)
        }
        precondition(failing.snapshots.contains {
            (try? String(contentsOf: $0.url, encoding: .utf8))?.contains("恢复前仍未保存的正文") == true
        })
        try checkProjectNotes(in: service)
        let newBook = try service.createProject(name: "改名测试", description: "")
        editor.editingProject = newBook
        editor.updateProjectDetails(name: "新的书名", description: "虚构简介")
        let renamed = try service.loadProjects().first { $0.id == newBook.id }
        precondition(editor.editingProject == nil && renamed?.path == newBook.path && renamed?.name == "新的书名")
        try checkWorkspaceTransitions()
        print("PASS Mac: demo, navigation, TXT, editor, undo/redo, PNG, metadata, snapshots, root switch, failed save and retry")
    }
}
