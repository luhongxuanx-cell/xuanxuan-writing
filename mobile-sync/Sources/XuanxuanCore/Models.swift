import Foundation

public struct MobileChapter: Identifiable, Hashable {
    public var id: String { fileName }
    public var fileName: String
    public var chapterNumber: Int
    public var title, body: String
    public var wordCount: Int
    public var rawFrontmatter: String

    public init(fileName: String, chapterNumber: Int = 0, title: String, body: String,
                wordCount: Int, rawFrontmatter: String = "") {
        self.fileName = fileName
        self.chapterNumber = chapterNumber
        self.title = title
        self.body = body
        self.wordCount = wordCount
        self.rawFrontmatter = rawFrontmatter
    }
}

public struct RelatedDoc: Identifiable, Hashable {
    public var id: String { relativePath }
    public var title, category, relativePath, body: String
    public var fileKind: RelatedDocFileKind

    public init(title: String, category: String, relativePath: String, body: String,
                fileKind: RelatedDocFileKind = .markdown) {
        self.title = title
        self.category = category
        self.relativePath = relativePath
        self.body = body
        self.fileKind = fileKind
    }
}

public struct ProjectSummary: Hashable {
    public var chapterCount: Int
    public var totalWords: Int

    init(chapters: [MobileChapter]) {
        self.init(chapterCount: chapters.count, totalWords: chapters.reduce(0) { $0 + $1.wordCount })
    }

    public init(chapterCount: Int = 0, totalWords: Int = 0) {
        self.chapterCount = chapterCount
        self.totalWords = totalWords
    }
}

struct ChapterBookmark {
    let key: String
    let defaults: UserDefaults

    init(project: WritingProject, defaults: UserDefaults = .standard) {
        key = "recentChapter.\(project.path).\(project.id)"
        self.defaults = defaults
    }
    func remember(_ chapter: MobileChapter) { defaults.set(chapter.id, forKey: key) }

    func resume(in chapters: [MobileChapter]) -> MobileChapter? {
        let recent = defaults.string(forKey: key)
        return chapters.first { $0.id == recent } ?? chapters.first
    }
}
