import Foundation

struct ExportOptions: Sendable {
    var keepFolders = true
    var withAuthor = true
}

struct ExportReport: Sendable {
    struct Failure: Sendable {
        let book: Book
        let reason: String
    }

    var copied: [URL] = []
    var alreadyThere: [Book] = []
    var failures: [Failure] = []
}

enum Exporter {
    static let maxNameBytes = 200

    /// Copie les livres sans jamais écraser de fichier : un livre déjà exporté à
    /// l'identique est ignoré, un livre différent du même nom reçoit un numéro.
    /// `progress` est appelé avant chaque livre ; `false` arrête l'export.
    static func export(
        _ books: [Book], to destination: URL, options: ExportOptions = .init(),
        progress: (Int) -> Bool = { _ in true }
    ) -> ExportReport {
        let files = FileManager.default
        var report = ExportReport()
        for (index, book) in books.enumerated() {
            guard progress(index) else { break }
            guard book.isAvailable else {
                report.failures.append(.init(book: book, reason: "fichier non téléchargé sur ce Mac"))
                continue
            }
            do {
                var directory = destination
                if options.keepFolders {
                    for name in book.folder { directory.append(path: safeName(name)) }
                }
                try files.createDirectory(at: directory, withIntermediateDirectories: true)
                if let target = freeTarget(for: book, in: directory, withAuthor: options.withAuthor) {
                    try copy(book.url, to: target)
                    report.copied.append(target)
                } else {
                    report.alreadyThere.append(book)
                }
            } catch {
                report.failures.append(.init(book: book, reason: error.localizedDescription))
            }
        }
        return report
    }

    /// Transforme un titre en nom de fichier accepté partout.
    static func safeName(_ text: String, maxBytes: Int = maxNameBytes) -> String {
        let edges = CharacterSet(charactersIn: ". ")
        var name = text.precomposedStringWithCanonicalMapping
            .replacingOccurrences(of: #"[/\\:|]+"#, with: "-", options: .regularExpression)
            .replacingOccurrences(of: #"[\x00-\x1f\x7f*?"<>]+"#, with: " ", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: edges)
        while name.utf8.count > maxBytes { name.removeLast() }
        name = name.trimmingCharacters(in: edges)
        return name.isEmpty ? "Sans titre" : name
    }

    static func fileStem(for book: Book, withAuthor: Bool) -> String {
        guard withAuthor, let author = book.authors.first,
              !book.title.searchKey.contains(author.searchKey)
        else { return safeName(book.title) }
        // Raccourcir le titre plutôt que perdre l'auteur.
        let suffix = safeName(book.authors.count > 1 ? "\(author) et al." : author, maxBytes: 60)
        return "\(safeName(book.title, maxBytes: maxNameBytes - 65)) - \(suffix)"
    }

    /// Premier nom libre, ou `nil` si le même livre est déjà là.
    private static func freeTarget(for book: Book, in directory: URL, withAuthor: Bool) -> URL? {
        let stem = fileStem(for: book, withAuthor: withAuthor)
        var target = directory.appending(path: "\(stem).epub")
        var number = 2
        while FileManager.default.fileExists(atPath: target.path) {
            if FileManager.default.contentsEqual(atPath: book.url.path, andPath: target.path) {
                return nil
            }
            target = directory.appending(path: "\(stem) (\(number)).epub")
            number += 1
        }
        return target
    }

    /// Passe par un fichier temporaire : jamais d'ePub à moitié écrit.
    private static func copy(_ source: URL, to target: URL) throws {
        let files = FileManager.default
        let temporary = target.deletingLastPathComponent()
            .appending(path: ".remarkepub-\(UUID().uuidString).part")
        do {
            try files.copyItem(at: source, to: temporary)
            try files.moveItem(at: temporary, to: target)
        } catch {
            try? files.removeItem(at: temporary)
            throw error
        }
    }
}

extension String {
    /// Texte sans accents ni majuscules, pour chercher et comparer.
    var searchKey: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }
}
