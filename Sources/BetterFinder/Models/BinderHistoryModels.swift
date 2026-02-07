import Foundation

struct BinderSearchHistoryEntry: Codable, Identifiable {
    let id: UUID
    let createdAt: Date
    let query: String
    let normalizedQuery: String
    let contextPaths: [String]
    let topLocalFilePaths: [String]
    let topOnlineURLs: [String]
    let assistantPreview: String
}

struct BinderTaskHistoryEntry: Codable, Identifiable {
    let id: UUID
    let createdAt: Date
    let action: String
    let detail: String
}

struct BinderHistorySnapshot: Codable {
    var searches: [BinderSearchHistoryEntry]
    var tasks: [BinderTaskHistoryEntry]

    static let empty = BinderHistorySnapshot(searches: [], tasks: [])
}
