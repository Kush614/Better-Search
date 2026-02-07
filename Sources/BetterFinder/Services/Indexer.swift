import Foundation
import CryptoKit

struct Indexer {
    let fileScanner: FileScanner
    let chunker: TextChunker
    let embedder: EmbeddingProvider

    func listEligibleFiles(in rootUrl: URL, mode: IndexingMode) throws -> [URL] {
        try fileScanner.listEligibleFiles(
            in: rootUrl,
            includeAllFileTypes: mode == .fileNamesOnly
        )
    }

    func index(
        files: [URL],
        rootUrl: URL,
        mode: IndexingMode,
        client: SupabaseRestClient?,
        localWriter: LocalEmbeddingWriter?,
        onFileIndexed: @escaping (_ filePath: String, _ indexedChunks: Int) -> Void
    ) async throws {
        let batchSize = 32

        for fileUrl in files {
            let records = try recordsForFile(fileUrl, rootUrl: rootUrl, mode: mode)
            guard !records.isEmpty else { continue }

            var batch: [FileChunkRecord] = []
            batch.reserveCapacity(batchSize)

            for record in records {
                batch.append(record)
                if batch.count >= batchSize {
                    try await writeBatch(batch, client: client, localWriter: localWriter)
                    batch.removeAll(keepingCapacity: true)
                }
            }

            if !batch.isEmpty {
                try await writeBatch(batch, client: client, localWriter: localWriter)
            }

            onFileIndexed(fileUrl.path, records.count)
        }
    }

    private func recordsForFile(_ fileUrl: URL, rootUrl: URL, mode: IndexingMode) throws -> [FileChunkRecord] {
        let nameContext = semanticNameContext(for: fileUrl, rootUrl: rootUrl)

        switch mode {
        case .fileNamesOnly:
            let embedding = try embedder.embed(nameContext)
            return [makeRecord(fileUrl: fileUrl, chunkIndex: 0, content: nameContext, embedding: embedding)]

        case .fileContents:
            guard let text = fileScanner.readText(from: fileUrl) else {
                return []
            }

            let chunks = chunker.chunk(text)
            if chunks.isEmpty {
                let embedding = try embedder.embed(nameContext)
                return [makeRecord(fileUrl: fileUrl, chunkIndex: 0, content: nameContext, embedding: embedding)]
            }

            var records: [FileChunkRecord] = []
            records.reserveCapacity(chunks.count)

            for (index, chunk) in chunks.enumerated() {
                let searchableText = "\(nameContext)\n\(chunk)"
                let embedding = try embedder.embed(searchableText)
                records.append(makeRecord(fileUrl: fileUrl, chunkIndex: index, content: searchableText, embedding: embedding))
            }
            return records
        }
    }

    private func semanticNameContext(for fileUrl: URL, rootUrl: URL) -> String {
        let fullPath = fileUrl.path
        let rootPath = rootUrl.path.hasSuffix("/") ? rootUrl.path : rootUrl.path + "/"
        let relativePath = fullPath.hasPrefix(rootPath)
            ? String(fullPath.dropFirst(rootPath.count))
            : fileUrl.lastPathComponent

        let filename = fileUrl.deletingPathExtension().lastPathComponent
        let ext = fileUrl.pathExtension.isEmpty ? "none" : fileUrl.pathExtension.lowercased()
        let tokens = tokenize("\(filename) \(relativePath)").joined(separator: " ")

        return "file \(filename) extension \(ext) relative_path \(relativePath) tokens \(tokens)"
    }

    private func tokenize(_ text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "([a-z0-9])([A-Z])", with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: "[^A-Za-z0-9]+", with: " ", options: .regularExpression)
            .lowercased()

        return normalized
            .split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    private func makeRecord(
        fileUrl: URL,
        chunkIndex: Int,
        content: String,
        embedding: [Double]
    ) -> FileChunkRecord {
        let hash = sha256Hex("\(fileUrl.path):\(chunkIndex):\(content)")
        return FileChunkRecord(
            filePath: fileUrl.path,
            chunkIndex: chunkIndex,
            content: content,
            contentHash: hash,
            embedding: embedding
        )
    }

    private func writeBatch(
        _ batch: [FileChunkRecord],
        client: SupabaseRestClient?,
        localWriter: LocalEmbeddingWriter?
    ) async throws {
        if let client {
            try await client.insertFileChunks(batch)
        }
        if let localWriter {
            try await localWriter.append(records: batch)
        }
    }

    private func sha256Hex(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
