import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        Group {
            if store.selectedProject == nil {
                BookshelfView()
            } else { WorkspaceView() }
        }.foregroundColor(store.theme.editorText).background(store.theme.appBackground)
        .onAppear { store.boot() }.sheet(isPresented: $store.showingNewProject) {
            ProjectForm().environmentObject(store).frame(width: 420)
        }.sheet(item: $store.editingProject) { project in
            ProjectForm(project: project).environmentObject(store).frame(width: 420)
        }.sheet(isPresented: $store.showingNewChapter) {
            NewDocumentForm(chapter: true).environmentObject(store).frame(width: 380)
        }.sheet(isPresented: $store.showingNewRelatedDoc) {
            NewDocumentForm(chapter: false).environmentObject(store).frame(width: 420)
        }.sheet(isPresented: $store.showingSyncSettings) {
            SyncSettingsView().environmentObject(store).frame(width: 520)
        }.sheet(isPresented: $store.showingPhonePreview) {
            PhonePreviewView(title: store.editorTitle, bodyText: store.editorBuffer.text)
                .environmentObject(store).frame(width: 390, height: 760)
        }.sheet(isPresented: $store.showingFindReplace) {
            FindReplacePanel().environmentObject(store).frame(width: 520)
        }.sheet(isPresented: $store.showingCommandPalette) {
            CommandPaletteView().environmentObject(store).frame(width: 620, height: 620)
        }
    }
}
