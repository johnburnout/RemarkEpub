import XCTest

final class LibraryTests: XCTestCase {
    private var root: URL!
    private var source: URL { root.appending(path: "desktop") }
    private var out: URL { root.appending(path: "out") }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func write(_ name: String, _ object: [String: Any]) throws {
        try JSONSerialization.data(withJSONObject: object).write(to: source.appending(path: name))
    }

    private func addFolder(_ id: String, _ name: String, in parent: String = "") throws {
        try write("\(id).metadata", ["visibleName": name, "parent": parent, "type": "CollectionType"])
    }

    private func add(_ id: String, _ name: String, in parent: String = "", authors: [String] = [],
                     data: String? = "x", kind: String = "epub", deleted: Bool = false) throws {
        try write("\(id).metadata", ["visibleName": name, "parent": parent,
                                     "type": "DocumentType", "deleted": deleted])
        try write("\(id).content", ["fileType": kind, "documentMetadata": ["authors": authors]])
        try data?.write(to: source.appending(path: "\(id).\(kind)"), atomically: true, encoding: .utf8)
    }

    private func exported() -> [String] {
        let paths = FileManager.default.subpaths(atPath: out.path) ?? []
        return paths.filter { $0.hasSuffix(".epub") || $0.hasSuffix(".part") }.sorted()
    }

    func testListsOnlyEpubsOutsideTrash() throws {
        try addFolder("f1", "Romans")
        try addFolder("f2", "Histoire", in: "f1")
        try addFolder("f3", "Vieux", in: "trash")
        try add("a", "Livre Un.epub", in: "f2", authors: ["Alice  Exemple"])
        try add("b", "Facture", kind: "pdf")
        try add("c", "Jeté", in: "trash")
        try add("d", "Jeté avec son dossier", in: "f3")
        try add("e", "Supprimé", deleted: true)
        let books = try Library.books(in: source)
        XCTAssertEqual(books.map(\.title), ["Livre Un"])
        XCTAssertEqual(books.first?.folder, ["Romans", "Histoire"])
        XCTAssertEqual(books.first?.authors, ["Alice Exemple"])
    }

    func testDamagedEntriesAndFolderLoops() throws {
        try addFolder("f1", "A", in: "f2")
        try addFolder("f2", "B", in: "f1")
        try add("a", "Livre", in: "f1")
        try "{pas du json".write(to: source.appending(path: "z.metadata"), atomically: true, encoding: .utf8)
        let books = try Library.books(in: source)
        XCTAssertEqual(books.map(\.folder), [["B", "A"]])
    }

    func testReadsAuthorFromEpub() throws {
        let work = root.appending(path: "work")
        try FileManager.default.createDirectory(at: work.appending(path: "META-INF"),
                                                withIntermediateDirectories: true)
        try #"<container xmlns="urn:x"><rootfiles><rootfile full-path="c.opf"/></rootfiles></container>"#
            .write(to: work.appending(path: "META-INF/container.xml"), atomically: true, encoding: .utf8)
        try #"<package xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:creator>Dupont</dc:creator></package>"#
            .write(to: work.appending(path: "c.opf"), atomically: true, encoding: .utf8)
        try add("a", "Livre Deux", data: nil)
        let zip = Process()
        zip.executableURL = URL(filePath: "/usr/bin/zip")
        zip.currentDirectoryURL = work
        zip.arguments = ["-qr", source.appending(path: "a.epub").path, "."]
        try zip.run()
        zip.waitUntilExit()
        XCTAssertEqual(try Library.books(in: source).first?.authors, ["Dupont"])
    }

    func testExportNeverOverwrites() throws {
        try add("a", "Livre Trois", data: "un")
        try add("b", "Livre Trois", data: "deux")
        try add("c", "Livre Trois", data: "un")
        let books = try Library.books(in: source)
        XCTAssertEqual(Exporter.export(books, to: out).alreadyThere.count, 1)
        XCTAssertEqual(exported(), ["Livre Trois (2).epub", "Livre Trois.epub"])
        XCTAssertTrue(Exporter.export(books, to: out).copied.isEmpty)
    }

    func testExportFoldersAndMissingFile() throws {
        try addFolder("f", "Dossier / Test")
        try add("a", "partie/livre", in: "f", authors: ["Martin"])
        try add("b", "Absent", data: nil)
        let books = try Library.books(in: source)
        let report = Exporter.export(books, to: out)
        XCTAssertEqual(exported(), ["Dossier - Test/partie-livre - Martin.epub"])
        XCTAssertEqual(report.failures.map(\.book.title), ["Absent"])
    }

    func testFlatExportWithoutAuthor() throws {
        try addFolder("f", "Romans")
        try add("a", "Livre Un", in: "f", authors: ["Exemple"])
        _ = Exporter.export(try Library.books(in: source), to: out,
                            options: .init(keepFolders: false, withAuthor: false))
        XCTAssertEqual(exported(), ["Livre Un.epub"])
    }

    func testNames() throws {
        XCTAssertEqual(Exporter.safeName("../.. "), "-")
        XCTAssertEqual(Exporter.safeName("..."), "Sans titre")
        XCTAssertLessThanOrEqual(Exporter.safeName(String(repeating: "é", count: 400)).utf8.count, 200)
        try add("a", String(repeating: "é", count: 400), authors: ["Dupont"])
        let stem = Exporter.fileStem(for: try Library.books(in: source)[0], withAuthor: true)
        XCTAssertTrue(stem.hasSuffix(" - Dupont"))
        XCTAssertLessThanOrEqual(stem.utf8.count, 200)
    }

    func testFolderWithoutMetadataIsNotALibrary() throws {
        try "x".write(to: source.appending(path: "a.epub"), atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try Library.books(in: source)) {
            XCTAssertEqual($0 as? LibraryError, .notFound)
        }
        try addFolder("f", "Romans")
        XCTAssertEqual(try Library.books(in: source), [])
    }

    func testMissingLibrary() {
        XCTAssertThrowsError(try Library.find(in: [root.appending(path: "rien")])) {
            XCTAssertEqual($0 as? LibraryError, .notFound)
        }
    }
}
