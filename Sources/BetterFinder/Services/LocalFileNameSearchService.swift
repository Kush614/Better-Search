import Foundation

struct LocalFileNameSearchService {
    func search(query: String, rootPath: String, limit: Int = 30) throws -> [SearchResult] {
        let normalizedRoot = (rootPath as NSString).expandingTildeInPath
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokens = tokenize(trimmed)

        guard !tokens.isEmpty else { return [] }

        let rootURL = URL(fileURLWithPath: normalizedRoot)
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isReadableKey]
        let enumerator = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )

        var ranked: [(path: String, isDirectory: Bool, score: Double)] = []
        var scanned = 0
        let maxScanned = 60_000

        while let url = enumerator?.nextObject() as? URL {
            scanned += 1
            if scanned > maxScanned { break }

            guard let values = try? url.resourceValues(forKeys: keys) else { continue }
            guard values.isReadable == true else { continue }

            let isDirectory = values.isDirectory == true
            let isFile = values.isRegularFile == true
            if !isDirectory && !isFile { continue }

            let pathLower = url.path.lowercased()
            let nameLower = url.lastPathComponent.lowercased()

            var score = 0.0
            for token in tokens {
                if nameLower.contains(token) {
                    score += 3.0
                } else if pathLower.contains(token) {
                    score += 1.2
                }
            }

            if score > 0 {
                if isDirectory {
                    score += 0.1
                }
                ranked.append((url.path, isDirectory, score))
            }
        }

        ranked.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.path.count < rhs.path.count
        }

        let maxScore = max(ranked.first?.score ?? 1.0, 1.0)

        return ranked.prefix(limit).map { item in
            let kind = item.isDirectory ? "Folder" : "File"
            let similarity = min(item.score / maxScore, 0.99)
            return SearchResult(
                id: UUID(),
                filePath: item.path,
                chunkIndex: 0,
                content: "\(kind) name/path match for your query.",
                similarity: similarity
            )
        }
    }

    private func tokenize(_ text: String) -> [String] {
        let cleaned = text
            .replacingOccurrences(of: #"\[\[(.*?)\]\]"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "[^A-Za-z0-9]+", with: " ", options: .regularExpression)
            .lowercased()

        return cleaned
            .split(separator: " ")
            .map(String.init)
            .filter { $0.count >= 2 }
    }
}
