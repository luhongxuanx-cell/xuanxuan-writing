import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow?
    private let store: AppStore

    init(store: AppStore = AppStore()) {
        self.store = store
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildMenu()
        let content = ContentView().environmentObject(store).frame(minWidth: 1180, minHeight: 760)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1240, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = appDisplayName
        window.delegate = self
        window.center()
        window.contentView = NSHostingView(rootView: content)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        store.saveNow() ? .terminateNow : .terminateCancel
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { store.saveNow() }
    @objc private func saveCurrentDocument(_ sender: Any?) { store.saveNow() }
    @objc private func openCommandPalette(_ sender: Any?) { store.showingCommandPalette = true }
    @objc private func openChapterNavigator(_ sender: Any?) { store.showingChapterNavigator = true }

    private func buildMenu() {
        let mainMenu = NSMenu()
        func menu(_ name: String) -> NSMenu {
            let item = NSMenuItem()
            let submenu = NSMenu(title: name)
            item.submenu = submenu
            mainMenu.addItem(item)
            return submenu
        }
        menu("").addItem(withTitle: "退出\(appDisplayName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = menu("文件")
        file.addItem(withTitle: "保存", action: #selector(saveCurrentDocument(_:)), keyEquivalent: "s")
        file.addItem(withTitle: "章节目录", action: #selector(openChapterNavigator(_:)), keyEquivalent: "j")
        file.addItem(withTitle: "命令盘", action: #selector(openCommandPalette(_:)), keyEquivalent: "k")
        let edit = menu("编辑")
        edit.addItem(withTitle: "撤回", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = mainMenu
    }
}
