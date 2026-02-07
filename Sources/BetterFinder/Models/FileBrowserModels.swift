import Foundation

struct SidebarLocation: Identifiable, Hashable {
    let id: String
    let title: String
    let iconName: String
    let path: String

    init(title: String, iconName: String, path: String) {
        self.id = "\(title)|\(path)"
        self.title = title
        self.iconName = iconName
        self.path = path
    }
}

struct FileSystemEntry: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
    let isDirectory: Bool
    let sizeBytes: Int64?
    let modifiedAt: Date?

    init(name: String, path: String, isDirectory: Bool, sizeBytes: Int64?, modifiedAt: Date?) {
        self.id = path
        self.name = name
        self.path = path
        self.isDirectory = isDirectory
        self.sizeBytes = sizeBytes
        self.modifiedAt = modifiedAt
    }
}

enum FileSortOption: String, CaseIterable, Identifiable {
    case nameAscending = "name_asc"
    case nameDescending = "name_desc"
    case modifiedNewest = "modified_newest"
    case modifiedOldest = "modified_oldest"
    case sizeLargest = "size_largest"
    case sizeSmallest = "size_smallest"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nameAscending:
            return "Name A-Z"
        case .nameDescending:
            return "Name Z-A"
        case .modifiedNewest:
            return "Date Newest"
        case .modifiedOldest:
            return "Date Oldest"
        case .sizeLargest:
            return "Size Largest"
        case .sizeSmallest:
            return "Size Smallest"
        }
    }
}

enum FileViewMode: String, CaseIterable, Identifiable {
    case list
    case icon

    var id: String { rawValue }
}
