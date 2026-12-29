import Foundation

extension AppStore {
    func selectChapter(_ chapter: Chapter) {
        guard let project = selectedProject, saveNow() else { return }
        loadChapter(chapter, in: project)
    }

    func selectRelatedDoc(_ doc: RelatedDoc) {
        guard let project = selectedProject, saveNow() else { return }
        loadRelatedDoc(doc, in: project)
    }
    // Call only after a successful save or after clearing the old workspace.
    func loadChapter(_ chapter: Chapter, in project: WritingProject) {
        perform("读取章节失败") {
            let fresh = try service.readChapter(project: project, fileName: chapter.fileName)
            record(.chapter(fresh), in: project, reloading: true)
        }
    }

    func loadRelatedDoc(_ doc: RelatedDoc, in project: WritingProject) {
        perform("读取资料失败") {
            let fresh = try service.readRelatedDoc(project: project, doc: doc)
            record(.related(fresh.doc, body: fresh.body), in: project, reloading: true)
        }
    }
    @discardableResult
    func saveNow() -> Bool {
        guard let document else { return true }
        do {
            try saveCurrentDocument(document)
            saveState = "已保存"
            lastSavedAt = formattedNow("HH:mm:ss")
            return true
        } catch {
            saveState = "保存失败"
            alert("保存失败", error.localizedDescription)
            return false
        }
    }

    private func saveCurrentDocument(_ document: EditorDocument) throws {
        guard var project = selectedProject else { throw AppError("请检查当前作品位置") }
        let body = editorBuffer.text
        let saved: EditorDocument
        switch document {
        case .related(var doc, let previousBody):
            guard body != previousBody else { return }
            try service.saveRelatedDoc(project: project, doc: doc, body: body)
            doc.wordCount = countWords(body)
            saved = .related(doc, body: body)
        case .chapter(var chapter):
            let meta = editedMetadata(for: chapter)
            guard body != chapter.body || meta != chapter.meta else { return }
            try service.saveChapter(project: project, fileName: chapter.fileName, meta: meta, body: body)
            chapter.meta = meta
            chapter.body = body
            chapter.wordCount = countWords(body)
            saved = .chapter(chapter)
        }
        project.updatedAt = isoNow()
        try service.updateProject(project)
        selectedProject = project
        record(saved, in: project, reloading: false)
    }

    private func editedMetadata(for chapter: Chapter) -> ChapterMeta {
        var meta = chapter.meta
        meta.title = editorTitle.trimmed
        meta.status = editorStatus
        meta.targetWords = Int(editorTargetWords) ?? 0
        meta.published = editorPublished || editorStatus == "published"
        meta.publishAt = editorPublishAt
        if !meta.published {
            meta.publishedAt = ""
        } else if meta.publishedAt.isEmpty { meta.publishedAt = formattedNow("yyyy-MM-dd") }
        return meta
    }

    func restoreSnapshot(_ snapshot: Snapshot) {
        guard let project = selectedProject, let document else { return }
        perform("恢复快照失败") {
            // Saving a dirty buffer may rotate latest.md. Read the requested version first.
            let bytes = try Data(contentsOf: snapshot.url)
            guard saveNow() else { return }
            switch document {
            case .chapter(let chapter):
                try service.restoreSnapshot(project: project, key: document.snapshotKey, targetURL: chapter.url, bytes: bytes)
                loadChapter(chapter, in: project)
            case .related(let doc, _):
                try service.restoreSnapshot(project: project, key: document.snapshotKey, targetURL: doc.url, bytes: bytes)
                loadRelatedDoc(doc, in: project)
            }
        }
    }
}

/// The selection and its last saved text always belong to the same file.
enum EditorDocument {
    case chapter(Chapter)
    case related(RelatedDoc, body: String)

    var body: String {
        switch self {
        case .chapter(let chapter): return chapter.body
        case .related(_, let body): return body
        }
    }
    var snapshotKey: String {
        switch self {
        case .chapter(let chapter): return chapter.fileName
        case .related(let doc, _): return "相关/\(doc.relativePath)"
        }
    }
}
