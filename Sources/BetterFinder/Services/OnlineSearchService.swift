import Foundation

struct OnlineSearchService {
    func search(query: String, limit: Int = 8) async throws -> [OnlineSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        guard var components = URLComponents(string: "https://api.duckduckgo.com/") else {
            return []
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "no_html", value: "1"),
            URLQueryItem(name: "skip_disambig", value: "1")
        ]

        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 12

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "OnlineSearchService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Online search request failed."])
        }

        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        var output: [OnlineSearchResult] = []

        if let abstractText = object["AbstractText"] as? String,
           !abstractText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let abstractURL = object["AbstractURL"] as? String ?? ""
            let heading = (object["Heading"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "DuckDuckGo"
            output.append(OnlineSearchResult(title: heading, snippet: abstractText, url: abstractURL))
        }

        if let related = object["RelatedTopics"] as? [[String: Any]] {
            for item in related {
                if let text = item["Text"] as? String {
                    let link = item["FirstURL"] as? String ?? ""
                    output.append(OnlineSearchResult(title: titleFromText(text), snippet: text, url: link))
                    continue
                }

                if let nested = item["Topics"] as? [[String: Any]] {
                    for sub in nested {
                        guard let text = sub["Text"] as? String else { continue }
                        let link = sub["FirstURL"] as? String ?? ""
                        output.append(OnlineSearchResult(title: titleFromText(text), snippet: text, url: link))
                    }
                }
            }
        }

        var seen: Set<String> = []
        let deduped = output.filter { result in
            let key = result.url.isEmpty ? result.title + result.snippet : result.url
            if seen.contains(key) { return false }
            seen.insert(key)
            return true
        }

        return Array(deduped.prefix(max(0, limit)))
    }

    private func titleFromText(_ text: String) -> String {
        if let range = text.range(of: " - ") {
            return String(text[..<range.lowerBound])
        }
        return text
    }
}
