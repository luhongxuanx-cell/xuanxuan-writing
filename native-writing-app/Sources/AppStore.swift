import SwiftUI

final class EditorBuffer {
    var text = ""
}

final class AppStore: ObservableObject {
    @Published var projects: [WritingProject] = []
    @Published private(set) var shelfStats: [String: ProjectStats] = [:]
    private var shelfTask: Task<Void, Never>?
    @Published var selectedProject: WritingProject?
    @Published var chapters: [Chapter] = []
    @Published var relatedDocs: [RelatedDoc] = []
    @Published var reference: (doc: RelatedDoc, body: String)?
    @Published private(set) var document: EditorDocument?
    @Published var stats = ProjectStats()
    @Published private(set) var snapshots: [Snapshot] = []

    @Published var editorTitle = "" { didSet { markEditorChanged() } }
    @Published var editorStatus = "drafting" { didSet { markEditorChanged() } }
    @Published var editorPublishAt = "" { didSet { markEditorChanged() } }
    @Published var editorTargetWords = "" { didSet { markEditorChanged() } }
    @Published var editorPublished = false { didSet { markEditorChanged() } }
    @Published private(set) var wordCounts = EditorStats()
    @Published var saveState = "未保存"
    @Published var lastSavedAt = ""

    @Published var showingPhonePreview = false
    @Published var showingNewProject = false
    @Published var showingSyncSettings = false
    @Published var editingProject: WritingProject?
    @Published var showingChapterNavigator = false
    @Published var showingNewChapter = false
    @Published var showingNewRelatedDoc = false
    @Published var showingCommandPalette = false
    @Published var editorRequests = EditorRequests()
    @Published var showingFindReplace = false
    @Published var settings = AppSettings.defaults
    @Published var workspaceMode: WorkspaceMode = .writing

    var theme: WritingTheme { settings.theme }
    let alert: (String, String) -> Void
    let editorBuffer = EditorBuffer()
    private var loading = false
    private(set) var service = FileService()

    var selectedChapter: Chapter? {
        if case .chapter(let chapter) = document { return chapter }
        return nil
    }
    var selectedRelatedDoc: RelatedDoc? {
        if case .related(let doc, _) = document { return doc }
        return nil
    }
    var editorTarget: EditorTarget {
        switch document {
        case .chapter: return .chapter
        case .related: return .related
        case nil: return .none
        }
    }
    init(alert: @escaping (String, String) -> Void = showAlert) { self.alert = alert }

    // MARK: - Library and shelf
    private func updateShelf() {
        stopShelfUpdates()
        let books = projects
        let files = service
        shelfTask = Task.detached(priority: .utility) { [weak self] in
            for book in books {
                guard !Task.isCancelled else { return }
                guard let chapters = try? files.listChapters(project: book) else { continue }
                let result = files.calculateStats(chapters: chapters, frequencyDays: book.frequencyDays)
                await MainActor.run { [weak self] in
                    guard !Task.isCancelled else { return }
                    self?.shelfStats[book.path] = result
                }
            }
        }
    }

    func perform(_ failure: String, _ action: () throws -> Void) {
        do { try action() }
        catch { alert(failure, error.localizedDescription) }
    }

    func boot() {
        guard selectedProject == nil else { return }
        do {
            settings = try service.loadSettings()
            service = FileService(settings: settings)
            projects = try service.loadProjects()
            updateShelf()
        } catch {
            saveState = "读取失败"
            alert("启动失败", error.localizedDescription)
        }
    }

    func reloadBookshelf() {
        perform("刷新失败") {
            projects = try service.loadProjects()
            updateShelf()
        }
    }

    func stopShelfUpdates() {
        shelfTask?.cancel()
        shelfTask = nil
    }

    func backToShelf() {
        guard saveNow() else { return }
        if let project = selectedProject { shelfStats[project.path] = stats }
        resetWorkspace()
        reloadBookshelf()
    }

    func switchLibrary(to root: URL?) {
        guard saveNow() else { return }
        perform("切换作品库失败") {
            var next = settings
            next.syncEnabled = root != nil
            next.syncRootPath = root?.path ?? ""
            let candidate = FileService(settings: next)
            let loaded = try candidate.loadProjects()
            try candidate.saveSettings(next)
            resetWorkspace()
            service = candidate
            settings = next
            projects = loaded
            shelfStats = [:]
            updateShelf()
        }
    }

    // MARK: - Current document
    func record(_ next: EditorDocument, in project: WritingProject, reloading: Bool) {
        document = next
        if reloading { loadEditorFields() }
        switch next {
        case .chapter(let chapter):
            if let index = chapters.firstIndex(where: { $0.id == chapter.id }), chapters[index] != chapter {
                chapters[index] = chapter
                stats = service.calculateStats(chapters: chapters, frequencyDays: project.frequencyDays)
            }
        case .related(let doc, let body):
            if let index = relatedDocs.firstIndex(where: { $0.id == doc.id }) { relatedDocs[index] = doc }
            if reference?.doc.id == doc.id { reference = (doc, body) }
        }
        do { snapshots = try service.listSnapshots(project: project, key: next.snapshotKey) }
        catch {
            snapshots = []
            alert("无法列出快照", error.localizedDescription)
        }
    }

    func clearEditor() {
        document = nil
        loadEditorFields()
        snapshots = []
    }

    // Loading replaces the editor contents. Saving only updates the baseline,
    // leaving the live text, selection and undo history in place.
    private func loadEditorFields() {
        loading = true
        defer { loading = false }
        let meta = selectedChapter?.meta
        editorTitle = meta?.title ?? selectedRelatedDoc?.title ?? ""
        editorStatus = meta?.status ?? ""
        if editorStatus.isEmpty && selectedRelatedDoc == nil { editorStatus = "drafting" }
        editorPublishAt = meta?.publishAt ?? ""
        let target = meta?.targetWords ?? 0
        editorTargetWords = target == 0 ? "" : String(target)
        editorPublished = meta?.published ?? false
        let body = document?.body ?? ""
        editorBuffer.text = body
        lastSavedAt = ""
        applyEditorStats(editorStats(for: body, selectedRange: NSRange(location: 0, length: 0)))
        editorRequests.reload = UUID()
        saveState = document == nil ? "未保存" : "已保存"
    }

    func markEditorChanged() {
        guard !loading, document != nil, saveState != "未保存" else { return }
        saveState = "未保存"
    }

    func applyEditorStats(_ stats: EditorStats) {
        if wordCounts != stats { wordCounts = stats }
    }

    // MARK: - Editor commands
    func requestFormat() { editorRequests.format = UUID() }
    func requestProofread() { editorRequests.proofread = UUID() }

    func runFindReplace(action: FindReplaceAction, find: String, replacement: String, options: FindReplaceOptions) {
        editorRequests.find = FindReplaceRequest(action: action, find: find, replacement: replacement, options: options)
    }

    func findReplaceCount(find: String, options: FindReplaceOptions) -> Int {
        rangesForFind(find, in: editorBuffer.text, options: options).count
    }

    func wordGapText() -> String {
        guard let target = Int(editorTargetWords), target > 0 else { return "未设目标" }
        return String(wordCounts.totalWords - target)
    }

    func missingFields() -> String {
        var fields: [String] = []
        if editorTitle.trimmed.isEmpty { fields.append("标题") }
        if editorStatus.isEmpty { fields.append("状态") }
        if editorPublishAt.isEmpty { fields.append("预计发布日期") }
        return fields.isEmpty ? "无" : fields.joined(separator: "、")
    }
}
