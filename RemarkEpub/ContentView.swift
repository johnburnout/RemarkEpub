import SwiftUI

struct ContentView: View {
    @Bindable var model: LibraryModel

    @State private var search = ""
    @State private var folder: [String]?
    @State private var selection: Set<Book.ID> = []
    @State private var sortOrder = [KeyPathComparator(\Book.title)]
    @State private var confirmsBooks = false
    @State private var booksToSend: [Book]?
    @AppStorage("keepFolders") private var keepFolders = true
    @AppStorage("withAuthor") private var withAuthor = true

    private var shown: [Book] {
        let words = search.searchKey.split(separator: " ")
        return model.books.filter { book in
            if let folder, !book.folder.starts(with: folder) { return false }
            let text = "\(book.title) \(book.authorText) \(book.folderText)".searchKey
            return words.allSatisfy { text.contains($0) }
        }
        .sorted(using: sortOrder)
    }

    var body: some View {
        let shown = shown
        VStack(spacing: 0) {
            table(shown)
            Divider()
            footer(shown)
        }
        .searchable(text: $search, prompt: "Titre ou auteur")
        .toolbar {
            Picker("Dossier", selection: $folder) {
                Text("Tous les dossiers").tag([String]?.none)
                ForEach(model.folders, id: \.self) { path in
                    Text(String(repeating: "    ", count: path.count - 1) + (path.last ?? ""))
                        .tag(Optional(path))
                }
            }
            Button("Actualiser", systemImage: "arrow.clockwise") { model.reload() }
                .help("Relire la bibliothèque reMarkable")
        }
        .disabled(model.isLoading)
        .onAppear { model.reload() }
        .onChange(of: search) { selection = [] }
        .onChange(of: folder) { selection = [] }
        .onChange(of: model.books) {
            selection = []
            if let folder, !model.folders.contains(folder) { self.folder = nil }
        }
        .alert(reportTitle, isPresented: reportShown, presenting: model.report) { _ in
            Button("OK") {}
            Button("Afficher dans le Finder") {
                if let url = model.destination { NSWorkspace.shared.open(url) }
            }
        } message: { report in
            Text(reportDetails(report))
        }
        .alert("Envoi vers Livres incomplet", isPresented: booksProblemShown, presenting: model.booksProblem) { _ in
            Button("OK") {}
        } message: { problem in
            Text(problem)
        }
        .confirmationDialog("Envoyer \(booksToSend?.count ?? 0) ePub vers Livres ?",
                            isPresented: $confirmsBooks, presenting: booksToSend) { books in
            Button("Envoyer") { model.sendToBooks(books) }
            Button("Annuler", role: .cancel) {}
        } message: { _ in
            Text("Livres peut ouvrir une fenêtre par livre, et ajouter en double ceux qu'il a déjà.")
        }
    }

    private func table(_ shown: [Book]) -> some View {
        Table(shown, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Titre", value: \.title) { cell($0.title, $0) }
                .width(min: 200, ideal: 420)
            TableColumn("Auteur", value: \.authorText) { cell($0.authorText, $0) }
                .width(min: 100, ideal: 200)
            TableColumn("Dossier", value: \.folderText) { cell($0.folderText, $0) }
                .width(min: 80, ideal: 150)
            TableColumn("Taille", value: \.sortSize) { book in
                cell(book.size?.formatted(.byteCount(style: .file)) ?? "Non téléchargé", book)
            }
            .width(min: 70, ideal: 90)
        }
        .disabled(model.isBusy)
        .overlay { placeholder(shown) }
    }

    private func cell(_ text: String, _ book: Book) -> some View {
        Text(text).lineLimit(1).help(text)
            .foregroundStyle(book.isAvailable ? .primary : .secondary)
    }

    @ViewBuilder private func placeholder(_ shown: [Book]) -> some View {
        if model.isLoading && model.books.isEmpty {
            ProgressView("Lecture de la bibliothèque…")
        } else if let problem = model.problem {
            ContentUnavailableView {
                Label(problem == .accessDenied ? "macOS bloque l'accès aux fichiers de reMarkable"
                                               : "Bibliothèque reMarkable introuvable",
                      systemImage: problem == .accessDenied ? "lock" : "questionmark.folder")
            } description: {
                Text(problem == .accessDenied
                     ? "Ouvrez Accès complet au disque, activez RemarkEpub (ajoutez-le avec + s'il n'y est pas), puis relancez l'application."
                     : "Installez l'application reMarkable, connectez-vous et laissez-la se synchroniser. Si ses données sont ailleurs, choisissez le dossier.")
            } actions: {
                if problem == .accessDenied {
                    Button("Ouvrir Accès complet au disque") { model.openPrivacySettings() }
                }
                Button("Réessayer") { model.reload() }
                Button("Choisir le dossier…") { model.chooseLibrary() }
            }
        } else if shown.isEmpty {
            ContentUnavailableView("Aucun ePub", systemImage: "book.closed")
        }
    }

    private func footer(_ shown: [Book]) -> some View {
        // Sans sélection, on prend tout ce qui est affiché.
        let chosen = shown.filter { $0.isAvailable && (selection.isEmpty || selection.contains($0.id)) }
        return HStack(spacing: 16) {
            if model.isExporting {
                ProgressView(value: Double(model.exportDone), total: Double(max(model.exportTotal, 1)))
                Button("Arrêter") { model.stopExport() }
            } else if model.isSendingToBooks {
                ProgressView().controlSize(.small)
                Text("Envoi vers Livres…").foregroundStyle(.secondary)
                Spacer()
            } else {
                Text(shown.count == model.books.count
                     ? "\(shown.count) ePub" : "\(shown.count) ePub sur \(model.books.count)")
                    .foregroundStyle(.secondary)
                Spacer()
                Toggle("Recréer les dossiers", isOn: $keepFolders)
                    .help("Range les livres dans les mêmes dossiers que sur la tablette")
                Toggle("Auteur dans le nom", isOn: $withAuthor)
                    .help("Nomme les fichiers « Titre - Auteur.epub »")
                Button(selection.isEmpty ? "Tout envoyer vers Livres (\(chosen.count))"
                                         : "Envoyer vers Livres (\(chosen.count))") {
                    if chosen.count > 5 {
                        booksToSend = chosen
                        confirmsBooks = true
                    } else {
                        model.sendToBooks(chosen)
                    }
                }
                .keyboardShortcut("b")
                .disabled(chosen.isEmpty)
                Button(selection.isEmpty ? "Tout exporter (\(chosen.count))…"
                                         : "Exporter la sélection (\(chosen.count))…") {
                    model.export(chosen, options: .init(keepFolders: keepFolders, withAuthor: withAuthor))
                }
                .keyboardShortcut("e")
                .buttonStyle(.borderedProminent)
                .disabled(chosen.isEmpty)
            }
        }
        .padding(12)
    }

    // MARK: - Bilan

    private var reportShown: Binding<Bool> {
        Binding { model.report != nil } set: { if !$0 { model.report = nil } }
    }

    private var booksProblemShown: Binding<Bool> {
        Binding { model.booksProblem != nil } set: { if !$0 { model.booksProblem = nil } }
    }

    private var reportTitle: String {
        let count = model.report?.copied.count ?? 0
        return "\(count) ePub exporté\(count > 1 ? "s" : "")"
    }

    private func reportDetails(_ report: ExportReport) -> String {
        var lines: [String] = []
        if !report.alreadyThere.isEmpty {
            lines.append("Déjà présents, non recopiés : \(report.alreadyThere.count)")
        }
        if !report.failures.isEmpty {
            lines.append("En échec : \(report.failures.count)")
            lines += report.failures.prefix(5).map { "\($0.book.title) : \($0.reason)" }
        }
        return lines.joined(separator: "\n")
    }
}
