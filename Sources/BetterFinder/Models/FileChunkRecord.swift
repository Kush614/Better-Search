import Foundation

struct FileChunkRecord: Encodable {
    let filePath: String
    let chunkIndex: Int
    let content: String
    let contentHash: String
    let embedding: [Double]

    enum CodingKeys: String, CodingKey {
        case filePath = "file_path"
        case chunkIndex = "chunk_index"
        case content
        case contentHash = "content_hash"
        case embedding
    }
}
