import Foundation

struct ClaudeService {
    let apiKey: String
    let model: String

    func answer(systemPrompt: String, userPrompt: String, maxTokens: Int = 900) async throws -> String {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw NSError(domain: "ClaudeService", code: 1, userInfo: [NSLocalizedDescriptionKey: "Claude API key is missing."])
        }

        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            throw NSError(domain: "ClaudeService", code: 2, userInfo: [NSLocalizedDescriptionKey: "Invalid Claude API endpoint."])
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(trimmedKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONEncoder().encode(
            ClaudeRequest(
                model: model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "claude-3-5-sonnet-latest" : model,
                maxTokens: max(256, min(maxTokens, 2048)),
                system: systemPrompt,
                messages: [
                    ClaudeRequest.Message(role: "user", content: userPrompt)
                ]
            )
        )

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "ClaudeService", code: 3, userInfo: [NSLocalizedDescriptionKey: "Invalid Claude response."])
        }

        guard (200...299).contains(http.statusCode) else {
            if let errorResponse = try? JSONDecoder().decode(ClaudeErrorEnvelope.self, from: data) {
                throw NSError(domain: "ClaudeService", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: errorResponse.error.message])
            }
            throw NSError(domain: "ClaudeService", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Claude request failed with HTTP \(http.statusCode)."])
        }

        let decoded = try JSONDecoder().decode(ClaudeResponse.self, from: data)
        let text = decoded.content
            .filter { $0.type == "text" }
            .compactMap { $0.text }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else {
            throw NSError(domain: "ClaudeService", code: 4, userInfo: [NSLocalizedDescriptionKey: "Claude returned an empty answer."])
        }
        return text
    }
}

private struct ClaudeRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let maxTokens: Int
    let system: String
    let messages: [Message]

    enum CodingKeys: String, CodingKey {
        case model
        case maxTokens = "max_tokens"
        case system
        case messages
    }
}

private struct ClaudeResponse: Decodable {
    struct ContentBlock: Decodable {
        let type: String
        let text: String?
    }

    let content: [ContentBlock]
}

private struct ClaudeErrorEnvelope: Decodable {
    struct ClaudeError: Decodable {
        let message: String
    }

    let error: ClaudeError
}
