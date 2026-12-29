import Foundation

typealias TestLibrary = ICloudWritingStore

@main
struct CoreSmoke {
    @MainActor static func main() async throws {
        precondition(ProcessInfo.processInfo.environment["XUANXUAN_DEMO_ROOT"] != nil)
        let store = ICloudWritingStore()
        let projects = try store.loadProjects()
        precondition(projects.count == 1 && projects[0].id == "lighthouse-demo")
        let project = projects[0]
        let chapters = try store.listChapters(project: project)
        precondition(chapters.count == 3)
        var edited = chapters[0]
        edited.body += "\nCORE_ROUNDTRIP"
        try store.saveChapter(edited, project: project)
        let saved = try ICloudWritingStore().listChapters(project: project)
        precondition(saved[0].body.contains("CORE_ROUNDTRIP"))
        precondition(saved[0].chapterNumber == chapters[0].chapterNumber)
        let docs = try store.listRelatedDocs(project: project)
        precondition(docs.contains { $0.fileKind == .text })
        let selected = ICloudWritingStore(rootURL: store.rootURL.appendingPathComponent("selected-empty"))
        let selectedProjects = try selected.loadProjects()
        precondition(selectedProjects.isEmpty, "Explicit roots must not receive the local demo automatically")
        // Deleting chapter two must never cause a new chapter to overwrite chapter three.
        let drafts = URL(fileURLWithPath: project.path).appendingPathComponent("drafts")
        try FileManager.default.removeItem(at: drafts.appendingPathComponent(chapters[1].fileName))
        let next = try store.createChapter(project: project, title: chapters[2].title)
        let after = try store.listChapters(project: project)
        guard next.chapterNumber == 4, after.contains(chapters[2]) else {
            print("FAIL gap: created chapter", next.chapterNumber, "original preserved", after.contains(chapters[2]))
            exit(1)
        }
        let badURL = drafts.appendingPathComponent("invalid.md")
        try Data([0xff, 0xff]).write(to: badURL)
        do {
            _ = try store.createChapter(project: project)
            print("FAIL invalid UTF-8 silently accepted")
            exit(1)
        } catch CocoaError.fileReadInapplicableStringEncoding {}
        try FileManager.default.removeItem(at: badURL)
        let buffer = MobileDraft("初稿")
        var writes: [String] = []
        buffer.changed("第一版") { _ in }
        let first = buffer.save { text in
            await Task.yield()
            writes.append(text)
        }
        buffer.changed("第二版") { _ in }
        await first?.value
        precondition(buffer.dirty && buffer.text == "第二版")
        let second = buffer.save { text in writes.append(text) }
        buffer.changed("最终版") { _ in }
        let final = buffer.save { text in writes.append(text) }
        await final?.value
        await second?.value
        precondition(!buffer.dirty && writes == ["第一版", "第二版", "最终版"])
        buffer.changed("失败重试") { _ in }
        await buffer.save { _ in throw CocoaError(.fileWriteNoPermission) }?.value
        precondition(buffer.dirty)
        await buffer.save { text in writes.append(text) }?.value
        precondition(!buffer.dirty && writes.last == "失败重试")
        let legacy = store.rootURL.appendingPathComponent(".xuanxuan-sync/manifest.json")
        let oldData = Data("legacy-format".utf8)
        try oldData.write(to: legacy)
        do {
            try store.saveChapter(edited, project: project)
        } catch {
            print("FAIL unrelated manifest broke chapter save")
            exit(1)
        }
        let kept = try Data(contentsOf: legacy)
        precondition(kept == oldData)
        let suite = "test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let recent = ChapterBookmark(project: project, defaults: defaults)
        precondition(recent.resume(in: chapters) == chapters.first)
        recent.remember(chapters[2])
        precondition(ChapterBookmark(project: project, defaults: defaults).resume(in: chapters) == chapters[2])
        precondition(recent.resume(in: [chapters[0]]) == chapters[0])
        var elsewhere = project
        elsewhere.path += "-other"
        precondition(ChapterBookmark(project: elsewhere, defaults: defaults).resume(in: chapters) == chapters.first)
        let cache = ChapterCache<String>()
        let probe = store.rootURL.appendingPathComponent("probe.md")
        var reads = 0
        func load() throws -> String {
            try cache.read(probe) {
                reads += 1
                return try String(contentsOf: probe, encoding: .utf8)
            }
        }
        try "甲".write(to: probe, atomically: true, encoding: .utf8)
        _ = try load()
        _ = try load()
        precondition(reads == 1)
        try "乙".write(to: probe, atomically: true, encoding: .utf8)
        let changed = try load()
        precondition(changed == "乙" && reads == 2)
        try FileManager.default.removeItem(at: probe)
        do {
            _ = try load()
            preconditionFailure("Deleted file returned cached contents")
        } catch {}
        var note = docs.first { $0.fileKind == .text }!
        note.body = "测试资料"
        try store.saveRelatedDoc(note, project: project)
        let rereadNotes = try store.listRelatedDocs(project: project)
        precondition(rereadNotes.contains(note))
        let archive = store.rootURL.appendingPathComponent(".xuanxuan-sync/backups")
        let backups = FileManager.default.enumerator(at: archive, includingPropertiesForKeys: nil)!
        precondition(backups.contains { ($0 as? URL)?.lastPathComponent == edited.fileName })
        try checkProjectNotes(in: store)
        print("PASS iPhone core: demo, numbering, UTF-8, queued saves, retry, manifest, bookmark, cache")
    }
}
