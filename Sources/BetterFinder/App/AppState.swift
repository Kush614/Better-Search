import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var supabaseUrl: String
    @Published var supabaseAnonKey: String
    @Published var anthropicApiKey: String
    @Published var claudeModel: String
    @Published var useClaudeAnswers: Bool
    @Published var rootFolderPath: String
    @Published var saveEmbeddingsLocally: Bool
    @Published var localEmbeddingOutputPath: String
    @Published var indexingMode: IndexingMode
    @Published var includeOnlineResults: Bool
    @Published var fileSortOption: FileSortOption
    @Published var fileViewMode: FileViewMode

    @Published var statusMessage: String = "Idle"
    @Published var progress: Double = 0
    @Published var isIndexing: Bool = false
    @Published var isSearching: Bool = false

    @Published var searchQuery: String = ""
    @Published var results: [SearchResult] = []
    @Published var onlineResults: [OnlineSearchResult] = []
    @Published var assistantSummary: String = ""
    @Published var assistantSource: String = ""
    @Published var hasSearched: Bool = false
    @Published var contextPaths: [String] = []

    @Published var sidebarFavorites: [SidebarLocation] = []
    @Published var sidebarLocations: [SidebarLocation] = []
    @Published var currentDirectoryPath: String
    @Published var currentDirectoryEntries: [FileSystemEntry] = []
    @Published var selectedEntryPath: String = ""
    @Published var selectedFilePath: String = ""
    @Published var selectedFilePreview: String = "Pick a file from the left panel to preview its contents."

    private let defaults = UserDefaults.standard
    private let historyStore = BinderHistoryStore()
    private var contextFileSnippets: [String: String] = [:]

    init() {
        self.supabaseUrl = defaults.string(forKey: "supabaseUrl")
            ?? ProcessInfo.processInfo.environment["BINDER_SUPABASE_URL"]
            ?? ""
        self.supabaseAnonKey = defaults.string(forKey: "supabaseAnonKey")
            ?? ProcessInfo.processInfo.environment["BINDER_SUPABASE_ANON_KEY"]
            ?? ""
        self.anthropicApiKey = defaults.string(forKey: "anthropicApiKey")
            ?? ProcessInfo.processInfo.environment["BINDER_ANTHROPIC_API_KEY"]
            ?? ""
        self.claudeModel = defaults.string(forKey: "claudeModel")
            ?? ProcessInfo.processInfo.environment["BINDER_CLAUDE_MODEL"]
            ?? "claude-3-5-sonnet-latest"
        self.useClaudeAnswers = true
        self.rootFolderPath = defaults.string(forKey: "rootFolderPath") ?? ""
        self.saveEmbeddingsLocally = defaults.bool(forKey: "saveEmbeddingsLocally")
        self.localEmbeddingOutputPath = defaults.string(forKey: "localEmbeddingOutputPath") ?? AppState.defaultLocalEmbeddingPath()
        self.indexingMode = IndexingMode(rawValue: defaults.string(forKey: "indexingMode") ?? "") ?? .fileNamesOnly
        self.fileSortOption = FileSortOption(rawValue: defaults.string(forKey: "fileSortOption") ?? "") ?? .nameAscending
        self.fileViewMode = FileViewMode(rawValue: defaults.string(forKey: "fileViewMode") ?? "") ?? .list
        if defaults.object(forKey: "includeOnlineResults") == nil {
            self.includeOnlineResults = true
        } else {
            self.includeOnlineResults = defaults.bool(forKey: "includeOnlineResults")
        }
        self.currentDirectoryPath = NSHomeDirectory()

        let persistedPath = defaults.string(forKey: "currentDirectoryPath") ?? ""
        let normalizedPersisted = (persistedPath as NSString).expandingTildeInPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !normalizedPersisted.isEmpty {
            self.currentDirectoryPath = normalizedPersisted
        } else {
            let normalizedRoot = (self.rootFolderPath as NSString).expandingTildeInPath.trimmingCharacters(in: .whitespacesAndNewlines)
            self.currentDirectoryPath = normalizedRoot.isEmpty ? NSHomeDirectory() : normalizedRoot
        }

        rebuildSidebarItems()
        refreshFileViewer()
    }

    var supabaseClient: SupabaseRestClient? {
        SupabaseRestClient(baseUrlString: supabaseUrl, anonKey: supabaseAnonKey)
    }

    func persistSettings() {
        defaults.set(supabaseUrl, forKey: "supabaseUrl")
        defaults.set(supabaseAnonKey, forKey: "supabaseAnonKey")
        defaults.set(anthropicApiKey, forKey: "anthropicApiKey")
        defaults.set(claudeModel, forKey: "claudeModel")
        defaults.set(useClaudeAnswers, forKey: "useClaudeAnswers")
        defaults.set(rootFolderPath, forKey: "rootFolderPath")
        defaults.set(saveEmbeddingsLocally, forKey: "saveEmbeddingsLocally")
        defaults.set(localEmbeddingOutputPath, forKey: "localEmbeddingOutputPath")
        defaults.set(indexingMode.rawValue, forKey: "indexingMode")
        defaults.set(includeOnlineResults, forKey: "includeOnlineResults")
        defaults.set(fileSortOption.rawValue, forKey: "fileSortOption")
        defaults.set(fileViewMode.rawValue, forKey: "fileViewMode")
        defaults.set(currentDirectoryPath, forKey: "currentDirectoryPath")
    }

    func setFileSortOption(_ option: FileSortOption) {
        fileSortOption = option
        currentDirectoryEntries = AppState.sortEntries(currentDirectoryEntries, by: option)
        persistSettings()
    }

    func setFileViewMode(_ mode: FileViewMode) {
        fileViewMode = mode
        persistSettings()
    }

    func rootFolderDidChange() {
        rebuildSidebarItems()
        let normalizedRoot = (rootFolderPath as NSString).expandingTildeInPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalizedRoot.isEmpty {
            refreshFileViewer()
        } else {
            loadDirectory(path: normalizedRoot)
        }
    }

    func refreshFileViewer() {
        rebuildSidebarItems()

        let current = (currentDirectoryPath as NSString).expandingTildeInPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !current.isEmpty {
            loadDirectory(path: current)
            return
        }

        let root = (rootFolderPath as NSString).expandingTildeInPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !root.isEmpty {
            loadDirectory(path: root)
            return
        }

        loadDirectory(path: NSHomeDirectory())
    }

    func navigateToSidebar(_ item: SidebarLocation) {
        loadDirectory(path: item.path)
        recordTask("navigate_sidebar", detail: item.path)
    }

    func goUpDirectory() {
        let currentURL = URL(fileURLWithPath: currentDirectoryPath)
        let parent = currentURL.deletingLastPathComponent().path
        guard parent != currentDirectoryPath else { return }
        loadDirectory(path: parent)
        recordTask("navigate_up", detail: parent)
    }

    func loadDirectory(path: String) {
        let normalized = (path as NSString).expandingTildeInPath
        let sortOption = fileSortOption

        Task.detached(priority: .utility) { [weak self] in
            do {
                var isDirectory: ObjCBool = false
                guard FileManager.default.fileExists(atPath: normalized, isDirectory: &isDirectory), isDirectory.boolValue else {
                    throw NSError(
                        domain: "BetterFinder.Browser",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "Path is not a readable directory."]
                    )
                }

                let keys: Set<URLResourceKey> = [
                    .isDirectoryKey,
                    .fileSizeKey,
                    .contentModificationDateKey,
                    .isReadableKey,
                    .isHiddenKey
                ]

                let urls = try FileManager.default.contentsOfDirectory(
                    at: URL(fileURLWithPath: normalized),
                    includingPropertiesForKeys: Array(keys),
                    options: [.skipsPackageDescendants, .skipsHiddenFiles]
                )

                let entries = urls.compactMap { url -> FileSystemEntry? in
                    guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
                    guard values.isReadable == true else { return nil }
                    return FileSystemEntry(
                        name: url.lastPathComponent,
                        path: url.path,
                        isDirectory: values.isDirectory == true,
                        sizeBytes: Int64(values.fileSize ?? 0),
                        modifiedAt: values.contentModificationDate
                    )
                }
                let sortedEntries = AppState.sortEntries(entries, by: sortOption)

                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.currentDirectoryPath = normalized
                    self.currentDirectoryEntries = sortedEntries
                    self.selectedEntryPath = ""
                    self.selectedFilePath = ""
                    self.selectedFilePreview = "Select a file to preview its contents."
                    self.persistSettings()
                    self.recordTask("open_folder", detail: normalized)
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.currentDirectoryEntries = []
                    self?.selectedEntryPath = ""
                    self?.selectedFilePath = ""
                    self?.selectedFilePreview = "Unable to read directory: \(error.localizedDescription)"
                }
            }
        }
    }

    func selectEntry(_ entry: FileSystemEntry) {
        selectedEntryPath = entry.path
        if entry.isDirectory {
            selectedFilePath = ""
            selectedFilePreview = "Double-click this folder row (or click arrow) to open it."
        } else {
            loadPreview(for: entry.path)
        }
    }

    func openEntry(_ entry: FileSystemEntry) {
        if entry.isDirectory {
            loadDirectory(path: entry.path)
        } else {
            loadPreview(for: entry.path)
        }
    }

    func loadPreview(for path: String) {
        selectedFilePath = path
        selectedFilePreview = "Loading preview..."
        recordTask("preview_file", detail: path)

        Task.detached(priority: .utility) { [weak self] in
            let preview = AppState.readPreview(from: path)
            await MainActor.run { [weak self] in
                guard let self else { return }
                guard self.selectedFilePath == path else { return }
                self.selectedFilePreview = preview
            }
        }
    }

    func addContextPath(_ path: String) {
        let normalized = (path as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: normalized) else { return }
        contextPaths.removeAll { $0 == normalized }
        contextPaths.insert(normalized, at: 0)
        if contextPaths.count > 8 {
            contextPaths = Array(contextPaths.prefix(8))
        }

        Task.detached(priority: .utility) { [weak self] in
            let snippet = AppState.contextSnippet(from: normalized)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.contextFileSnippets[normalized] = snippet
                self.statusMessage = "Loaded context from \((normalized as NSString).lastPathComponent)."
                self.recordTask("attach_context", detail: normalized)
            }
        }
    }

    func addContextPathWithMention(_ path: String) {
        let normalized = (path as NSString).expandingTildeInPath
        addContextPath(normalized)
        appendMentionToken(for: normalized)
    }

    func removeContextPath(_ path: String) {
        contextPaths.removeAll { $0 == path }
        contextFileSnippets.removeValue(forKey: path)
    }

    func clearContextPaths() {
        contextPaths = []
        contextFileSnippets = [:]
    }

    func prepareFixPrompt(for path: String) {
        let normalized = (path as NSString).expandingTildeInPath
        addContextPathWithMention(normalized)
        let token = mentionToken(for: normalized)
        searchQuery = "Fix \(token) so it works."
    }

    func prepareExplainPrompt(for path: String) {
        let normalized = (path as NSString).expandingTildeInPath
        addContextPathWithMention(normalized)
        let token = mentionToken(for: normalized)
        searchQuery = "Help me understand \(token)."
    }

    func searchFixPrompt(for path: String) {
        prepareFixPrompt(for: path)
        search()
    }

    func searchWithPathContext(_ path: String) {
        let normalized = (path as NSString).expandingTildeInPath
        addContextPathWithMention(normalized)
        let token = mentionToken(for: normalized)
        searchQuery = "Find issues and relevant guidance for \(token)."
        search()
    }

    func indexFiles() {
        let client = supabaseClient
        let normalizedRootPath = (rootFolderPath as NSString).expandingTildeInPath
        let normalizedLocalOutput = (localEmbeddingOutputPath as NSString).expandingTildeInPath

        guard !normalizedRootPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            statusMessage = "Pick a root folder first."
            return
        }

        if client == nil && !saveEmbeddingsLocally {
            statusMessage = "Add Supabase settings or enable local embedding export."
            return
        }

        if saveEmbeddingsLocally && normalizedLocalOutput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            statusMessage = "Choose a local embeddings file path."
            return
        }

        persistSettings()
        isIndexing = true
        statusMessage = "Scanning files (\(indexingMode.title.lowercased()))..."
        progress = 0
        recordTask("index_start", detail: normalizedRootPath)

        let saveLocal = saveEmbeddingsLocally
        let mode = indexingMode
        Task.detached(priority: .userInitiated) { [weak self, client] in
            let indexer = Indexer(
                fileScanner: FileScanner(),
                chunker: TextChunker(maxCharacters: 1200, overlap: 200),
                embedder: NLEmbeddingProvider()
            )

            do {
                let localWriter = saveLocal
                    ? try LocalEmbeddingWriter(fileURL: URL(fileURLWithPath: normalizedLocalOutput))
                    : nil

                let rootUrl = URL(fileURLWithPath: normalizedRootPath)
                let files = try indexer.listEligibleFiles(in: rootUrl, mode: mode)
                let totalFiles = files.count

                var processedFiles = 0
                try await indexer.index(
                    files: files,
                    rootUrl: rootUrl,
                    mode: mode,
                    client: client,
                    localWriter: localWriter
                ) { _, indexedChunks in
                    processedFiles += 1
                    let pct = totalFiles > 0 ? Double(processedFiles) / Double(totalFiles) : 1
                    Task { @MainActor [weak self] in
                        self?.progress = pct
                        self?.statusMessage = "Indexed \(processedFiles)/\(totalFiles) files, \(indexedChunks) chunks."
                    }
                }

                let destination: String
                if client != nil && saveLocal {
                    destination = "cloud and local"
                } else if client != nil {
                    destination = "cloud"
                } else {
                    destination = "local"
                }

                await MainActor.run { [weak self] in
                    self?.statusMessage = "Indexing complete to \(destination) (\(mode.title.lowercased()))."
                    self?.progress = 1
                    self?.refreshFileViewer()
                    self?.recordTask("index_complete", detail: "\(normalizedRootPath) -> \(destination)")
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.statusMessage = "Indexing failed: \(error.localizedDescription)"
                    self?.recordTask("index_failed", detail: error.localizedDescription)
                }
            }

            await MainActor.run { [weak self] in
                self?.isIndexing = false
            }
        }
    }

    func search() {
        normalizeFileURLMentionsInQuery()

        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            statusMessage = "Enter a query to search."
            return
        }

        let client = supabaseClient
        if client == nil && !includeOnlineResults {
            statusMessage = "Search needs Supabase or Online Results enabled."
            return
        }

        hasSearched = true
        isSearching = true
        statusMessage = "Searching..."
        results = []
        onlineResults = []
        assistantSummary = ""
        assistantSource = ""
        persistSettings()

        let normalizedQuery = replaceMentionTokens(in: query)
        let localQuery = buildSearchQuery(baseQuery: normalizedQuery, includePreview: true)
        let webQuery = buildSearchQuery(baseQuery: normalizedQuery, includePreview: false)
        let onlineEnabled = includeOnlineResults
        let rootForFileSearch = searchRootPath()
        let contextPathsSnapshot = contextPaths
        let selectedFilePreviewSnapshot = selectedFilePreview
        let claudeKey = anthropicApiKey
        let claudeModelSnapshot = claudeModel
        let historyStore = self.historyStore
        recordTask("search_query", detail: normalizedQuery)

        Task.detached(priority: .userInitiated) { [weak self, client, historyStore] in
            var vectorMatches: [SearchResult] = []
            var filenameMatches: [SearchResult] = []
            var webMatches: [OnlineSearchResult] = []
            var vectorError: String?
            var filenameError: String?
            var webError: String?
            var claudeError: String?
            var claudeAnswer: String?

            if let client {
                do {
                    let embedder = NLEmbeddingProvider()
                    let queryEmbedding = try embedder.embed(localQuery)
                    vectorMatches = try await client.search(
                        embedding: queryEmbedding,
                        matchCount: 25,
                        matchThreshold: 0.2
                    )
                } catch {
                    vectorError = error.localizedDescription
                }
            }

            do {
                filenameMatches = try LocalFileNameSearchService().search(
                    query: normalizedQuery,
                    rootPath: rootForFileSearch,
                    limit: 30
                )
            } catch {
                filenameError = error.localizedDescription
            }

            if onlineEnabled {
                do {
                    webMatches = try await OnlineSearchService().search(query: webQuery, limit: 8)
                } catch {
                    webError = error.localizedDescription
                }
            }

            let historySnapshot = await historyStore.recentSnapshot(searchLimit: 50, taskLimit: 120)

            var mergedLocal = vectorMatches
            for match in filenameMatches where !mergedLocal.contains(where: { $0.filePath == match.filePath }) {
                mergedLocal.append(match)
            }
            mergedLocal.sort { $0.similarity > $1.similarity }

            let trimmedKey = claudeKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedKey.isEmpty {
                claudeError = "Claude API key is missing in Settings."
            } else {
                let prompt = AppState.buildClaudePrompt(
                    query: normalizedQuery,
                    localResults: mergedLocal,
                    onlineResults: webMatches,
                    contextPaths: contextPathsSnapshot,
                    selectedPreview: selectedFilePreviewSnapshot,
                    history: historySnapshot
                )
                do {
                    claudeAnswer = try await ClaudeService(apiKey: trimmedKey, model: claudeModelSnapshot).answer(
                        systemPrompt: AppState.claudeSystemPrompt(),
                        userPrompt: prompt
                    )
                } catch {
                    claudeError = error.localizedDescription
                }
            }

            let localSnapshot = mergedLocal
            let webSnapshot = webMatches
            let vectorErrorSnapshot = vectorError
            let filenameErrorSnapshot = filenameError
            let webErrorSnapshot = webError
            let claudeErrorSnapshot = claudeError
            let claudeAnswerSnapshot = claudeAnswer
            let vectorCountSnapshot = vectorMatches.count
            let filenameCountSnapshot = filenameMatches.count

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.results = localSnapshot
                self.onlineResults = webSnapshot
                if let claudeAnswerSnapshot, !claudeAnswerSnapshot.isEmpty {
                    self.assistantSummary = claudeAnswerSnapshot
                    self.assistantSource = "Claude"
                } else {
                    self.assistantSummary = "Claude could not produce an answer. Open Settings and verify your Anthropic key."
                    self.assistantSource = "Claude"
                }

                if localSnapshot.isEmpty && webSnapshot.isEmpty {
                    if vectorErrorSnapshot != nil || filenameErrorSnapshot != nil || webErrorSnapshot != nil || claudeErrorSnapshot != nil {
                        self.statusMessage = "Search completed with errors."
                    } else {
                        self.statusMessage = "No matches found."
                    }
                } else {
                    self.statusMessage = "Found \(localSnapshot.count) local (\(vectorCountSnapshot) semantic + \(filenameCountSnapshot) filename) and \(webSnapshot.count) online results."
                }

                if let vectorErrorSnapshot {
                    self.statusMessage += " Semantic: \(vectorErrorSnapshot)"
                }
                if let filenameErrorSnapshot {
                    self.statusMessage += " Filename: \(filenameErrorSnapshot)"
                }
                if let webErrorSnapshot {
                    self.statusMessage += " Online: \(webErrorSnapshot)"
                }
                if let claudeErrorSnapshot {
                    self.statusMessage += " Claude: \(String(claudeErrorSnapshot.prefix(140)))"
                }

                self.recordSearchHistory(
                    query: query,
                    normalizedQuery: normalizedQuery,
                    localResults: localSnapshot,
                    onlineResults: webSnapshot,
                    assistantText: self.assistantSummary
                )
                self.recordTask(
                    "search_complete",
                    detail: "query=\(normalizedQuery) local=\(localSnapshot.count) web=\(webSnapshot.count) assistant=\(self.assistantSource)"
                )
                self.isSearching = false
            }
        }
    }

    private func buildSearchQuery(baseQuery: String, includePreview: Bool) -> String {
        let contexts = contextPaths.prefix(5).map { path in
            URL(fileURLWithPath: path).lastPathComponent
        }

        if contexts.isEmpty {
            return baseQuery
        }

        var built = "\(baseQuery) context files: \(contexts.joined(separator: ", "))"

        if includePreview {
            let contextDetails = contextPaths.prefix(3).compactMap { path -> String? in
                guard let snippet = contextFileSnippets[path] else { return nil }
                guard !snippet.isEmpty else { return nil }
                return "\((path as NSString).lastPathComponent): \(snippet)"
            }

            if !contextDetails.isEmpty {
                built += " file excerpts: \(contextDetails.joined(separator: " | "))"
            } else if contextPaths.contains(selectedFilePath),
                      !selectedFilePreview.hasPrefix("Loading"),
                      !selectedFilePreview.hasPrefix("No text preview"),
                      !selectedFilePreview.hasPrefix("Preview not available") {
                built += " preview: \(selectedFilePreview.prefix(450))"
            }
        }

        return String(built.prefix(2800))
    }

    private func mentionToken(for path: String) -> String {
        "[[\((path as NSString).lastPathComponent)]]"
    }

    private func appendMentionToken(for path: String) {
        let token = mentionToken(for: path)
        if searchQuery.contains(token) { return }

        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            searchQuery = token
        } else {
            searchQuery += " \(token)"
        }
    }

    private func replaceMentionTokens(in input: String) -> String {
        input.replacingOccurrences(
            of: #"\[\[(.*?)\]\]"#,
            with: "$1",
            options: .regularExpression
        )
    }

    func normalizeFileURLMentionsInQuery() {
        let rewritten = AppState.rewriteFileURLMentions(in: searchQuery)
        guard rewritten.query != searchQuery || !rewritten.paths.isEmpty else { return }

        searchQuery = rewritten.query
        for path in rewritten.paths {
            addContextPath(path)
        }
    }

    nonisolated private static func rewriteFileURLMentions(in input: String) -> (query: String, paths: [String]) {
        guard !input.isEmpty else { return (input, []) }
        let pattern = #"file://[^\s]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return (input, [])
        }

        var output = input
        var paths: [String] = []
        let nsInput = input as NSString
        let matches = regex.matches(in: input, options: [], range: NSRange(location: 0, length: nsInput.length))

        for match in matches.reversed() {
            guard match.range.location != NSNotFound else { continue }
            let raw = nsInput.substring(with: match.range)
            guard let url = URL(string: raw), url.isFileURL else { continue }
            let decodedPath = url.path.removingPercentEncoding ?? url.path
            let normalized = (decodedPath as NSString).expandingTildeInPath
            guard !normalized.isEmpty else { continue }

            let token = "[[\((normalized as NSString).lastPathComponent)]]"
            if let swiftRange = Range(match.range, in: output) {
                output.replaceSubrange(swiftRange, with: token)
                paths.append(normalized)
            }
        }

        output = output.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        let uniquePaths = Array(Set(paths))
        return (output.trimmingCharacters(in: .whitespacesAndNewlines), uniquePaths)
    }

    private func buildAssistantSummary(query: String, local: [SearchResult], web: [OnlineSearchResult]) -> String {
        var lines: [String] = []
        lines.append("Goal: \(query)")

        if !contextPaths.isEmpty {
            let names = contextPaths.prefix(4).map { URL(fileURLWithPath: $0).lastPathComponent }
            lines.append("Context: \(names.joined(separator: ", "))")
        }

        if let firstLocal = local.first {
            lines.append("Local clue: \((firstLocal.content).prefix(220))")
        }

        if let firstWeb = web.first {
            lines.append("Web clue: \((firstWeb.snippet).prefix(220))")
        }

        if local.isEmpty && web.isEmpty {
            lines.append("Suggestion: broaden query terms or add more file context.")
        } else {
            lines.append("Next step: validate the top clue directly in the referenced file.")
        }

        return lines.joined(separator: "\n")
    }

    private func recordSearchHistory(
        query: String,
        normalizedQuery: String,
        localResults: [SearchResult],
        onlineResults: [OnlineSearchResult],
        assistantText: String
    ) {
        let entry = BinderSearchHistoryEntry(
            id: UUID(),
            createdAt: Date(),
            query: query,
            normalizedQuery: normalizedQuery,
            contextPaths: Array(contextPaths.prefix(8)),
            topLocalFilePaths: Array(localResults.prefix(8).map { $0.filePath }),
            topOnlineURLs: Array(onlineResults.prefix(8).map { $0.url }),
            assistantPreview: String(assistantText.prefix(800))
        )
        let store = historyStore
        Task.detached(priority: .utility) {
            await store.appendSearch(entry)
        }
    }

    private func recordTask(_ action: String, detail: String) {
        let entry = BinderTaskHistoryEntry(
            id: UUID(),
            createdAt: Date(),
            action: action,
            detail: String(detail.prefix(600))
        )
        let store = historyStore
        Task.detached(priority: .utility) {
            await store.appendTask(entry)
        }
    }

    nonisolated private static func claudeSystemPrompt() -> String {
        """
        You are Binder, a desktop assistant for local files + web search.
        Prioritize factual, practical answers.
        Use provided history to resolve time-based questions (for example "last Thursday").
        If evidence is missing, say what is missing and offer the best next step.
        Keep answers concise and include concrete file paths when available.
        """
    }

    nonisolated private static func buildClaudePrompt(
        query: String,
        localResults: [SearchResult],
        onlineResults: [OnlineSearchResult],
        contextPaths: [String],
        selectedPreview: String,
        history: BinderHistorySnapshot
    ) -> String {
        var sections: [String] = []
        sections.append("User question:\n\(query)")

        if !contextPaths.isEmpty {
            let contextList = contextPaths.prefix(8).joined(separator: "\n")
            sections.append("Attached context paths:\n\(contextList)")
        }

        if !selectedPreview.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !selectedPreview.hasPrefix("Select a file") &&
            !selectedPreview.hasPrefix("No file selected") {
            sections.append("Selected file preview excerpt:\n\(String(selectedPreview.prefix(1800)))")
        }

        if !localResults.isEmpty {
            let localLines = localResults.prefix(12).map { result in
                let body = result.content.replacingOccurrences(of: "\n", with: " ")
                return "- path: \(result.filePath)\n  similarity: \(String(format: "%.3f", result.similarity))\n  clue: \(String(body.prefix(220)))"
            }
            sections.append("Current local search hits:\n\(localLines.joined(separator: "\n"))")
        } else {
            sections.append("Current local search hits:\n- none")
        }

        if !onlineResults.isEmpty {
            let onlineLines = onlineResults.prefix(8).map { result in
                let snippet = result.snippet.replacingOccurrences(of: "\n", with: " ")
                return "- \(result.title)\n  url: \(result.url)\n  snippet: \(String(snippet.prefix(200)))"
            }
            sections.append("Current online hits:\n\(onlineLines.joined(separator: "\n"))")
        } else {
            sections.append("Current online hits:\n- none")
        }

        let historySearchLines = history.searches.prefix(20).map { item in
            "- \(iso8601String(item.createdAt)) | query: \(item.query)\n  local: \(item.topLocalFilePaths.prefix(4).joined(separator: ", "))"
        }
        if !historySearchLines.isEmpty {
            sections.append("Recent search history:\n\(historySearchLines.joined(separator: "\n"))")
        }

        let historyTaskLines = history.tasks.prefix(30).map { item in
            "- \(iso8601String(item.createdAt)) | \(item.action): \(item.detail)"
        }
        if !historyTaskLines.isEmpty {
            sections.append("Recent computer task history:\n\(historyTaskLines.joined(separator: "\n"))")
        }

        sections.append("Response requirements:\n- Answer the question directly.\n- If referencing a prior search/event, include the date.\n- Include actionable next steps if uncertain.")
        return sections.joined(separator: "\n\n")
    }

    private func rebuildSidebarItems() {
        let home = NSHomeDirectory()

        var favorites: [SidebarLocation] = []
        var locations: [SidebarLocation] = []

        addSidebarItem(to: &favorites, title: "Home", iconName: "house.fill", path: home)
        addSidebarItem(to: &favorites, title: "Desktop", iconName: "desktopcomputer", path: home + "/Desktop")
        addSidebarItem(to: &favorites, title: "Documents", iconName: "doc", path: home + "/Documents")
        addSidebarItem(to: &favorites, title: "Downloads", iconName: "arrow.down.circle", path: home + "/Downloads")
        addSidebarItem(to: &favorites, title: "Applications", iconName: "app.dashed", path: "/Applications")

        let normalizedRoot = (rootFolderPath as NSString).expandingTildeInPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !normalizedRoot.isEmpty {
            addSidebarItem(to: &locations, title: "Root Folder", iconName: "externaldrive", path: normalizedRoot)
        }

        addSidebarItem(to: &locations, title: "Macintosh HD", iconName: "internaldrive", path: "/")

        sidebarFavorites = favorites
        sidebarLocations = locations
    }

    private func addSidebarItem(to items: inout [SidebarLocation], title: String, iconName: String, path: String) {
        guard FileManager.default.fileExists(atPath: path) else { return }
        items.append(SidebarLocation(title: title, iconName: iconName, path: path))
    }

    private func searchRootPath() -> String {
        let root = (rootFolderPath as NSString).expandingTildeInPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !root.isEmpty {
            return root
        }

        let current = (currentDirectoryPath as NSString).expandingTildeInPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !current.isEmpty {
            return current
        }

        return NSHomeDirectory()
    }

    nonisolated private static func sortEntries(_ entries: [FileSystemEntry], by option: FileSortOption) -> [FileSystemEntry] {
        entries.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory
            }

            switch option {
            case .nameAscending:
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            case .nameDescending:
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedDescending
            case .modifiedNewest:
                return (lhs.modifiedAt ?? .distantPast) > (rhs.modifiedAt ?? .distantPast)
            case .modifiedOldest:
                return (lhs.modifiedAt ?? .distantFuture) < (rhs.modifiedAt ?? .distantFuture)
            case .sizeLargest:
                return (lhs.sizeBytes ?? -1) > (rhs.sizeBytes ?? -1)
            case .sizeSmallest:
                return (lhs.sizeBytes ?? .max) < (rhs.sizeBytes ?? .max)
            }
        }
    }

    nonisolated private static func contextSnippet(from path: String) -> String {
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue {
            let url = URL(fileURLWithPath: path)
            let children = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
            let previewChildren = children.prefix(12).joined(separator: ", ")
            if previewChildren.isEmpty {
                return "directory \(url.lastPathComponent) path \(path)"
            }
            return "directory \(url.lastPathComponent) contains \(previewChildren)"
        }

        let preview = readPreview(from: path)
        if preview.hasPrefix("Preview not available") || preview.hasPrefix("Unable to load") {
            return "file path \(path)"
        }
        return String(preview.prefix(1200))
    }

    nonisolated private static func readPreview(from path: String) -> String {
        let url = URL(fileURLWithPath: path)
        guard let data = try? Data(contentsOf: url) else {
            return "Unable to load file preview."
        }

        let maxBytes = 120_000
        let chunk = data.prefix(maxBytes)

        if let text = String(data: chunk, encoding: .utf8) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "No text preview available for this file." : String(trimmed.prefix(12_000))
        }
        if let text = String(data: chunk, encoding: .utf16) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "No text preview available for this file." : String(trimmed.prefix(12_000))
        }

        return "Preview not available for this file type."
    }

    nonisolated private static func iso8601String(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    nonisolated private static func defaultLocalEmbeddingPath() -> String {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("better_finder_embeddings.jsonl").path
    }
}
