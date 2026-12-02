import SwiftUI
import UniformTypeIdentifiers

struct KnowledgeBaseView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @ObservedObject var kbVM: KnowledgeBaseViewModel
    @State private var showFileImporter = false

    var body: some View {
        List {
            // Section 1: Upload PDF to pgvector
            Section("Ingest PDF to pgvector") {
                Button {
                    showFileImporter = true
                } label: {
                    HStack {
                        Image(systemName: "doc.badge.plus")
                            .font(.title3)
                        Text(kbVM.isUploading ? "Chunking & Embedding PDF..." : "Upload PDF Document")
                            .bold()
                        Spacer()
                        if kbVM.isUploading {
                            ProgressView()
                        }
                    }
                }
                .disabled(kbVM.isUploading)

                if let status = kbVM.statusBanner {
                    Label(status, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }

                if let error = kbVM.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            // Section 2: Live Debounced Semantic Vector Search (>= 3 chars)
            Section {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)

                    TextField("Search by concept or question (3+ chars)...", text: $kbVM.searchQuery)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if kbVM.isSearching {
                        ProgressView()
                            .controlSize(.small)
                    } else if !kbVM.searchQuery.isEmpty {
                        Button {
                            kbVM.clearSearch()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .task(id: kbVM.searchQuery) {
                    let trimmed = kbVM.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard trimmed.count >= 3 else {
                        kbVM.searchResults = []
                        kbVM.hasSearched = false
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(450))
                    guard !Task.isCancelled, let token = authVM.authToken else { return }
                    await kbVM.runSemanticSearch(token: token)
                }

                if kbVM.hasSearched && kbVM.searchResults.isEmpty && !kbVM.isSearching {
                    Text("No matching passages found above 62% semantic relevance.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ForEach(kbVM.searchResults) { match in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("\(match.filename) • Page \(match.page_number)", systemImage: "doc.text.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.blue)
                            Spacer()
                            Text(String(format: "%.0f%% match", match.similarity_score * 100))
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.15))
                                .foregroundStyle(.green)
                                .clipShape(Capsule())
                        }

                        Text(match.content)
                            .font(.caption)
                            .foregroundStyle(.primary)
                            .lineLimit(4)
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Semantic Search (AI Meaning Match)")
            } footer: {
                Text("Finds passages by conceptual meaning using 768-dim vector embeddings—not exact keyword matching. Try asking a full phrase or concept.")
            }

            // Section 3: Indexed Documents in PostgreSQL
            Section("Indexed Knowledge Base (\(kbVM.documents.count))") {
                if kbVM.documents.isEmpty {
                    Text("No PDFs indexed yet. Tap Upload PDF Document above.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(kbVM.documents) { doc in
                        HStack {
                            Image(systemName: "doc.richtext")
                                .foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(doc.filename)
                                    .font(.subheadline.bold())
                                Text("\(doc.chunk_count) vector chunks")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Knowledge Base")
        .refreshable {
            if let token = authVM.authToken {
                await kbVM.loadDocuments(token: token)
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            guard let token = authVM.authToken else { return }
            if case .success(let urls) = result, let pickedURL = urls.first {
                Task {
                    await kbVM.uploadPDF(url: pickedURL, token: token)
                }
            }
        }
    }
}
