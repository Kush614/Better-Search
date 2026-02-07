import Foundation

struct SupabaseRestClient {
    let baseUrl: URL
    let anonKey: String

    init?(baseUrlString: String, anonKey: String) {
        let trimmed = baseUrlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else {
            return nil
        }
        let key = anonKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            return nil
        }
        self.baseUrl = url
        self.anonKey = key
    }

    func insertFileChunks(_ chunks: [FileChunkRecord]) async throws {
        guard !chunks.isEmpty else { return }
        let endpoint = baseUrl
            .appendingPathComponent("rest/v1/file_chunks")
            .appendingQueryItems([URLQueryItem(name: "on_conflict", value: "content_hash")])
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("return=minimal,resolution=merge-duplicates", forHTTPHeaderField: "Prefer")

        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(chunks)

        let (_, response) = try await URLSession.shared.data(for: request)
        try validate(response: response)
    }

    func search(embedding: [Double], matchCount: Int, matchThreshold: Double) async throws -> [SearchResult] {
        let endpoint = baseUrl.appendingPathComponent("rest/v1/rpc/match_file_chunks")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")

        let payload: [String: Any] = [
            "query_embedding": embedding,
            "match_count": matchCount,
            "match_threshold": matchThreshold
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response)

        let decoder = JSONDecoder()
        return try decoder.decode([SearchResult].self, from: data)
    }

    private func validate(response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "SupabaseRestClient", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid response."])
        }
        guard (200...299).contains(http.statusCode) else {
            throw NSError(domain: "SupabaseRestClient", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Supabase error: HTTP \(http.statusCode)"])
        }
    }
}

private extension URL {
    func appendingQueryItems(_ items: [URLQueryItem]) -> URL {
        guard var components = URLComponents(url: self, resolvingAgainstBaseURL: false) else { return self }
        var existing = components.queryItems ?? []
        existing.append(contentsOf: items)
        components.queryItems = existing
        return components.url ?? self
    }
}
