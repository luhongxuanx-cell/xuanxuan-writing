import AppKit
import UniformTypeIdentifiers

extension AppStore {
    func saveSettings() {
        perform("保存外观失败") {
            var normalized = settings
            normalized.fontSize = min(28, max(14, normalized.fontSize))
            normalized.sidebarWidth = min(320, max(170, normalized.sidebarWidth))
            normalized.detailWidth = min(380, max(220, normalized.detailWidth))
            normalized.drawerWidth = min(620, max(360, normalized.drawerWidth))
            normalized.phonePreviewFontSize = min(28, max(14, normalized.phonePreviewFontSize))
            normalized.phonePreviewHorizontalPadding = min(80, max(18, normalized.phonePreviewHorizontalPadding))
            normalized.phonePreviewLineSpacing = min(20, max(4, normalized.phonePreviewLineSpacing))
            settings = normalized
            try service.saveSettings(normalized)
        }
    }

    func setTheme(_ themeId: String) {
        settings.themeId = themeId
        saveSettings()
    }

    func adjust(_ key: WritableKeyPath<AppSettings, Double>, by delta: Double) {
        settings[keyPath: key] += delta
        saveSettings()
    }

    func exportChapterImage() {
        guard editorTarget == .chapter else {
            alert("无法生成图片", "请先打开一个章节。")
            return
        }
        let title = editorTitle
        let body = editorBuffer.text
        let panel = NSSavePanel()
        panel.title = "保存章节图片"
        panel.nameFieldStringValue = safeFileName(editorTitle.isEmpty ? "未命名章节" : editorTitle) + ".png"
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url, let self else { return }
            self.perform("生成图片失败") {
                try self.service.exportChapterImage(title: title, body: body, settings: self.settings, to: url)
            }
        }
    }
    func openPhonePreview() { showingPhonePreview = true }
}
