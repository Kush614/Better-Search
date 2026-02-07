import Foundation

struct TextChunker {
    let maxCharacters: Int
    let overlap: Int

    func chunk(_ text: String) -> [String] {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }

        var chunks: [String] = []
        var start = cleaned.startIndex

        while start < cleaned.endIndex {
            let end = cleaned.index(start, offsetBy: maxCharacters, limitedBy: cleaned.endIndex) ?? cleaned.endIndex
            let chunk = String(cleaned[start..<end])
            chunks.append(chunk)

            if end == cleaned.endIndex { break }

            let overlapStart = cleaned.index(end, offsetBy: -overlap, limitedBy: cleaned.startIndex) ?? cleaned.startIndex
            start = overlapStart
        }

        return chunks
    }
}
