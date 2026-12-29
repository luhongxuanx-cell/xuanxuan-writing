import SwiftUI
import UniformTypeIdentifiers

struct MobileBookshelfView: View {
    @StateObject private var model = MobileStore()
    @AppStorage("xuanxuan.mobileThemeId") private var themeId = "plain"
    @State private var showingNewProject = false
    @State private var showingFolderPicker = false
    @State private var projectToDelete: WritingProject?
    private var theme: MobileTheme { MobileTheme.byId(themeId) }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.shell.ignoresSafeArea()
                VStack(spacing: 16) {
                    MobileBookshelfHeader(theme: theme, syncState: model.syncState,
                                          connectAction: { showingFolderPicker = true },
                                          disconnectAction: model.disconnectFolder)
                    ScrollView {
                        if model.projects.isEmpty {
                            MobileEmptyBookshelf(theme: theme, connectAction: { showingFolderPicker = true },
                                                 createAction: { showingNewProject = true })
                                .padding(.top, 48)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 126), spacing: 20)], spacing: 28) {
                                ForEach(model.projects) { project in
                                    NavigationLink {
                                        MobileProjectView(project: project, store: model.store, theme: theme)
                                    } label: {
                                        MobileBookCover(project: project,
                                            summary: model.summaries[project.id] ?? ProjectSummary(), theme: theme)
                                    }.buttonStyle(.plain).accessibilityIdentifier("book-\(project.id)")
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            projectToDelete = project
                                        } label: { Label("删除小说", systemImage: "trash") }
                                    }
                                }
                            }.padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 30)
                        }
                    }.scrollBounceBehavior(.always).refreshable { await model.refreshFromICloud() }
                }
            }.navigationTitle("").navigationBarTitleDisplayMode(.inline).toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ThemeMenu(themeId: $themeId, theme: theme)
                    Button {
                        mobileTapFeedback()
                        showingNewProject = true
                    } label: { Image(systemName: "plus") }
                }
            }.tint(theme.accent)
            .alert("删除小说？", isPresented: Binding(get: { projectToDelete != nil }, set: { if !$0 { projectToDelete = nil } })) {
                Button("取消", role: .cancel) { projectToDelete = nil }
                Button("移到废纸篓", role: .destructive) {
                    if let project = projectToDelete { model.deleteProject(project) }
                    projectToDelete = nil
                }
            } message: { Text("会把作品文件夹移到废纸篓，并从书架移除。可从文件 App 或 Mac 废纸篓找回。") }
            .sheet(isPresented: $showingNewProject) {
                MobileCreationSheet(theme: theme, isNote: false) { name, _, _ in
                    model.createProject(named: name)
                    showingNewProject = false
                }
            }
            .fileImporter(isPresented: $showingFolderPicker, allowedContentTypes: [.folder],
                          allowsMultipleSelection: false, onCompletion: model.connectFolder)
            .overlay(alignment: .bottom) {
                if !model.errorText.isEmpty {
                    Text(model.errorText).font(.caption).foregroundStyle(theme.text).padding(.horizontal, 14)
                        .padding(.vertical, 10).background(theme.panel.opacity(0.96), in: Capsule())
                        .padding(.bottom, 18)
                }
            }.task { model.boot() }
        }.environmentObject(model)
    }
}

struct MobileBookshelfHeader: View {
    let theme: MobileTheme
    let syncState: MobileSyncState
    let connectAction: () -> Void
    let disconnectAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "book.closed.fill").resizable().scaledToFit().frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 3) {
                    Text("萱萱写作 · 演示").font(.title3.weight(.bold)).foregroundStyle(theme.text)
                    Text("随手码字，回到 Mac 继续写").font(.caption).foregroundStyle(theme.secondaryText)
                }
                Spacer()
                Menu {
                    Button("连接 iCloud 文件夹", action: connectAction)
                    if case .connected = syncState {
                        Button("断开连接", role: .destructive, action: disconnectAction)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: syncState.label.icon)
                        Text(syncState.label.title).lineLimit(1)
                        Image(systemName: "ellipsis").font(.caption.weight(.bold))
                    }.font(.caption.weight(.semibold)).foregroundStyle(theme.text).padding(.horizontal, 10)
                    .padding(.vertical, 7).background(theme.subtlePaper, in: Capsule())
                    .overlay(Capsule().stroke(theme.line))
                }
            }
            Text(syncState.label.detail).font(.caption2).foregroundStyle(theme.mutedText).lineLimit(1)
        }.padding(.horizontal, 20).padding(.top, 8)
    }
}

struct MobileEmptyBookshelf: View {
    let theme: MobileTheme
    let connectAction: () -> Void
    let createAction: () -> Void

    var body: some View {
        Spacer()
        VStack(spacing: 14) {
            Image(systemName: "books.vertical").font(.system(size: 44)).foregroundStyle(theme.accent)
            Text("还没有作品").font(.title3.weight(.bold)).foregroundStyle(theme.text)
            Text("可以连接 iCloud Drive 里的“萱萱写作”文件夹，也可以先在手机上新建一本。").font(.callout)
                .foregroundStyle(theme.secondaryText).multilineTextAlignment(.center).padding(.horizontal, 18)
            Button("连接 iCloud 文件夹", action: connectAction).buttonStyle(.borderedProminent)
            Button("新建作品", action: createAction).buttonStyle(.bordered)
        }.padding(24).paperPanel(theme.panel, border: theme.line, radius: 20).padding(24)
        Spacer()
    }
}

struct ThemeMenu: View {
    @Binding var themeId: String
    let theme: MobileTheme

    var body: some View {
        Menu {
            ForEach(MobileTheme.all) { item in
                Button {
                    themeId = item.id
                } label: { Label(item.name, systemImage: item.id == themeId ? "checkmark" : "circle") }
            }
        } label: {
            Text(theme.name).font(.callout.weight(.semibold)).foregroundStyle(theme.text)
                .padding(.horizontal, 10).padding(.vertical, 6).background(theme.button, in: Capsule())
                .overlay(Capsule().stroke(theme.line))
        }
    }
}

struct MobileBookCover: View {
    let project: WritingProject
    let summary: ProjectSummary
    let theme: MobileTheme

    var body: some View {
        VStack(spacing: 9) {
            ZStack {
                if let coverPath = project.coverImagePath, let image = UIImage(contentsOfFile: coverPath) {
                    Image(uiImage: image).resizable().scaledToFill().clipped()
                } else {
                    RoundedRectangle(cornerRadius: 9).fill(theme.subtlePaper)
                    HStack(spacing: 0) {
                        Rectangle().fill(theme.accent.opacity(0.42)).frame(width: 13)
                        Rectangle().fill(theme.line.opacity(0.24)).frame(width: 1)
                        Spacer()
                    }
                    Text(project.name).font(mobileWritingFont(size: 17, weight: .semibold))
                        .foregroundStyle(theme.text).multilineTextAlignment(.center).lineLimit(4)
                        .minimumScaleFactor(0.78).padding(.horizontal, 18)
                }
                RoundedRectangle(cornerRadius: 9).stroke(theme.line)
            }.clipShape(RoundedRectangle(cornerRadius: 9)).aspectRatio(2/3, contentMode: .fit)
            .shadow(color: .black.opacity(theme.id == "night" || theme.id == "sea" ? 0.28 : 0.11), radius: 9, y: 5)
            Text(project.name).font(.caption.weight(.semibold)).foregroundStyle(theme.text).lineLimit(1)
            Text("\(summary.chapterCount) 章 · \(summary.totalWords) 字").font(.caption)
                .foregroundStyle(theme.mutedText)
        }
    }
}
