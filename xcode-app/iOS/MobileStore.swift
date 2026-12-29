import Foundation
import SwiftUI

enum MobileSyncState: Equatable {
    case local
    case syncing(URL)
    case connected(URL)
    case needsReconnect
    var label: (title: String, detail: String, icon: String) {
        switch self {
        case .local: ("本机", "当前作品只保存在这台 iPhone", "iphone")
        case .syncing(let url): ("正在同步", "正在等待 \(url.lastPathComponent) 里的作品文件", "arrow.triangle.2.circlepath.icloud")
        case .connected(let url): ("已连接文件夹", url.lastPathComponent, "icloud")
        case .needsReconnect: ("需要重连", "请重新选择“萱萱写作”文件夹", "exclamationmark.icloud")
        }
    }
}

@MainActor
final class MobileStore: ObservableObject {
    @Published var projects: [WritingProject] = []
    @Published var summaries: [String: ProjectSummary] = [:]
    @Published var errorText = ""
    @Published var syncState: MobileSyncState = .local
    private(set) var store: ICloudWritingStore = ICloudWritingStore()
    private var scopedFolder: ScopedFolderAccess?
    private var iCloudWarmupTask: Task<Void, Never>?
    private let bookmarkKey = "xuanxuan.demo.folderBookmark"
    private var summaryTask: Task<Void, Never>?

    func boot() {
        #if targetEnvironment(simulator) && DEBUG
        if ProcessInfo.processInfo.environment["XUANXUAN_UI_TEST"] != nil {
            reload()
            return
        }
        #endif
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else {
            useFolder(nil)
            return
        }
        do {
            var stale = false
            let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            guard !stale, let access = ScopedFolderAccess(url) else { throw CocoaError(.fileReadNoPermission) }
            useFolder(access)
        } catch {
            useFolder(nil)
            syncState = .needsReconnect
        }
    }

    private func useFolder(_ access: ScopedFolderAccess?) {
        summaryTask?.cancel()
        iCloudWarmupTask?.cancel()
        projects = []
        summaries = [:]
        scopedFolder = access
        store = ICloudWritingStore(rootURL: access?.url)
        if let access {
            reloadAfterICloudSettles(url: access.url)
        } else {
            syncState = .local
            reload()
        }
    }

    func reload() {
        do {
            if case .connected = syncState { try store.requestICloudDownloads() }
            let loadedProjects = try store.loadProjects()
            projects = loadedProjects
            summaries = [:]
            errorText = ""
            loadSummariesInBackground(for: loadedProjects)
        } catch { errorText = "无法读取作品：\(error.localizedDescription)" }
    }

    func refreshFromICloud() async {
        if case .connected(let url) = syncState {
            reloadAfterICloudSettles(url: url)
            await iCloudWarmupTask?.value
        } else { reload() }
    }

    private func reloadAfterICloudSettles(url: URL) {
        iCloudWarmupTask?.cancel()
        let activeStore = store
        syncState = .syncing(url)
        errorText = ""
        iCloudWarmupTask = Task {
            let foundExistingFiles = await activeStore.warmUpICloudDrive()
            guard !Task.isCancelled, store === activeStore else { return }
            syncState = .connected(url)
            reload()
            if !foundExistingFiles && projects.isEmpty { errorText = "iCloud 还没把作品文件同步下来，稍后可下拉刷新。" }
        }
    }

    func updateSummary(for id: String, chapters: [MobileChapter]) {
        summaryTask?.cancel()
        summaries[id] = ProjectSummary(chapters: chapters)
        let missing = projects.filter { summaries[$0.id] == nil }
        if !missing.isEmpty { loadSummariesInBackground(for: missing) }
    }

    private func loadSummariesInBackground(for loadedProjects: [WritingProject]) {
        let activeStore = store
        summaryTask?.cancel()
        summaryTask = Task.detached {
            var nextSummaries: [String: ProjectSummary] = [:]
            for project in loadedProjects {
                guard !Task.isCancelled else { return }
                nextSummaries[project.id] = (try? activeStore.projectSummary(project)) ?? ProjectSummary()
            }
            let completedSummaries = nextSummaries
            await MainActor.run {
                guard !Task.isCancelled, self.store === activeStore else { return }
                let currentIds = Set(self.projects.map(\.id))
                for (projectId, summary) in completedSummaries where currentIds.contains(projectId) {
                    self.summaries[projectId] = summary
                }
            }
        }
    }

    func connectFolder(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            guard let access = ScopedFolderAccess(url) else {
                syncState = .needsReconnect
                errorText = "无法访问这个文件夹，请重新选择。"
                return
            }
            let bookmark = try url.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
            useFolder(access)
        } catch {
            syncState = .needsReconnect
            errorText = "连接失败：\(error.localizedDescription)"
        }
    }

    func disconnectFolder() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        useFolder(nil)
    }

    func createProject(named name: String) {
        do {
            _ = try store.createProject(name: name)
            reload()
        } catch { errorText = "新建失败：\(error.localizedDescription)" }
    }

    func deleteProject(_ project: WritingProject) {
        do {
            try store.deleteProjectMovingToTrash(project)
            reload()
        } catch { errorText = "删除失败：\(error.localizedDescription)" }
    }
}

private final class ScopedFolderAccess {
    let url: URL
    private let scoped: Bool

    init?(_ url: URL) {
        self.url = url
        scoped = url.startAccessingSecurityScopedResource()
        guard scoped || FileManager.default.isReadableFile(atPath: url.path) else { return nil }
    }
    deinit { if scoped { url.stopAccessingSecurityScopedResource() } }
}
