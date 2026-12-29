import SwiftUI

let appDisplayName = "萱萱写作 · 演示"
let appSupportRoot = DemoWorkspace.localRoot
let settingsURL = appSupportRoot.appendingPathComponent("settings.json")
let chapterStatuses = [
    ("planned", "已排期"), ("drafting", "正在写"), ("revising", "待修"),
    ("ready", "可发布"), ("scheduled", "已定时"), ("published", "已发布")
]
let statusLabels = Dictionary(uniqueKeysWithValues: chapterStatuses)

struct Chapter: Identifiable, Equatable {
    var id: String { fileName }
    var displayTitle: String { meta.title.isEmpty ? "未命名章节" : meta.title }
    var numberLabel: String { meta.chapter == 0 ? "?" : String(meta.chapter) }
    var searchText: String { "\(meta.chapter) \(meta.title) \(fileName)" }
    var fileName: String
    var url: URL
    var meta: ChapterMeta
    var body: String
    var wordCount: Int
}

typealias RelatedDocKind = RelatedDocFileKind

struct RelatedDoc: Identifiable, Equatable {
    var id: String { relativePath }
    var title, category: String
    var url: URL
    var relativePath: String
    var wordCount: Int
    var fileKind: RelatedDocKind
}

enum EditorTarget { case none, chapter, related }

enum WorkspaceMode { case writing, organizing, referencing }

struct ProjectStats {
    var totalChapters = 0, totalWords = 0
    var supportUpdates = 0, supportDays = 0
    var nextChapterId = "", nextChapterTitle = ""
}

struct EditorStats: Equatable {
    var totalWords = 0, paragraphWords = 0, selectedWords = 0
}

struct Snapshot: Identifiable {
    var id: String { fileName }
    var fileName: String
    var createdAt: Date
    var url: URL
    var label: String {
        let prefix = fileName.hasPrefix("before-restore-") ? "恢复前 " : ""
        return prefix + createdAt.formatted(date: .numeric, time: .standard)
    }
}

struct WritingTheme: Identifiable, Equatable {
    let id, name: String
    let background, text: NSColor
    let appBackground, sidebarBackground, panelBackground, cardBackground: Color
    let border, accent, primaryText, secondaryText, mutedText, inputBackground, selectedBackground: Color
    var editorBackground: Color { Color(nsColor: background) }
    var editorText: Color { Color(nsColor: text) }
}

private func ink(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
}

private func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> Color {
    Color(nsColor: ink(r, g, b))
}

let writingThemes: [WritingTheme] = [
    .init(id: "sujian", name: "素笺", background: ink(1, 1, 1), text: ink(0.10, 0.10, 0.10),
          appBackground: rgb(0.965, 0.953, 0.925), sidebarBackground: rgb(0.925, 0.908, 0.86),
          panelBackground: rgb(0.945, 0.933, 0.90), cardBackground: rgb(1.0, 0.992, 0.972),
          border: rgb(0.86, 0.84, 0.79), accent: rgb(0.184, 0.435, 0.45),
          primaryText: rgb(0.12, 0.10, 0.08), secondaryText: rgb(0.40, 0.36, 0.30),
          mutedText: rgb(0.56, 0.52, 0.45), inputBackground: rgb(1.0, 0.995, 0.98),
          selectedBackground: rgb(0.88, 0.96, 0.96)),
    .init(id: "xingjian", name: "杏笺", background: ink(1.00, 0.96, 0.86), text: ink(0.13, 0.11, 0.08),
          appBackground: rgb(0.965, 0.925, 0.82), sidebarBackground: rgb(0.93, 0.875, 0.75),
          panelBackground: rgb(0.95, 0.90, 0.79), cardBackground: rgb(1.0, 0.965, 0.875),
          border: rgb(0.84, 0.75, 0.61), accent: rgb(0.56, 0.34, 0.16),
          primaryText: rgb(0.16, 0.11, 0.06), secondaryText: rgb(0.44, 0.31, 0.18),
          mutedText: rgb(0.60, 0.48, 0.34), inputBackground: rgb(1.0, 0.975, 0.90),
          selectedBackground: rgb(0.93, 0.80, 0.62)),
    .init(id: "zhuqing", name: "竹青", background: ink(0.91, 0.97, 0.93), text: ink(0.08, 0.16, 0.12),
          appBackground: rgb(0.895, 0.945, 0.91), sidebarBackground: rgb(0.82, 0.90, 0.85),
          panelBackground: rgb(0.86, 0.925, 0.885), cardBackground: rgb(0.95, 0.985, 0.955),
          border: rgb(0.70, 0.80, 0.73), accent: rgb(0.16, 0.42, 0.31),
          primaryText: rgb(0.06, 0.16, 0.11), secondaryText: rgb(0.23, 0.42, 0.32),
          mutedText: rgb(0.43, 0.58, 0.48), inputBackground: rgb(0.96, 0.99, 0.97),
          selectedBackground: rgb(0.78, 0.90, 0.83)),
    .init(id: "xuanye", name: "玄夜", background: ink(0.04, 0.04, 0.05), text: ink(0.92, 0.92, 0.90),
          appBackground: rgb(0.055, 0.060, 0.075), sidebarBackground: rgb(0.075, 0.083, 0.105),
          panelBackground: rgb(0.070, 0.077, 0.095), cardBackground: rgb(0.12, 0.13, 0.16),
          border: rgb(0.34, 0.38, 0.46), accent: rgb(0.52, 0.70, 0.92),
          primaryText: rgb(0.94, 0.96, 0.99), secondaryText: rgb(0.70, 0.76, 0.86),
          mutedText: rgb(0.55, 0.60, 0.70), inputBackground: rgb(0.14, 0.15, 0.18),
          selectedBackground: rgb(0.18, 0.30, 0.48)),
    .init(id: "canghai", name: "藏海", background: ink(0.05, 0.10, 0.20), text: ink(0.93, 0.95, 0.98),
          appBackground: rgb(0.045, 0.085, 0.145), sidebarBackground: rgb(0.060, 0.115, 0.195),
          panelBackground: rgb(0.055, 0.105, 0.175), cardBackground: rgb(0.095, 0.17, 0.28),
          border: rgb(0.30, 0.42, 0.58), accent: rgb(0.56, 0.75, 1.0), primaryText: rgb(0.94, 0.97, 1.0),
          secondaryText: rgb(0.72, 0.80, 0.92), mutedText: rgb(0.56, 0.65, 0.78),
          inputBackground: rgb(0.11, 0.20, 0.32), selectedBackground: rgb(0.16, 0.31, 0.52))
]

struct AppSettings: Codable, Equatable {
    var themeId = "sujian", fontName = "Songti SC", fontSize = 19.0
    var sidebarWidth = 240.0, detailWidth = 280.0, drawerWidth = 460.0
    var syncEnabled = false, syncRootPath = ""
    var phonePreviewFontSize = 18.0, phonePreviewHorizontalPadding = 34.0, phonePreviewLineSpacing = 10.0

    static let defaults = AppSettings()
    var theme: WritingTheme { writingThemes.first(where: { $0.id == themeId }) ?? writingThemes[0] }
    var editorBackgroundNSColor: NSColor { theme.background }
    var editorTextNSColor: NSColor { theme.text }
    enum CodingKeys: String, CodingKey {
        case themeId, fontName, fontSize, sidebarWidth, detailWidth, drawerWidth
        case syncEnabled, syncRootPath, phonePreviewFontSize, phonePreviewHorizontalPadding, phonePreviewLineSpacing
    }
    var editorFont: NSFont {
        NSFont(name: fontName, size: CGFloat(fontSize)) ?? NSFont.systemFont(ofSize: CGFloat(fontSize))
    }
    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) throws -> T {
            try container.decodeIfPresent(T.self, forKey: key) ?? fallback
        }
        themeId = try value(.themeId, themeId)
        fontName = try value(.fontName, fontName)
        fontSize = try value(.fontSize, fontSize)
        sidebarWidth = try value(.sidebarWidth, sidebarWidth)
        detailWidth = try value(.detailWidth, detailWidth)
        drawerWidth = try value(.drawerWidth, drawerWidth)
        syncEnabled = try value(.syncEnabled, syncEnabled)
        syncRootPath = try value(.syncRootPath, syncRootPath)
        phonePreviewFontSize = try value(.phonePreviewFontSize, phonePreviewFontSize)
        phonePreviewHorizontalPadding = try value(.phonePreviewHorizontalPadding, phonePreviewHorizontalPadding)
        phonePreviewLineSpacing = try value(.phonePreviewLineSpacing, phonePreviewLineSpacing)
        if !writingThemes.contains(where: { $0.id == themeId }) { self.themeId = "sujian" }
    }
}

enum FindReplaceAction: Equatable {
    case findNext, findPrevious, replaceCurrent, replaceAll, replaceSelection
}

struct FindReplaceOptions: Equatable {
    var caseSensitive = false
    var wholeWord = false
}

struct FindReplaceRequest: Equatable {
    var id = UUID()
    var action: FindReplaceAction = .findNext
    var find = ""
    var replacement = ""
    var options = FindReplaceOptions()
}
