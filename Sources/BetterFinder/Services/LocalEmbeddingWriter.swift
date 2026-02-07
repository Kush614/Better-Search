import Foundation

actor LocalEmbeddingWriter {
    private let handle: FileHandle
    private let encoder = JSONEncoder()

    init(fileURL: URL) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)

        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.removeItem(at: fileURL)
        }

        FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        self.handle = try FileHandle(forWritingTo: fileURL)
    }

    deinit {
        try? handle.close()
    }

    func append(records: [FileChunkRecord]) throws {
        for record in records {
            var line = try encoder.encode(record)
            line.append(0x0A)
            try handle.write(contentsOf: line)
        }
    }
}
