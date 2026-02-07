import Foundation

struct SearchResult: Identifiable, Decodable {
    let id: UUID
    let filePath: String
    let chunkIndex: Int
    let content: String
    let similarity: Double

    enum CodingKeys: String, CodingKey {
        case id
        case filePath = "file_path"
        case chunkIndex = "chunk_index"
        case content
        case similarity
    }
}
