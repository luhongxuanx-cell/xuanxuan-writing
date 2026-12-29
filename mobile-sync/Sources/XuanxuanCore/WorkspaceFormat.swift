import Foundation

/// Only edit the top-level scalar fields the writer owns. Keep unknown YAML verbatim.
struct ChapterDocument {
    var header: String
    var body: String

    init(_ text: String) {
        header = ""
        body = text
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        guard normalized.hasPrefix("---\n") else { return }
        let tail = normalized.dropFirst(4)
        guard let end = tail.range(of: #"(?m)^---[ \t]*(?:\n|$)"#, options: .regularExpression) else { return }
        header = String(tail[..<end.lowerBound].dropLast())
        var content = tail[end.upperBound...]
        if content.first == "\n" { content = content.dropFirst() }
        body = String(content)
    }

    static func field(_ line: String) -> (key: String, value: String)? {
        guard let first = line.first, !first.isWhitespace, first != "#",
              let colon = line.firstIndex(of: ":") else { return nil }
        let key = line[..<colon].trimmingCharacters(in: .whitespaces)
        let raw = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return (key, raw)
    }

    static func title(_ value: String) -> String {
        if let decoded = try? JSONDecoder().decode(String.self, from: Data(value.utf8)) { return decoded }
        if value.count >= 2, value.first == "'", value.last == "'" {
            return String(value.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        return value
    }

    static func quoted(_ title: String) -> String {
        if let data = try? JSONEncoder().encode(title) { return String(decoding: data, as: UTF8.self) }
        return title
    }

    static func render(header: String, fields: [(String, String)], body: String) -> String {
        var lines = header.isEmpty ? [] : header.components(separatedBy: "\n")
        for (key, value) in fields {
            let replacement = "\(key): \(value)"
            if let index = lines.firstIndex(where: { field($0)?.key == key }) {
                lines[index] = replacement
            } else { lines.append(replacement) }
        }
        return "---\n\(lines.joined(separator: "\n"))\n---\n\n\(body)"
    }
}

struct ChapterMeta: Equatable {
    var title = ""
    var chapter = 0
    var status = ""
    var targetWords = 0
    var published = false
    var publishAt = "", draftCompletedAt = "", publishedAt = ""
    var rawHeader = ""
}

func buildMarkdown(meta: ChapterMeta, body: String) -> String {
    ChapterDocument.render(header: meta.rawHeader, fields: [
        ("title", ChapterDocument.quoted(meta.title)),
        ("chapter", String(meta.chapter)),
        ("status", meta.status),
        ("target_words", meta.targetWords == 0 ? "" : String(meta.targetWords)),
        ("published", String(meta.published)),
        ("publish_at", meta.publishAt),
        ("draft_completed_at", meta.draftCompletedAt),
        ("published_at", meta.publishedAt)
    ], body: body)
}

/// Built-in notes are Markdown files. Imported material has a category only.
let defaultNoteCategories = ["作品设定", "作品大纲", "角色设定", "灵感记录"]
let relatedCategories = defaultNoteCategories + ["导入资料"]

func ensureDefaultNotes(in notes: URL) throws {
    try notes.ensureFolder()
    for name in defaultNoteCategories {
        let file = notes.appendingPathComponent(name + ".md")
        if !file.exists { try Data("# \(name)\n\n".utf8).write(to: file, options: .withoutOverwriting) }
    }
}

func availableName(_ base: String, extension suffix: String = "", in folder: URL) -> String {
    let ending = suffix.isEmpty ? "" : "." + suffix
    var name = base + ending
    var index = 2
    while folder.appendingPathComponent(name).exists {
        name = "\(base)-\(index)" + ending
        index += 1
    }
    return name
}

public struct ProjectRegistry: Codable {
    public var projects: [WritingProject]
    public init(projects: [WritingProject]) { self.projects = projects }
}

public struct WritingProject: Codable, Identifiable, Hashable {
    public var id, name, description, path: String
    public var coverImagePath: String?
    public var createdAt, updatedAt, lastOpenedAt: String
    public var frequencyDays: Int
    public var chapterNamePattern: String

    public init(id: String, name: String, description: String, path: String, coverImagePath: String? = nil,
                createdAt: String, updatedAt: String, lastOpenedAt: String, frequencyDays: Int, chapterNamePattern: String) {
        self.id = id
        self.name = name
        self.description = description
        self.path = path
        self.coverImagePath = coverImagePath
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastOpenedAt = lastOpenedAt
        self.frequencyDays = frequencyDays
        self.chapterNamePattern = chapterNamePattern
    }

    var folder: URL { URL(fileURLWithPath: path, isDirectory: true) }
    var drafts: URL { folder.appendingPathComponent("drafts", isDirectory: true) }
    var notes: URL { folder.appendingPathComponent("notes", isDirectory: true) }
    var recentDate: String { lastOpenedAt.orDefault(createdAt) }

    func prepareFolders() throws {
        try drafts.ensureFolder()
        try ensureDefaultNotes(in: notes)
    }

    func createDraft(title: String, existing: [(Int, String)], sanitize: (String) -> String) throws -> String {
        try drafts.ensureFolder()
        let number = try nextChapterNumber(existing)
        let name = title.trimmed.orDefault("新章节")
        let file = String(format: "第%03ld章-%@.md", number, sanitize(name))
        let meta = ChapterMeta(title: name, chapter: number, status: "drafting")
        let data = Data(buildMarkdown(meta: meta, body: "").utf8)
        try data.write(to: drafts.appendingPathComponent(file), options: .withoutOverwriting)
        return file
    }


    // Resolve foreign registry paths against the selected library on this device.
    func localized(in projects: URL) -> WritingProject {
        var copy = self
        let name = folder.lastPathComponent
        let target = projects.appendingPathComponent(name.isEmpty ? id : name, isDirectory: true)
        copy.path = target.path
        copy.coverImagePath = coverImagePath.flatMap {
            let cover = target.appendingPathComponent(URL(fileURLWithPath: $0).lastPathComponent)
            return cover.exists ? cover.path : nil
        }
        return copy
    }
}

public enum RelatedDocFileKind: String, Codable, CaseIterable, Identifiable {
    case markdown = "md", text = "txt"
    public var id: String { rawValue }
    public var title: String { self == .markdown ? "Markdown" : "TXT" }
    public var badge: String { rawValue.uppercased() }
}

extension URL {
    var exists: Bool { FileManager.default.fileExists(atPath: path) }

    func ensureFolder() throws {
        try FileManager.default.createDirectory(at: self, withIntermediateDirectories: true)
    }

    func children(skippingHidden: Bool = false) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: self, includingPropertiesForKeys: [.isDirectoryKey],
            options: skippingHidden ? [.skipsHiddenFiles] : [])
    }

    func writeJSON(_ value: some Encodable) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: self, options: .atomic)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func orDefault(_ fallback: String) -> String { isEmpty ? fallback : self }
}

func newNoteURL(in notes: URL, category: String, name: String, kind: RelatedDocFileKind) throws -> URL {
    let folder = notes.appendingPathComponent(category, isDirectory: true)
    try folder.ensureFolder()
    return folder.appendingPathComponent(availableName(name, extension: kind.rawValue, in: folder))
}

public let xuanxuanAppFolderName = "XuanxuanWritingDemo"

/// Installs the bundled example only in the local demo library.
enum DemoWorkspace {
    static var localRoot: URL {
        if let path = ProcessInfo.processInfo.environment["XUANXUAN_DEMO_ROOT"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(xuanxuanAppFolderName, isDirectory: true)
    }

    static func installIfNeeded(at root: URL) throws {
        let fm = FileManager.default
        let registry = root.appendingPathComponent("projects.json")
        guard !registry.exists else { return }
        guard let source = Bundle.main.resourceURL?.appendingPathComponent("DemoWorkspace"),
              source.appendingPathComponent("projects.json").exists else { return }
        try root.ensureFolder()
        let targetProjects = root.appendingPathComponent("projects")
        try targetProjects.ensureFolder()
        let sourceProjects = source.appendingPathComponent("projects")
        for project in try sourceProjects.children() {
            let target = targetProjects.appendingPathComponent(project.lastPathComponent)
            if !target.exists { try fm.copyItem(at: project, to: target) }
        }
        let data = try Data(contentsOf: source.appendingPathComponent("projects.json"))
        var index = try JSONDecoder().decode(ProjectRegistry.self, from: data)
        index.projects = index.projects.map { $0.localized(in: targetProjects) }
        try registry.writeJSON(index)
    }
}

func countWords(_ text: String) -> Int { text.reduce(into: 0) { if !$1.isWhitespace { $0 += 1 } } }

func chapterPrefix(_ fileName: String) -> Int {
    let digits = fileName.dropFirst(fileName.hasPrefix("第") ? 1 : 0).prefix { $0.isNumber }
    return Int(digits) ?? 0
}

func nextChapterNumber(_ chapters: [(Int, String)]) throws -> Int {
    let maximum = chapters.reduce(0) { max($0, $1.0, chapterPrefix($1.1)) }
    guard maximum < Int.max else { throw CocoaError(.fileWriteInvalidFileName) }
    return maximum + 1
}

func relativePath(from root: URL, to file: URL) -> String {
    let prefix = root.standardizedFileURL.path + "/"
    let path = file.standardizedFileURL.path
    return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : file.lastPathComponent
}

func backupFile(_ url: URL, in root: URL) throws {
    let fm = FileManager.default
    guard url.exists else { return }
    let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
    let target = root.appendingPathComponent(".xuanxuan-sync/backups")
        .appendingPathComponent("\(stamp)-\(UUID().uuidString)")
        .appendingPathComponent(relativePath(from: root, to: url))
    try target.deletingLastPathComponent().ensureFolder()
    try fm.copyItem(at: url, to: target)
}

/// Reuse parsed chapters between the shelf and editor. Never key by project ID alone.
final class ChapterCache<Value> {
    private struct Stamp: Equatable {
        let file: UInt64
        let size: UInt64
        let modified: Date
    }
    private final class Entry {
        let stamp: Stamp
        let value: Value

        init(_ stamp: Stamp, _ value: Value) {
            self.stamp = stamp
            self.value = value
        }
    }
    private let entries = NSCache<NSString, Entry>()
    init() { entries.totalCostLimit = 24 * 1024 * 1024 }
    func invalidate(_ url: URL) { entries.removeObject(forKey: url.path as NSString) }

    func read(_ url: URL, load: () throws -> Value) throws -> Value {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let file = attributes[.systemFileNumber] as? NSNumber,
              let size = attributes[.size] as? NSNumber,
              let date = attributes[.modificationDate] as? Date else { return try load() }
        let stamp = Stamp(file: file.uint64Value, size: size.uint64Value, modified: date)
        let key = url.path as NSString
        if let hit = entries.object(forKey: key), hit.stamp == stamp { return hit.value }
        let value = try load()
        entries.setObject(Entry(stamp, value), forKey: key, cost: size.intValue)
        return value
    }
}
