import Foundation
import Combine

@MainActor
final class KnowledgeBaseViewModel: ObservableObject {
    @Published var documents: [DocumentSummary] = []
    @Published var searchResults: [DocumentSearchResult] = []
    @Published var searchQuery: String = ""
    @Published var isUploading: Bool = false
    @Published var isSearching: Bool = false
    @Published var hasSearched: Bool = false
    @Published var statusBanner: String? = nil
    @Published var errorMessage: String? = nil

    func loadDocuments(token: String) async {
        do {
            documents = try await APIService.shared.fetchDocuments(token: token)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func uploadPDF(url: URL, token: String) async {
        isUploading = true
        errorMessage = nil
        statusBanner = nil
        defer { isUploading = false }

        do {
            let res = try await APIService.shared.uploadDocument(fileURL: url, token: token)
            statusBanner = "Indexed \(res.chunks_indexed) chunks (\(res.pages_processed) pages) from \(res.filename)"
            await loadDocuments(token: token)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearSearch() {
        searchQuery = ""
        searchResults = []
        hasSearched = false
        errorMessage = nil
    }

    func runSemanticSearch(token: String) async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else {
            searchResults = []
            hasSearched = false
            return
        }

        isSearching = true
        errorMessage = nil
        defer { isSearching = false }

        do {
            let rawResults = try await APIService.shared.searchDocuments(query: trimmed, topK: 3, token: token)
            // Keep only meaningful semantic matches and clear stale results when nothing matches
            searchResults = rawResults.filter { $0.similarity_score >= 0.62 }
            hasSearched = true
        } catch is CancellationError {
            // User kept typing; ignore cancelled debounced task
        } catch {
            searchResults = []
            hasSearched = true
            errorMessage = error.localizedDescription
        }
    }
}
