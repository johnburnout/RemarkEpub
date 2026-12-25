import SwiftUI

struct SettingsView: View {
    let model: LibraryModel

    var body: some View {
        Form {
            Section("Dossier de données reMarkable") {
                Text(model.libraryLocation.path)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text(status).foregroundStyle(.secondary)
                HStack {
                    Button("Modifier…") { model.chooseLibrary() }
                    Button("Rétablir par défaut") { model.resetLibrary() }
                        .disabled(model.customLibrary == nil)
                    if model.problem == .accessDenied {
                        Button("Autoriser l'accès…") { model.openPrivacySettings() }
                    }
                }
                .disabled(model.isLoading || model.isBusy)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var status: String {
        if model.isLoading { return "Lecture en cours…" }
        switch model.problem {
        case .accessDenied: return "macOS bloque l'accès à ce dossier"
        case .notFound: return "Aucune donnée reMarkable dans ce dossier"
        case nil:
            let count = model.books.count
            return "\(count) ePub trouvé\(count > 1 ? "s" : "")"
        }
    }
}
