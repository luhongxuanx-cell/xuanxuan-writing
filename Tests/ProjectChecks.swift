import Foundation

// Both smoke executables run the same checks against their own storage implementation.
func checkProjectNotes(in library: TestLibrary) throws {
    let book = try library.createProject(name: "测试书架", description: "")
    let duplicate = try library.createProject(name: "测试书架", description: "")
    precondition(duplicate.path == book.path + "-2")
    let first = try library.createChapter(project: book, title: "  雨后：一封信  ")
    let draft = URL(fileURLWithPath: book.path).appendingPathComponent("drafts/第001章-雨后：一封信.md")
    precondition(first.fileName == draft.lastPathComponent)
    let raw = try String(contentsOf: draft, encoding: .utf8)
    let parsed = ChapterDocument(raw)
    let fields = Dictionary(uniqueKeysWithValues: parsed.header.components(separatedBy: "\n").compactMap(ChapterDocument.field))
    precondition(ChapterDocument.title(fields["title"] ?? "") == "雨后：一封信")
    precondition(parsed.body.isEmpty && fields["chapter"] == "1" && fields["status"] == "drafting")
    precondition(fields["published"] == "false" && fields["target_words"] == "")
    let initial = try library.listRelatedDocs(project: book)
    precondition(Set(initial.map(\.title)) == ["作品设定", "作品大纲", "角色设定", "灵感记录"])
    let outline = URL(fileURLWithPath: book.path).appendingPathComponent("notes/作品大纲.md")
    try "保留已有大纲".write(to: outline, atomically: true, encoding: .utf8)
    for expected in ["人物.md", "人物-2.md", "人物-3.md"] {
        let doc = try library.createRelatedDoc(project: book, title: "人物", category: "角色设定")
        precondition(doc.relativePath == "notes/角色设定/" + expected)
    }
    let allNotes = try library.listRelatedDocs(project: book)
    let outlineText = try String(contentsOf: outline, encoding: .utf8)
    precondition(allNotes.count == 7 && outlineText == "保留已有大纲")
}
