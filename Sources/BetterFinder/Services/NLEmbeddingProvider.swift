import Foundation
import NaturalLanguage

protocol EmbeddingProvider {
    func embed(_ text: String) throws -> [Double]
    var dimension: Int { get }
}

struct NLEmbeddingProvider: EmbeddingProvider {
    private let embedding: NLEmbedding

    init() {
        if let sentence = NLEmbedding.sentenceEmbedding(for: .english) {
            self.embedding = sentence
        } else if let word = NLEmbedding.wordEmbedding(for: .english) {
            self.embedding = word
        } else {
            fatalError("No NLEmbedding model available on this system.")
        }
    }

    var dimension: Int {
        embedding.dimension
    }

    func embed(_ text: String) throws -> [Double] {
        if let vector = embedding.vector(for: text) {
            return vector
        }
        throw NSError(domain: "NLEmbeddingProvider", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unable to embed text."])
    }
}
