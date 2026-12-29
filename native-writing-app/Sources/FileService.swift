import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct FileService {
    let fileManager = FileManager.default
    private let cache = ChapterCache<Chapter>()
    let dataRoot: URL
    let projectsRootURL: URL
    let registryFileURL: URL
    let syncEnabled: Bool

    init(settings: AppSettings = .defaults) {
        syncEnabled = settings.syncEnabled
        dataRoot = syncEnabled && !settings.syncRootPath.isEmpty
            ? URL(fileURLWithPath: settings.syncRootPath, isDirectory: true) : appSupportRoot
        projectsRootURL = dataRoot.appendingPathComponent("projects", isDirectory: true)
        registryFileURL = dataRoot.appendingPathComponent("projects.json")
    }

    func loadProjects() throws -> [WritingProject] {
        if !syncEnabled { try DemoWorkspace.installIfNeeded(at: dataRoot) }
        try projectsRootURL.ensureFolder()
        let original = try readRegistry().projects
        var known = [String: WritingProject]()
        for item in original {
            var book = item.localized(in: projectsRootURL)
            book.coverImagePath = coverFiles(in: book.folder).first?.path
            let key = book.folder.standardizedFileURL.path
            known[key] = known[key].map { preferredProject($0, book) } ?? book
        }
        for dir in try projectsRootURL.children() {
            let key = dir.standardizedFileURL.path
            guard known[key] == nil, dir.appendingPathComponent("drafts").exists else { continue }
            known[key] = makeProject(dir, name: readProjectName(from: dir), existing: known.values.map(\.id))
        }
        let books = known.values.sorted { $0.recentDate > $1.recentDate }
        if books.count != original.count || Set(books) != Set(original) {
            try writeRegistry(ProjectRegistry(projects: books))
        }
        return books
    }

    private func makeProject(_ folder: URL, name: String, description: String = "", existing: [String]) -> WritingProject {
        let id = uniqueId(base: slugify(folder.lastPathComponent), existing: existing)
        let now = isoNow()
        return WritingProject(id: id, name: name, description: description, path: folder.path,
            createdAt: now, updatedAt: now, lastOpenedAt: "", frequencyDays: 7, chapterNamePattern: "第001章-标题.md")
    }

    func loadSettings() throws -> AppSettings {
        try appSupportRoot.ensureFolder()
        guard settingsURL.exists else {
            let defaults = AppSettings.defaults
            try saveSettings(defaults)
            return defaults
        }
        return try JSONDecoder().decode(AppSettings.self, from: Data(contentsOf: settingsURL))
    }

    func saveSettings(_ settings: AppSettings) throws {
        try appSupportRoot.ensureFolder()
        try settingsURL.writeJSON(settings)
    }

    func chooseSharedFolder() throws -> URL {
        let panel = NSOpenPanel()
        panel.title = "选择演示或共享作品根文件夹"
        panel.message = "选择含 projects.json 和 projects 的文件夹；跨设备使用时请选择 iCloud Drive 中的专用文件夹。"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let root = panel.url else { throw AppError("未选择文件夹，当前数据位置未改变。") }
        return root
    }

    func createProject(name: String, description: String) throws -> WritingProject {
        let cleanName = name.trimmed
        guard !cleanName.isEmpty else { throw AppError("作品名不能为空") }
        var registry = try readRegistry()
        let folder = projectsRootURL.appendingPathComponent(availableName(safeFileName(cleanName), in: projectsRootURL))
        var project = makeProject(folder, name: cleanName, description: description, existing: registry.projects.map(\.id))
        project.lastOpenedAt = project.createdAt
        try project.prepareFolders()
        try updateReadme(project: project)
        registry.projects.append(project)
        try writeRegistry(registry)
        return project
    }

    func updateProject(_ project: WritingProject) throws {
        var registry = try readRegistry()
        if let index = registry.projects.firstIndex(where: { $0.id == project.id }) {
            registry.projects[index] = project
        } else { registry.projects.append(project) }
        try writeRegistry(registry)
    }

    func updateProjectDetails(project: WritingProject, name: String, description: String) throws -> WritingProject {
        let cleanName = name.trimmed
        guard !cleanName.isEmpty else { throw AppError("书名不能为空") }
        var updated = project
        updated.name = cleanName
        updated.description = description.trimmed
        updated.updatedAt = isoNow()
        try updateProject(updated)
        try updateReadme(project: updated)
        return updated
    }

    func setProjectCover(project: WritingProject, imageURL: URL) throws {
        let ext = imageURL.pathExtension.isEmpty ? "png" : imageURL.pathExtension.lowercased()
        let target = project.folder.appendingPathComponent("cover.\(ext)")
        if imageURL.standardizedFileURL != target.standardizedFileURL {
            try Data(contentsOf: imageURL).write(to: target, options: .atomic)
            for old in coverFiles(in: project.folder) where old.lastPathComponent != target.lastPathComponent {
                try? fileManager.removeItem(at: old)
            }
        }
        try saveCover(target.path, project: project)
    }

    func removeProjectCover(project: WritingProject) throws {
        for file in coverFiles(in: project.folder) { try? fileManager.removeItem(at: file) }
        try saveCover(nil, project: project)
    }

    private func saveCover(_ path: String?, project: WritingProject) throws {
        var updated = project
        updated.coverImagePath = path
        updated.updatedAt = isoNow()
        try updateProject(updated)
    }

    func listChapters(project: WritingProject) throws -> [Chapter] {
        let drafts = project.drafts
        guard drafts.exists else { return [] }
        let files = try drafts.children().filter { $0.pathExtension == "md" }
        return try files.map { try readChapter(project: project, fileName: $0.lastPathComponent) }.sorted {
                if $0.meta.chapter != $1.meta.chapter { return $0.meta.chapter < $1.meta.chapter }
                return $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending
            }
    }

    func readChapter(project: WritingProject, fileName: String) throws -> Chapter {
        let url = project.drafts.appendingPathComponent(fileName)
        return try cache.read(url) { try parseChapter(at: url) }
    }

    private func parseChapter(at url: URL) throws -> Chapter {
        let fileName = url.lastPathComponent
        let markdown = try String(contentsOf: url, encoding: .utf8)
        let parsed = parseFrontmatter(markdown)
        let derived = deriveFromFilename(fileName)
        var meta = parsed.meta
        if meta.title.isEmpty { meta.title = derived.title }
        if meta.chapter == 0 { meta.chapter = derived.chapter }
        return Chapter(fileName: fileName, url: url, meta: meta, body: parsed.body, wordCount: countWords(parsed.body))
    }

    func createChapter(project: WritingProject, title: String) throws -> Chapter {
        let existing = try listChapters(project: project).map { ($0.meta.chapter, $0.fileName) }
        let file = try project.createDraft(title: title, existing: existing, sanitize: safeFileName)
        return try readChapter(project: project, fileName: file)
    }

    func deleteChapter(project: WritingProject, chapter: Chapter) throws {
        let url = project.drafts.appendingPathComponent(chapter.fileName)
        guard url.exists else { throw AppError("找不到章节文件：\(chapter.fileName)") }
        try fileManager.trashItem(at: url, resultingItemURL: nil)
        cache.invalidate(url)
    }

    func createRelatedDoc(project: WritingProject, title: String, category: String,
                          fileKind: RelatedDocKind = .markdown) throws -> RelatedDoc {
        let name = title.trimmed.orDefault("新资料")
        let url = try newNoteURL(in: project.notes, category: safeFileName(category), name: safeFileName(name), kind: fileKind)
        let body = fileKind == .markdown ? "# \(name)\n\n" : ""
        try Data(body.utf8).write(to: url, options: .withoutOverwriting)
        return try relatedDoc(url: url, projectURL: project.folder, category: category)
    }

    func importTextDoc(project: WritingProject, sourceURL: URL, category: String = "导入资料") throws -> RelatedDoc {
        guard sourceURL.pathExtension.lowercased() == "txt" else { throw AppError("请选择 txt 文档。") }
        let name = safeFileName(sourceURL.deletingPathExtension().lastPathComponent)
        let target = try newNoteURL(in: project.notes, category: safeFileName(category), name: name, kind: .text)
        try fileManager.copyItem(at: sourceURL, to: target)
        return try relatedDoc(url: target, projectURL: project.folder, category: category)
    }

    func listRelatedDocs(project: WritingProject) throws -> [RelatedDoc] {
        let notes = project.notes
        try ensureDefaultNotes(in: notes)
        var docs = try defaultNoteCategories.map {
            try relatedDoc(url: notes.appendingPathComponent($0 + ".md"), projectURL: project.folder, category: $0)
        }
        // The desktop app also recognizes earlier outline and character folders.
        func collect(_ folder: URL, _ category: String, textOnly: Bool = false) throws {
            guard folder.exists else { return }
            for file in try folder.children() {
                guard let kind = RelatedDocKind(rawValue: file.pathExtension.lowercased()),
                      !textOnly || kind == .text else { continue }
                let outline = folder.lastPathComponent == "structure" && file.lastPathComponent.contains("chapter-outline")
                docs.append(try relatedDoc(url: file, projectURL: project.folder, category: outline ? "作品大纲" : category))
            }
        }
        try collect(project.folder.appendingPathComponent("structure"), "作品设定")
        try collect(project.folder.appendingPathComponent("scene-cards"), "作品大纲")
        try collect(project.folder.appendingPathComponent("characters"), "角色设定")
        try collect(notes, "导入资料", textOnly: true)
        for category in relatedCategories { try collect(notes.appendingPathComponent(category), category) }
        return docs.sorted {
            if $0.category != $1.category { return categoryOrder($0.category) < categoryOrder($1.category) }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }

    func readRelatedDoc(project: WritingProject, doc: RelatedDoc) throws -> (doc: RelatedDoc, body: String) {
        let text = try String(contentsOf: doc.url, encoding: .utf8)
        var fresh = doc
        fresh.wordCount = countWords(text)
        return (fresh, text)
    }

    func saveRelatedDoc(project: WritingProject, doc: RelatedDoc, body: String) throws {
        try makeSnapshot(project: project, key: "相关/\(doc.relativePath)", source: doc.url)
        try makeSyncBackup(for: doc.url)
        try body.write(to: doc.url, atomically: true, encoding: .utf8)
    }

    func saveChapter(project: WritingProject, fileName: String, meta: ChapterMeta, body: String) throws {
        let url = project.drafts.appendingPathComponent(fileName)
        try makeSnapshot(project: project, key: fileName, source: url)
        try makeSyncBackup(for: url)
        try buildMarkdown(meta: meta, body: body).write(to: url, atomically: true, encoding: .utf8)
        cache.invalidate(url)
    }

    func exportChapterImage(title: String, body: String, settings: AppSettings, to url: URL) throws {
        let width: CGFloat = 1080
        let horizontal: CGFloat = 96
        let vertical: CGFloat = 88
        let titleFont = NSFont.boldSystemFont(ofSize: 40)
        let bodyFont = NSFont(name: settings.fontName, size: 30) ?? NSFont.systemFont(ofSize: 30)
        let bodyWidth = width - horizontal * 2
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]

        // Measure and draw the same attributed strings so line wrapping stays identical.
        func block(_ text: String, font: NSFont, spacing: CGFloat) -> (text: NSAttributedString, height: CGFloat) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = spacing
            let run = NSAttributedString(string: text, attributes: [
                .font: font, .foregroundColor: settings.editorTextNSColor, .paragraphStyle: paragraph
            ])
            let bounds = run.boundingRect(with: NSSize(width: bodyWidth, height: .greatestFiniteMagnitude),
                                          options: options)
            return (run, ceil(bounds.height) + 4)
        }
        let heading = block(title.orDefault("未命名章节"), font: titleFont, spacing: 8)
        let paragraphs = readingParagraphs(body).map { block("　　" + $0, font: bodyFont, spacing: 14) }
        let gaps = CGFloat(max(0, paragraphs.count - 1)) * 24
        let height = max(1080, vertical * 2 + heading.height + 52 + gaps + paragraphs.reduce(0) { $0 + $1.height })
        let image = NSImage(size: NSSize(width: width, height: height))
        image.lockFocus()
        settings.editorBackgroundNSColor.setFill()
        NSRect(origin: .zero, size: image.size).fill()
        var y = height - vertical
        for (index, block) in ([heading] + paragraphs).enumerated() {
            y -= block.height
            let rect = NSRect(x: horizontal, y: y, width: bodyWidth, height: block.height)
            block.text.draw(with: rect, options: options)
            y -= index == 0 ? 52 : 24
        }
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            throw AppError("图片生成失败")
        }
        try png.write(to: url)
    }

    func listSnapshots(project: WritingProject, key: String) throws -> [Snapshot] {
        let dir = snapshotFolder(project: project, key: key)
        guard dir.exists else { return [] }
        return try fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])
            .filter { $0.pathExtension == "md" }.map { url in
                let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
                return Snapshot(fileName: url.lastPathComponent, createdAt: date, url: url)
            }.sorted { $0.createdAt > $1.createdAt }
    }

    func restoreSnapshot(project: WritingProject, key: String, targetURL: URL, snapshot: Snapshot) throws {
        try restoreSnapshot(project: project, key: key, targetURL: targetURL, bytes: Data(contentsOf: snapshot.url))
    }

    func restoreSnapshot(project: WritingProject, key: String, targetURL: URL, bytes: Data) throws {
        guard String(data: bytes, encoding: .utf8) != nil else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        // Keep the selected snapshot intact, even when restoring latest.md.
        if targetURL.exists {
            let folder = snapshotFolder(project: project, key: key)
            try folder.ensureFolder()
            let backup = folder.appendingPathComponent("before-restore-\(UUID().uuidString).md")
            try fileManager.copyItem(at: targetURL, to: backup)
        }
        try bytes.write(to: targetURL, options: .atomic)
        cache.invalidate(targetURL)
    }

    func calculateStats(chapters: [Chapter], frequencyDays: Int) -> ProjectStats {
        let unpublished = chapters.filter { !$0.meta.published && $0.meta.status != "published" }
        let scheduled = unpublished.filter { !$0.meta.publishAt.isEmpty }
        let upcoming = scheduled.min { $0.meta.publishAt < $1.meta.publishAt } ?? unpublished.first
        var stats = ProjectStats()
        stats.totalChapters = chapters.count
        stats.totalWords = chapters.reduce(0) { $0 + $1.wordCount }
        stats.supportUpdates = unpublished.filter { ["ready", "scheduled"].contains($0.meta.status) }.count
        stats.supportDays = stats.supportUpdates * frequencyDays
        stats.nextChapterId = upcoming?.id ?? ""
        stats.nextChapterTitle = upcoming?.meta.title ?? ""
        return stats
    }

    private func readRegistry() throws -> ProjectRegistry {
        if !registryFileURL.exists { try writeRegistry(ProjectRegistry(projects: [])) }
        return try JSONDecoder().decode(ProjectRegistry.self, from: Data(contentsOf: registryFileURL))
    }

    private func writeRegistry(_ registry: ProjectRegistry) throws {
        try dataRoot.ensureFolder()
        try makeSyncBackup(for: registryFileURL)
        try registryFileURL.writeJSON(registry)
    }

    private func preferredProject(_ lhs: WritingProject, _ rhs: WritingProject) -> WritingProject {
        let lhsHasCover = lhs.coverImagePath?.isEmpty == false
        let rhsHasCover = rhs.coverImagePath?.isEmpty == false
        if lhsHasCover != rhsHasCover { return lhsHasCover ? lhs : rhs }
        return lhs.lastOpenedAt.orDefault(lhs.updatedAt) >= rhs.lastOpenedAt.orDefault(rhs.updatedAt) ? lhs : rhs
    }

    private func readProjectName(from url: URL) -> String {
        let readme = url.appendingPathComponent("README.md")
        guard let text = try? String(contentsOf: readme, encoding: .utf8) else { return url.lastPathComponent }
        let title = text.split(separator: "\n").first { $0.hasPrefix("# ") }
        return title.map { String($0.dropFirst(2)) } ?? url.lastPathComponent
    }

    private func updateReadme(project: WritingProject) throws {
        let readme = project.folder.appendingPathComponent("README.md")
        let existing = (try? String(contentsOf: readme, encoding: .utf8)) ?? ""
        var lines = existing.components(separatedBy: "\n")
        let body: String
        if let firstTitle = lines.firstIndex(where: { $0.hasPrefix("# ") }) {
            lines[firstTitle] = "# \(project.name)"
            body = lines.joined(separator: "\n")
        } else {
            let suffix = existing.trimmed
            body = "# \(project.name)\n\n\(suffix.orDefault(project.description))\n"
        }
        try makeSyncBackup(for: readme)
        try body.write(to: readme, atomically: true, encoding: .utf8)
    }

    private func coverFiles(in folder: URL) -> [URL] {
        ["cover.png", "cover.jpg", "cover.jpeg", "cover.heic"].map { folder.appendingPathComponent($0) }.filter(\.exists)
    }

    private func makeSnapshot(project: WritingProject, key: String, source: URL) throws {
        guard source.exists else { return }
        let folder = snapshotFolder(project: project, key: key)
        try folder.ensureFolder()
        try Data(contentsOf: source).write(to: folder.appendingPathComponent("latest.md"), options: .atomic)
    }

    private func snapshotFolder(project: WritingProject, key: String) -> URL {
        let safeKey = sanitizedName(key.replacingOccurrences(of: ".md", with: ""))
        return project.folder.appendingPathComponent(".writing-app-snapshots").appendingPathComponent(safeKey, isDirectory: true)
    }

    private func makeSyncBackup(for url: URL) throws {
        if syncEnabled { try backupFile(url, in: dataRoot) }
    }

    private func relatedDoc(url: URL, projectURL: URL, category: String) throws -> RelatedDoc {
        let text = try String(contentsOf: url, encoding: .utf8)
        let relative = relativePath(from: projectURL, to: url)
        return RelatedDoc(
            title: url.deletingPathExtension().lastPathComponent,
            category: category,
            url: url,
            relativePath: relative,
            wordCount: countWords(text),
            fileKind: RelatedDocKind(rawValue: url.pathExtension.lowercased()) ?? .markdown
        )
    }
}
