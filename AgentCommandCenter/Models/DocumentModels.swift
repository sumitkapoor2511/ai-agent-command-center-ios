import Foundation

struct DocumentUploadResponse: Decodable {
    let filename: String
    let pages_processed: Int
    let chunks_indexed: Int
    let message: String
}

struct DocumentSummary: Identifiable, Decodable {
    var id: String { filename }
    let filename: String
    let chunk_count: Int
    let uploaded_at: String
}

struct DocumentSearchResult: Identifiable, Decodable {
    var id: String { "\(filename)-\(page_number)-\(chunk_index)" }
    let filename: String
    let page_number: Int
    let chunk_index: Int
    let similarity_score: Double
    let content: String
}
