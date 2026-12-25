import Foundation

/// Un ePub synchronisé par l'application reMarkable.
struct Book: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let authors: [String]
    let folder: [String]
    let url: URL
    /// `nil` quand le fichier n'est pas téléchargé sur ce Mac.
    let size: Int64?

    var isAvailable: Bool { size != nil }
    var authorText: String { authors.joined(separator: ", ") }
    var folderText: String { folder.joined(separator: " / ") }
    var sortSize: Int64 { size ?? -1 }
}

enum LibraryError: Error, Equatable {
    case notFound
    case accessDenied
}

/// Lecture du stockage local de l'application reMarkable, sans jamais y écrire.
///
/// Tous les documents y sont à plat dans un seul dossier :
/// - `<uuid>.metadata` : JSON avec le nom affiché, le dossier parent et le type ;
/// - `<uuid>.content` : JSON avec le type de fichier et les auteurs ;
/// - `<uuid>.epub` : le livre d'origine.
enum Library {
    static let defaultLocations = [
        "Library/Containers/com.remarkable.desktop/Data/Library/Application Support/remarkable/desktop",
        "Library/Application Support/remarkable/desktop",
    ].map { FileManager.default.homeDirectoryForCurrentUser.appending(path: $0) }

    /// Dossier utilisé tant qu'aucun autre n'est choisi.
    static var defaultLocation: URL {
        defaultLocations.first { FileManager.default.fileExists(atPath: $0.path) } ?? defaultLocations[0]
    }

    static func find(in locations: [URL] = defaultLocations) throws -> URL {
        var denied = false
        for location in locations {
            do {
                _ = try fileNames(in: location)
                return location
            } catch LibraryError.accessDenied {
                denied = true
            } catch {
                continue
            }
        }
        throw denied ? LibraryError.accessDenied : LibraryError.notFound
    }

    /// Liste les ePub, hors corbeille. Un dossier sans aucun `.metadata` n'est pas
    /// une bibliothèque reMarkable : `notFound`, plutôt qu'une liste vide.
    static func books(in library: URL) throws -> [Book] {
        let names = try fileNames(in: library).filter { $0.hasSuffix(".metadata") }
        guard !names.isEmpty else { throw LibraryError.notFound }
        var metadata: [String: Metadata] = [:]
        for name in names {
            let data = try? Data(contentsOf: library.appending(path: name))
            metadata[String(name.dropLast(".metadata".count))] = Metadata(json: data)
        }

        var books: [Book] = []
        for (id, entry) in metadata where !entry.isFolder && !entry.deleted {
            let url = library.appending(path: "\(id).epub")
            let size = fileSize(url)
            let content = jsonObject(try? Data(contentsOf: library.appending(path: "\(id).content")))
            guard content["fileType"] as? String == "epub" || size != nil,
                  let folder = folderPath(from: entry.parent, in: metadata)
            else { continue }

            let info = content["documentMetadata"] as? [String: Any] ?? [:]
            var authors = cleanAuthors(info["authors"] as? [Any] ?? [])
            if authors.isEmpty, size != nil {
                authors = EpubFile.authors(of: url)
            }
            var title = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if title.lowercased().hasSuffix(".epub") { title = String(title.dropLast(5)) }
            books.append(Book(id: id, title: title.isEmpty ? id : title, authors: authors,
                              folder: folder, url: url, size: size))
        }
        return books.sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    static func cleanAuthors(_ raw: [Any]) -> [String] {
        var result: [String] = []
        for case let name as String in raw {
            let clean = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !clean.isEmpty, !result.contains(clean) { result.append(clean) }
        }
        return result
    }

    // MARK: - Détails du format

    private struct Metadata {
        var name = ""
        var parent = ""
        var isFolder = false
        var deleted = false

        init(json data: Data?) {
            let object = jsonObject(data)
            name = object["visibleName"] as? String ?? ""
            parent = object["parent"] as? String ?? ""
            isFolder = object["type"] as? String == "CollectionType"
            deleted = object["deleted"] as? Bool ?? false
        }
    }

    private static func jsonObject(_ data: Data?) -> [String: Any] {
        guard let data else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private static func fileNames(in directory: URL) throws -> [String] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: directory.path)
        } catch let error as CocoaError where error.code == .fileReadNoPermission {
            throw LibraryError.accessDenied
        } catch {
            throw LibraryError.notFound
        }
    }

    private static func fileSize(_ url: URL) -> Int64? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular
        else { return nil }
        return (attributes[.size] as? NSNumber)?.int64Value
    }

    /// Chemin des dossiers, ou `nil` si le document est dans la corbeille.
    private static func folderPath(from start: String, in metadata: [String: Metadata]) -> [String]? {
        var names: [String] = []
        var seen: Set<String> = []
        var parent = start
        while !parent.isEmpty, seen.insert(parent).inserted {
            if parent == "trash" { return nil }
            guard let entry = metadata[parent] else { break }
            if entry.deleted { return nil }
            names.insert(entry.name.isEmpty ? "Sans nom" : entry.name, at: 0)
            parent = entry.parent
        }
        return names
    }
}

/// Lit les auteurs dans l'ePub lui-même, quand reMarkable ne les a pas relevés.
enum EpubFile {
    static func authors(of epub: URL) -> [String] {
        guard let container = xml("META-INF/container.xml", in: epub),
              let path = try? container.nodes(forXPath: "//*[local-name()='rootfile']/@full-path")
                  .first?.stringValue,
              let package = xml(path, in: epub),
              let creators = try? package.nodes(forXPath: "//*[local-name()='creator']")
        else { return [] }
        return Library.cleanAuthors(creators.compactMap(\.stringValue))
    }

    private static func xml(_ entry: String, in epub: URL) -> XMLDocument? {
        guard !entry.hasPrefix("-") else { return nil }
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/unzip")
        process.arguments = ["-p", epub.path, entry]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return try? XMLDocument(data: data, options: .nodeLoadExternalEntitiesNever)
    }
}
