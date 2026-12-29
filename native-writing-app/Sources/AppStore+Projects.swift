import AppKit
import UniformTypeIdentifiers

extension AppStore {
    private func isInLibrary(_ project: WritingProject) -> Bool {
        projects.contains { $0.id == project.id && $0.path == project.path }
    }

    func openProject(_ project: WritingProject) {
        guard isInLibrary(project), saveNow() else { return }
        openSavedProject(project)
    }

    private func openSavedProject(_ project: WritingProject) {
        perform("打开作品失败") {
            var opened = project
            opened.lastOpenedAt = isoNow()
            try service.updateProject(opened)
            let nextProjects = try service.loadProjects()
            let nextChapters = try service.listChapters(project: opened)
            let nextDocs = try service.listRelatedDocs(project: opened)
            stopShelfUpdates()
            resetWorkspace()
            selectedProject = opened
            projects = nextProjects
            chapters = nextChapters
            relatedDocs = nextDocs
            stats = service.calculateStats(chapters: chapters, frequencyDays: opened.frequencyDays)
            if let next = chapters.first(where: { $0.id == stats.nextChapterId }) ?? chapters.first {
                loadChapter(next, in: opened)
            } else if let doc = relatedDocs.first { loadRelatedDoc(doc, in: opened) }
        }
    }

    func resetWorkspace() {
        clearEditor()
        selectedProject = nil
        editingProject = nil
        chapters = []
        relatedDocs = []
        reference = nil
        stats = ProjectStats()
        workspaceMode = .writing
        showingChapterNavigator = false
    }

    func createProject(name: String, description: String) {
        guard saveNow() else { return }
        perform("新建作品失败") {
            let project = try service.createProject(name: name, description: description)
            projects = try service.loadProjects()
            guard isInLibrary(project) else { return }
            openSavedProject(project)
        }
    }

    func updateProjectDetails(name: String, description: String) {
        guard let project = editingProject else { return }
        perform("修改书名失败") {
            let updated = try service.updateProjectDetails(project: project, name: name, description: description)
            editingProject = nil
            projects = try service.loadProjects()
            if selectedProject?.id == updated.id { selectedProject = updated }
        }
    }
    func chooseFile(_ title: String, types: [UTType], failure: String,
                    action: @escaping (AppStore, URL) throws -> Void) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url, let self else { return }
            self.perform(failure) { try action(self, url) }
        }
    }

    func chooseCover(for project: WritingProject) {
        chooseFile("选择作品封面", types: [.png, .jpeg, .heic], failure: "设置封面失败") { store, url in
            guard store.isInLibrary(project) else { return }
            try store.service.setProjectCover(project: project, imageURL: url)
            store.reloadBookshelf()
        }
    }

    func removeCover(for project: WritingProject) {
        perform("移除封面失败") {
            try service.removeProjectCover(project: project)
            reloadBookshelf()
        }
    }

    func revealSelectedProjectFolder() {
        guard let selectedProject else { return }
        NSWorkspace.shared.activateFileViewerSelecting([selectedProject.folder])
    }

    func revealSyncFolder() {
        let root = service.dataRoot
        NSWorkspace.shared.activateFileViewerSelecting([root])
    }
    func enableICloudSync() { perform("选择文件夹失败") { switchLibrary(to: try service.chooseSharedFolder()) } }
    func disableICloudSync() { switchLibrary(to: nil) }
}
