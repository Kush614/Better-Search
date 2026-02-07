import Foundation

enum IndexingMode: String, CaseIterable, Identifiable {
    case fileNamesOnly = "file_names_only"
    case fileContents = "file_contents"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fileNamesOnly:
            return "File Names"
        case .fileContents:
            return "File Contents"
        }
    }

    var description: String {
        switch self {
        case .fileNamesOnly:
            return "Fastest. Embeds filename + path context only. Best for quick semantic file lookup."
        case .fileContents:
            return "Richer search. Embeds file text content with filename context. Slower but deeper results."
        }
    }
}
