import Foundation

struct OnlineSearchResult: Identifiable, Hashable {
    let id: String
    let title: String
    let snippet: String
    let url: String

    init(title: String, snippet: String, url: String) {
        self.id = url.isEmpty ? "\(title)|\(snippet)" : url
        self.title = title
        self.snippet = snippet
        self.url = url
    }
}
