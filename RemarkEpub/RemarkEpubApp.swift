import SwiftUI

@main
struct RemarkEpubApp: App {
    @State private var model = LibraryModel()

    init() { LibraryModel.clearBooksCopies() }

    var body: some Scene {
        Window("RemarkEpub", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 900, minHeight: 420)
        }
        .defaultSize(width: 980, height: 640)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("À propos de RemarkEpub") { AboutPanel.show() }
            }
            CommandGroup(after: .newItem) {
                Button("Actualiser") { model.reload() }
                    .keyboardShortcut("r")
                    .disabled(model.isBusy)
            }
        }
        Settings {
            SettingsView(model: model)
        }
    }
}
