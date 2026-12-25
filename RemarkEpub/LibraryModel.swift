import AppKit
import Observation

@MainActor @Observable
final class LibraryModel {
    private(set) var books: [Book] = []
    private(set) var problem: LibraryError?
    private(set) var isLoading = false

    private(set) var exportTotal = 0
    private(set) var exportDone = 0
    private(set) var destination: URL?
    var report: ExportReport?

    private var exportTask: Task<ExportReport, Never>?
    var isExporting: Bool { exportTask != nil }

    private(set) var isSendingToBooks = false
    var booksProblem: String?
    var isBusy: Bool { isExporting || isSendingToBooks }

    private static let libraryKey = "libraryPath"
    /// Dossier choisi dans les réglages, `nil` pour celui de reMarkable.
    private(set) var customLibrary = UserDefaults.standard.string(forKey: libraryKey)
        .map { URL(filePath: $0) }.flatMap(customOnly)
    var libraryLocation: URL { customLibrary ?? Library.defaultLocation }

    var folders: [[String]] {
        var all: Set<[String]> = []
        for book in books {
            for depth in book.folder.indices { all.insert(Array(book.folder[...depth])) }
        }
        return all.sorted { $0.joined(separator: "\u{1}").searchKey < $1.joined(separator: "\u{1}").searchKey }
    }

    func reload() {
        guard !isLoading else { return }
        isLoading = true
        let locations = customLibrary.map { [$0] } ?? Library.defaultLocations
        Task {
            let result = await Task.detached {
                Result { try Library.books(in: Library.find(in: locations)) }
            }.value
            switch result {
            case .success(let loaded):
                books = loaded
                problem = nil
            case .failure(let error):
                books = []
                problem = error as? LibraryError ?? .notFound
            }
            isLoading = false
        }
    }

    func chooseLibrary() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = libraryLocation
        panel.showsHiddenFiles = true
        panel.message = "Dossier de données de l'application reMarkable"
        panel.prompt = "Choisir"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        setLibrary(Self.customOnly(url))
    }

    /// `nil` si le dossier est celui par défaut.
    private static func customOnly(_ url: URL) -> URL? {
        url.standardizedFileURL.path == Library.defaultLocation.standardizedFileURL.path ? nil : url
    }

    func resetLibrary() { setLibrary(nil) }

    private func setLibrary(_ url: URL?) {
        customLibrary = url
        UserDefaults.standard.set(url?.path, forKey: Self.libraryKey)
        reload()
    }

    func openPrivacySettings() {
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        NSWorkspace.shared.open(URL(string: address)!)
    }

    func export(_ selection: [Book], options: ExportOptions) {
        guard !isBusy else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = "Où copier les ePub ?"
        panel.prompt = "Exporter ici"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        destination = url
        exportDone = 0
        exportTotal = selection.count
        let task = Task.detached {
            Exporter.export(selection, to: url, options: options) { index in
                Task { @MainActor in self.exportDone = index }
                return !Task.isCancelled
            }
        }
        exportTask = task
        Task {
            let result = await task.value
            exportTask = nil
            report = result
        }
    }

    func stopExport() { exportTask?.cancel() }

    // MARK: - Livres

    private nonisolated static let booksCopies =
        FileManager.default.temporaryDirectory.appending(path: "RemarkEpub-Livres")

    /// À n'appeler qu'au lancement : Livres ne dit pas quand il a fini de lire les copies.
    nonisolated static func clearBooksCopies() {
        try? FileManager.default.removeItem(at: booksCopies)
    }

    /// Ouvre des copies dans Livres, jamais les fichiers de reMarkable.
    func sendToBooks(_ books: [Book]) {
        guard !isBusy, !books.isEmpty else { return }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iBooksX") else {
            booksProblem = "L'application Livres est introuvable sur ce Mac."
            return
        }
        isSendingToBooks = true
        Task {
            let folder = Self.booksCopies.appending(path: UUID().uuidString)
            let result = await Task.detached {
                Exporter.export(books, to: folder, options: .init(keepFolders: false))
            }.value
            var problems = result.failures.prefix(5).map { "\($0.book.title) : \($0.reason)" }
            if result.failures.count > 5 { problems.append("Et \(result.failures.count - 5) autres en échec.") }
            if !result.copied.isEmpty {
                do {
                    _ = try await NSWorkspace.shared.open(result.copied, withApplicationAt: app,
                                                          configuration: NSWorkspace.OpenConfiguration())
                } catch {
                    problems.append(error.localizedDescription)
                }
            }
            isSendingToBooks = false
            if !problems.isEmpty { booksProblem = problems.joined(separator: "\n") }
        }
    }
}
