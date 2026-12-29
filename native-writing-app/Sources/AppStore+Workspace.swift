import AppKit
import UniformTypeIdentifiers

extension AppStore {
    private func reloadChapters(in project: WritingProject) throws {
        chapters = try service.listChapters(project: project)
        stats = service.calculateStats(chapters: chapters, frequencyDays: project.frequencyDays)
    }

    func createChapter(title: String) {
        guard let project = selectedProject, saveNow() else { return }
        perform("新建章节失败") {
            let chapter = try service.createChapter(project: project, title: title)
            try reloadChapters(in: project)
            loadChapter(chapter, in: project)
            showingChapterNavigator = false
        }
    }

    func adjacentChapter(offset: Int) -> Chapter? {
        guard let selectedChapter,
              let index = chapters.firstIndex(where: { $0.id == selectedChapter.id }) else {
            return offset > 0 ? chapters.first : chapters.last
        }
        let targetIndex = index + offset
        guard chapters.indices.contains(targetIndex) else { return nil }
        return chapters[targetIndex]
    }

    func selectAdjacentChapter(offset: Int) {
        guard let chapter = adjacentChapter(offset: offset) else { return }
        selectChapter(chapter)
        showingChapterNavigator = false
    }

    func requestDeleteChapter(_ chapter: Chapter) {
        let alert = NSAlert()
        alert.messageText = "删除章节？"
        alert.informativeText = "将把“第 \(chapter.meta.chapter) 章 \(chapter.meta.title)”移动到系统废纸篓，可从废纸篓找回。"
            + "\n\n文件：\(chapter.fileName)\n\n如果这是当前打开的章节，会先保存当前改动。"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "移到废纸篓")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn { deleteChapter(chapter) }
    }

    private func deleteChapter(_ chapter: Chapter) {
        guard var project = selectedProject else { return }
        let deletingCurrent = selectedChapter?.id == chapter.id
        guard saveNow() else { return }
        let oldIndex = chapters.firstIndex(where: { $0.id == chapter.id })
        perform("删除章节失败") {
            try service.deleteChapter(project: project, chapter: chapter)
            if deletingCurrent { clearEditor() }
            project.updatedAt = isoNow()
            try service.updateProject(project)
            selectedProject = project
            try reloadChapters(in: project)
            projects = try service.loadProjects()
            if deletingCurrent, let oldIndex, !chapters.isEmpty {
                let fallbackIndex = min(oldIndex, chapters.count - 1)
                loadChapter(chapters[fallbackIndex], in: project)
            }
        }
    }

    func createRelatedDoc(title: String, category: String, fileKind: RelatedDocKind = .markdown) {
        guard let project = selectedProject, saveNow() else { return }
        perform("新建资料失败") {
            let doc = try service.createRelatedDoc(project: project, title: title, category: category, fileKind: fileKind)
            relatedDocs = try service.listRelatedDocs(project: project)
            showingNewRelatedDoc = false
            loadRelatedDoc(doc, in: project)
        }
    }

    func importTextDoc() {
        guard let project = selectedProject else { return }
        chooseFile("导入 TXT 资料", types: [.plainText], failure: "导入 TXT 失败") { store, url in
            guard store.selectedProject?.path == project.path, store.saveNow() else { return }
            let doc = try store.service.importTextDoc(project: project, sourceURL: url)
            store.relatedDocs = try store.service.listRelatedDocs(project: project)
            store.loadRelatedDoc(doc, in: project)
        }
    }

    func openRelatedReference(_ doc: RelatedDoc) {
        guard let project = selectedProject else { return }
        perform("打开参照失败") {
            reference = try service.readRelatedDoc(project: project, doc: doc)
            workspaceMode = .referencing
        }
    }

    func openReferenceInEditor() {
        guard let doc = reference?.doc else { return }
        selectRelatedDoc(doc)
        if selectedRelatedDoc?.id == doc.id { reference = nil }
    }

    func setWorkspaceMode(_ mode: WorkspaceMode) {
        workspaceMode = mode
        if mode != .referencing {
            reference = nil
        } else if reference == nil, let doc = selectedRelatedDoc ?? relatedDocs.first {
            openRelatedReference(doc)
        }
    }
}
