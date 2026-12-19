import Foundation

struct IslandTrashRecord: Codable, Identifiable {
    let id: UUID
    let originalName: String
    let storedName: String
    let trashedAt: Date
}

final class IslandTrashStore {
    private let documents: URL
    private let trashDirectory: URL
    private var indexURL: URL { trashDirectory.appendingPathComponent("index.json") }
    private let files = FileManager.default

    init(documentsURL: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]) throws {
        documents = documentsURL.standardizedFileURL
        trashDirectory = documentsURL.appendingPathComponent("IslandCoreTrash", isDirectory: true)
        try files.createDirectory(at: trashDirectory, withIntermediateDirectories: true)
    }

    func list() throws -> [IslandTrashRecord] {
        guard files.fileExists(atPath: indexURL.path) else { return [] }
        let data = try Data(contentsOf: indexURL)
        return try JSONDecoder().decode([IslandTrashRecord].self, from: data)
            .sorted { $0.trashedAt > $1.trashedAt }
    }

    func moveToTrash(_ url: URL) throws {
        let source = url.standardizedFileURL
        guard source.deletingLastPathComponent() == documents,
              source != trashDirectory,
              files.fileExists(atPath: source.path) else {
            throw SystemAccessError.denied("回收站只接收应用文档目录中的文件。")
        }
        var records = try list()
        let id = UUID()
        let storedName = id.uuidString + "__" + source.lastPathComponent
        let destination = trashDirectory.appendingPathComponent(storedName)
        try files.moveItem(at: source, to: destination)
        let record = IslandTrashRecord(id: id, originalName: source.lastPathComponent,
                                       storedName: storedName, trashedAt: Date())
        records.append(record)
        do {
            try save(records)
        } catch {
            try? files.moveItem(at: destination, to: source)
            throw error
        }
    }

    func restore(_ record: IslandTrashRecord) throws {
        var records = try list()
        guard records.contains(where: { $0.id == record.id }) else {
            throw SystemAccessError.invalidPath
        }
        let source = trashDirectory.appendingPathComponent(record.storedName)
        guard files.fileExists(atPath: source.path) else { throw SystemAccessError.invalidPath }
        let destination = uniqueDestination(for: record.originalName)
        try files.moveItem(at: source, to: destination)
        records.removeAll { $0.id == record.id }
        do {
            try save(records)
        } catch {
            try? files.moveItem(at: destination, to: source)
            throw error
        }
    }

    func deletePermanently(_ record: IslandTrashRecord) throws {
        var records = try list()
        guard records.contains(where: { $0.id == record.id }) else {
            throw SystemAccessError.invalidPath
        }
        let target = trashDirectory.appendingPathComponent(record.storedName)
        if files.fileExists(atPath: target.path) {
            try files.removeItem(at: target)
        }
        records.removeAll { $0.id == record.id }
        try save(records)
    }

    private func uniqueDestination(for name: String) -> URL {
        let candidate = documents.appendingPathComponent(name)
        guard files.fileExists(atPath: candidate.path) else { return candidate }
        let base = candidate.deletingPathExtension().lastPathComponent
        let ext = candidate.pathExtension
        var index = 2
        while true {
            let suffix = ext.isEmpty ? "" : ".\(ext)"
            let next = documents.appendingPathComponent("\(base) (\(index))\(suffix)")
            if !files.fileExists(atPath: next.path) { return next }
            index += 1
        }
    }

    private func save(_ records: [IslandTrashRecord]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(records).write(to: indexURL, options: .atomic)
    }
}
