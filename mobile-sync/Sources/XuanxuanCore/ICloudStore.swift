import Foundation

public final class ICloudWritingStore {
    public let rootURL: URL
    private let cache = ChapterCache<MobileChapter>()
    private let fileManager = FileManager.default
    private var registry: URL { rootURL.appendingPathComponent("projects.json") }
    private var projectsFolder: URL { rootURL.appendingPathComponent("projects", isDirectory: true) }
    public init(rootURL: URL? = nil) { self.rootURL = rootURL ?? Self.defaultRootURL() }

    public static func defaultRootURL() -> URL {
        #if targetEnvironment(simulator) && DEBUG
        if let id = ProcessInfo.processInfo.environment["XUANXUAN_UI_TEST"], UUID(uuidString: id) != nil {
            return FileManager.default.temporaryDirectory.appendingPathComponent(id, isDirectory: true)
        }
        #endif
        return DemoWorkspace.localRoot
    }

    public func prepareRoot() throws {
        if rootURL.standardizedFileURL == Self.defaultRootURL().standardizedFileURL {
            try DemoWorkspace.installIfNeeded(at: rootURL)
        }
        try projectsFolder.ensureFolder()
        if rootURL == Self.defaultRootURL(), !registry.exists { try saveProjects([]) }
    }

    public func loadProjects() throws -> [WritingProject] {
        try prepareRoot()
        guard registry.exists else { return [] }
        let index = try JSONDecoder().decode(ProjectRegistry.self, from: dataContents(of: registry))
        return index.projects.map { $0.localized(in: projectsFolder) }.sorted { $0.recentDate > $1.recentDate }
    }

    private func saveProjects(_ projects: [WritingProject]) throws {
        try registry.writeJSON(ProjectRegistry(projects: projects))
    }

    public func createProject(name: String, description: String = "") throws -> WritingProject {
        try prepareRoot()
        let safeName = name.trimmed.orDefault("新作品")
        let now = ISO8601DateFormatter().string(from: Date())
        let folder = projectsFolder.appendingPathComponent(availableName(slug(for: safeName), in: projectsFolder))
        let project = WritingProject(id: UUID().uuidString, name: safeName, description: description, path: folder.path,
            createdAt: now, updatedAt: now, lastOpenedAt: now, frequencyDays: 1, chapterNamePattern: "第%03d章-标题.md")
        try project.prepareFolders()
        var projects = try loadProjects()
        projects.insert(project, at: 0)
        try saveProjects(projects)
        return project
    }

    public func deleteProjectMovingToTrash(_ project: WritingProject) throws {
        let folder = project.localized(in: projectsFolder).folder
        if folder.exists { try fileManager.trashItem(at: folder, resultingItemURL: nil) }
        try saveProjects(loadProjects().filter { $0.id != project.id })
    }

    public func listChapters(project: WritingProject) throws -> [MobileChapter] {
        let drafts = project.localized(in: projectsFolder).drafts
        guard drafts.exists else { return [] }
        try requestICloudDownloads(in: drafts)
        return try drafts.children().filter { $0.pathExtension == "md" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map(readChapter)
    }

    private func readChapter(_ url: URL) throws -> MobileChapter {
        try cache.read(url) {
            let document = ChapterDocument(try textContents(of: url))
            let fields = document.header.components(separatedBy: "\n").compactMap(ChapterDocument.field)
            let title = fields.first { $0.key == "title" }.map { ChapterDocument.title($0.value) }
            let number = fields.first { $0.key == "chapter" }.flatMap { Int($0.value) } ?? 0
            let file = url.lastPathComponent
            return MobileChapter(fileName: file, chapterNumber: number == 0 ? chapterPrefix(file) : number,
                title: title ?? "未命名章节", body: document.body, wordCount: countWords(document.body),
                rawFrontmatter: document.header)
        }
    }

    public func saveChapter(_ chapter: MobileChapter, project: WritingProject) throws {
        let url = project.localized(in: projectsFolder).drafts.appendingPathComponent(chapter.fileName)
        try save(mobileMarkdown(title: chapter.title, frontmatter: chapter.rawFrontmatter, body: chapter.body), to: url)
        cache.invalidate(url)
    }

    private func save(_ text: String, to url: URL) throws {
        try url.deletingLastPathComponent().ensureFolder()
        try backupFile(url, in: rootURL)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    public func createChapter(project: WritingProject, title: String = "新章节") throws -> MobileChapter {
        let book = project.localized(in: projectsFolder)
        let existing = try listChapters(project: book).map { ($0.chapterNumber, $0.fileName) }
        let file = try book.createDraft(title: title, existing: existing, sanitize: sanitizedFileComponent)
        return try readChapter(book.drafts.appendingPathComponent(file))
    }

    public func projectSummary(_ project: WritingProject) throws -> ProjectSummary {
        try ProjectSummary(chapters: listChapters(project: project))
    }

    public func listRelatedDocs(project: WritingProject) throws -> [RelatedDoc] {
        let book = project.localized(in: projectsFolder)
        let notes = book.notes
        try ensureDefaultNotes(in: notes)
        try requestICloudDownloads(in: notes)
        var docs = try defaultNoteCategories.map { category in
            try readNote(notes.appendingPathComponent(category + ".md"), category: category, project: book)
        }
        let entries = try notes.children(skippingHidden: true)
        for url in entries {
            if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
                let files = try url.children(skippingHidden: true)
                for file in files where RelatedDocFileKind(rawValue: file.pathExtension.lowercased()) != nil {
                    docs.append(try readNote(file, category: url.lastPathComponent, project: book))
                }
            } else if url.pathExtension.lowercased() == RelatedDocFileKind.text.rawValue {
                docs.append(try readNote(url, category: "导入资料", project: book))
            }
        }
        return docs
    }

    private func readNote(_ url: URL, category: String, project: WritingProject) throws -> RelatedDoc {
        RelatedDoc(title: url.deletingPathExtension().lastPathComponent, category: category,
                   relativePath: relativePath(from: project.folder, to: url),
                   body: try textContents(of: url),
                   fileKind: RelatedDocFileKind(rawValue: url.pathExtension.lowercased()) ?? .markdown)
    }

    public func saveRelatedDoc(_ doc: RelatedDoc, project: WritingProject) throws {
        let url = project.localized(in: projectsFolder).folder.appendingPathComponent(doc.relativePath)
        try save(doc.body, to: url)
    }

    public func createRelatedDoc(project: WritingProject, title: String, category: String,
                                 fileKind: RelatedDocFileKind = .markdown) throws -> RelatedDoc {
        let book = project.localized(in: projectsFolder)
        let group = category.orDefault("灵感记录")
        let name = title.trimmed.orDefault("新资料")
        let url = try newNoteURL(in: book.notes, category: group, name: sanitizedFileComponent(name), kind: fileKind)
        let body = fileKind == .markdown ? "# \(name)\n\n" : ""
        try Data(body.utf8).write(to: url, options: .withoutOverwriting)
        return RelatedDoc(title: name, category: group, relativePath: relativePath(from: book.folder, to: url),
                          body: body, fileKind: fileKind)
    }

    public func warmUpICloudDrive(maxAttempts: Int = 6) async -> Bool {
        for attempt in 0..<maxAttempts {
            guard !Task.isCancelled else { return false }
            try? requestICloudDownloads()
            if hasProjectRegistryOrFolders { return true }
            let delay = UInt64(450_000_000 + UInt64(attempt) * 250_000_000)
            try? await Task.sleep(nanoseconds: delay)
        }
        return hasProjectRegistryOrFolders
    }

    public func requestICloudDownloads() throws {
        requestICloudDownload(for: rootURL)
        requestICloudDownload(for: registry)
        try requestICloudDownloads(in: projectsFolder)
    }

    private func slug(for name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let mapped = name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let slug = String(mapped).trimmingCharacters(in: CharacterSet(charactersIn: "-_"))
        return slug.isEmpty ? UUID().uuidString : slug
    }

    private func sanitizedFileComponent(_ value: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|")
        let cleaned = value.components(separatedBy: invalid).joined(separator: "-").trimmed
        return cleaned.isEmpty ? "新文件" : cleaned
    }

    private func mobileMarkdown(title: String, frontmatter: String, body: String) -> String {
        let header = frontmatter.isEmpty ? "status: drafting\npublished: false" : frontmatter
        return ChapterDocument.render(header: header, fields: [("title", ChapterDocument.quoted(title))], body: body)
    }
    private var hasProjectRegistryOrFolders: Bool {
        registry.exists || (try? projectsFolder.children(skippingHidden: true).isEmpty) == false
    }

    private func textContents(of url: URL) throws -> String {
        guard let text = String(data: try dataContents(of: url), encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding, userInfo: [NSFilePathErrorKey: url.path])
        }
        return text
    }

    private func dataContents(of url: URL) throws -> Data {
        for delay in [0.18, 0.34, 0.50] {
            requestICloudDownload(for: url)
            if let data = try? Data(contentsOf: url) { return data }
            Thread.sleep(forTimeInterval: delay)
        }
        requestICloudDownload(for: url)
        return try Data(contentsOf: url)
    }

    private func requestICloudDownloads(in directory: URL) throws {
        guard directory.exists else { return }
        requestICloudDownload(for: directory)
        let files = try directory.children(skippingHidden: true)
        for file in files { requestICloudDownload(for: file) }
    }

    private func requestICloudDownload(for url: URL) {
        guard url.exists else { return }
        let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
        guard values?.isUbiquitousItem == true else { return }
        if values?.ubiquitousItemDownloadingStatus != .current {
            try? fileManager.startDownloadingUbiquitousItem(at: url)
        }
    }
}
