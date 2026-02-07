import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var appState: AppState

    @StateObject private var thumbnailStore = ThumbnailStore()
    @State private var pulseBackground = false
    @State private var isSettingsPresented = false
    @State private var isFileViewerVisible = true
    @State private var isSearchDropTargeted = false
    @FocusState private var isSearchInputFocused: Bool

    var body: some View {
        ZStack {
            background

            VStack(spacing: 18) {
                topBar

                HStack {
                    Spacer(minLength: 0)
                    searchStage
                        .frame(maxWidth: 900)
                    Spacer(minLength: 0)
                }

                contentArea
            }
            .padding(24)
        }
        .frame(minWidth: 1240, minHeight: 800)
        .onAppear {
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) {
                pulseBackground.toggle()
            }
            appState.refreshFileViewer()
            DispatchQueue.main.async {
                focusSearchInput()
            }
        }
        .onChange(of: appState.rootFolderPath) { _ in
            appState.rootFolderDidChange()
        }
        .onChange(of: isSettingsPresented) { isPresented in
            guard !isPresented else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                focusSearchInput()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                focusSearchInput()
            }
        }
        .sheet(isPresented: $isSettingsPresented) {
            settingsSheet
                .frame(width: 760, height: 640)
        }
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.06, green: 0.08, blue: 0.14), Color(red: 0.10, green: 0.17, blue: 0.22)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(Color(red: 0.15, green: 0.53, blue: 0.95).opacity(0.20))
                .frame(width: 460)
                .blur(radius: pulseBackground ? 70 : 110)
                .offset(x: -420, y: -260)

            Circle()
                .fill(Color(red: 0.27, green: 0.82, blue: 0.68).opacity(0.16))
                .frame(width: 560)
                .blur(radius: pulseBackground ? 90 : 130)
                .offset(x: 420, y: 220)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "sparkle.magnifyingglass")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(LinearGradient(colors: [Color.blue.opacity(0.8), Color.cyan.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text("Binder")
                        .font(.custom("Avenir Next", size: 28).weight(.bold))
                        .foregroundStyle(.white)
                    Text("Finder navigation + local/web answers")
                        .font(.custom("Avenir Next", size: 12))
                        .foregroundStyle(Color.white.opacity(0.72))
                }
            }

            Spacer()

            statusBadge

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isFileViewerVisible.toggle()
                }
            } label: {
                Label(isFileViewerVisible ? "Hide Finder" : "Finder Overlay", systemImage: "sidebar.left")
            }
            .buttonStyle(SecondaryGlassButton())

            Button {
                isSettingsPresented = true
            } label: {
                Label("Settings", systemImage: "gearshape.fill")
            }
            .buttonStyle(SecondaryGlassButton())
        }
    }

    private var searchStage: some View {
        VStack(spacing: 12) {
            Text("Search")
                .font(.custom("Avenir Next", size: 46).weight(.bold))
                .foregroundStyle(.white)

            Text(searchSubtitle)
                .font(.custom("Avenir Next", size: 14))
                .foregroundStyle(Color.white.opacity(0.72))

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.75))

                    TextField(
                        "Search files by concept, feature, or question. Drop files/folders inline.",
                        text: $appState.searchQuery
                    )
                    .textFieldStyle(.plain)
                    .font(.custom("Avenir Next", size: 24).weight(.medium))
                    .foregroundStyle(.white)
                    .focused($isSearchInputFocused)
                    .onSubmit {
                        appState.search()
                    }
                    .onChange(of: appState.searchQuery) { _ in
                        appState.normalizeFileURLMentionsInQuery()
                    }
                    .onTapGesture {
                        focusSearchInput()
                    }
                    .onDrop(of: [UTType.fileURL], isTargeted: $isSearchDropTargeted, perform: handleFileDrop)
                    .onPasteCommand(of: [UTType.fileURL, UTType.utf8PlainText]) { providers in
                        _ = handleFileDrop(providers: providers)
                    }

                    Button {
                        appState.search()
                    } label: {
                        Label(appState.isSearching ? "Searching" : "Search", systemImage: "arrow.right.circle.fill")
                    }
                    .buttonStyle(PrimaryGlowButton())
                    .disabled(appState.isSearching)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 74)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.black.opacity(0.24))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.white.opacity(0.20), lineWidth: 1)
                        )
                )

                if appState.searchQuery.contains("[[") {
                    Text(highlightedMentionsText(from: appState.searchQuery))
                        .font(.custom("Avenir Next", size: 12))
                        .lineLimit(2)
                }
            }

            HStack(spacing: 8) {
                Button("How do I fix this file?") {
                    if !appState.selectedFilePath.isEmpty {
                        appState.prepareFixPrompt(for: appState.selectedFilePath)
                    } else {
                        appState.searchQuery = "How do I fix this file?"
                    }
                }
                .buttonStyle(SecondaryGlassButton())

                Button("What is this file?") {
                    if !appState.selectedEntryPath.isEmpty {
                        appState.prepareExplainPrompt(for: appState.selectedEntryPath)
                    } else {
                        appState.searchQuery = "What is this file and what does it do?"
                    }
                }
                .buttonStyle(SecondaryGlassButton())
            }

            if !appState.contextPaths.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(appState.contextPaths, id: \.self) { path in
                            HStack(spacing: 6) {
                                Image(systemName: "paperclip")
                                    .font(.system(size: 10))
                                Text((path as NSString).lastPathComponent)
                                    .lineLimit(1)
                                Button {
                                    appState.removeContextPath(path)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                }
                                .buttonStyle(.plain)
                            }
                            .font(.custom("Avenir Next", size: 11).weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                        }

                        Button("Clear") {
                            appState.clearContextPaths()
                        }
                        .buttonStyle(SecondaryGlassButton())
                    }
                    .padding(.horizontal, 2)
                }
                .scrollIndicators(.hidden)
            } else {
                Text("Tip: Drag files here or right-click a file/app in the viewer to build prompt context.")
                    .font(.custom("Avenir Next", size: 11))
                    .foregroundStyle(Color.white.opacity(0.68))
            }
        }
        .panelCard()
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isSearchDropTargeted ? Color.cyan.opacity(0.85) : Color.clear, lineWidth: 2)
        )
    }

    private var contentArea: some View {
        ZStack(alignment: .topLeading) {
            if appState.hasSearched {
                resultsPanel
                    .padding(.leading, isFileViewerVisible ? 360 : 0)
                    .transition(.opacity)
            } else {
                searchWaitingPanel
                    .transition(.opacity)
            }

            if isFileViewerVisible {
                fileViewerPanel
                    .frame(width: 620)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .shadow(color: Color.black.opacity(0.34), radius: 24, x: 0, y: 10)
                    .transition(.move(edge: .leading).combined(with: .opacity))
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: appState.hasSearched)
        .animation(.easeInOut(duration: 0.2), value: isFileViewerVisible)
    }

    private var searchWaitingPanel: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 42))
                .foregroundStyle(Color.white.opacity(0.66))
            Text("Search results stay hidden until you search")
                .font(.custom("Avenir Next", size: 26).weight(.bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text("Use the clean search bar above. Finder Overlay can stay open while you type.")
                .font(.custom("Avenir Next", size: 13))
                .foregroundStyle(Color.white.opacity(0.72))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panelCard()
    }

    private var fileViewerPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("File Viewer")
                    .font(.custom("Avenir Next", size: 22).weight(.bold))
                    .foregroundStyle(.white)

                Spacer()

                Menu {
                    ForEach(FileSortOption.allCases) { option in
                        Button {
                            appState.setFileSortOption(option)
                        } label: {
                            if option == appState.fileSortOption {
                                Label(option.title, systemImage: "checkmark")
                            } else {
                                Text(option.title)
                            }
                        }
                    }
                } label: {
                    Label(appState.fileSortOption.title, systemImage: "arrow.up.arrow.down")
                }
                .buttonStyle(SecondaryGlassButton())

                Picker("", selection: Binding(
                    get: { appState.fileViewMode },
                    set: { appState.setFileViewMode($0) }
                )) {
                    Image(systemName: "list.bullet").tag(FileViewMode.list)
                    Image(systemName: "square.grid.2x2").tag(FileViewMode.icon)
                }
                .pickerStyle(.segmented)
                .frame(width: 96)

                Button {
                    appState.goUpDirectory()
                } label: {
                    Label("Up", systemImage: "arrow.up")
                }
                .buttonStyle(SecondaryGlassButton())

                Button("Refresh") {
                    appState.refreshFileViewer()
                }
                .buttonStyle(SecondaryGlassButton())
            }

            HStack(alignment: .top, spacing: 10) {
                finderSidebar
                    .frame(width: 170)

                Divider()
                    .overlay(Color.white.opacity(0.2))

                VStack(alignment: .leading, spacing: 10) {
                    breadcrumbBar

                    if appState.currentDirectoryEntries.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "folder")
                                .font(.system(size: 36))
                                .foregroundStyle(Color.white.opacity(0.6))
                            Text("Folder is empty")
                                .font(.custom("Avenir Next", size: 18).weight(.bold))
                                .foregroundStyle(.white)
                            Text("Choose another folder from the sidebar.")
                                .font(.custom("Avenir Next", size: 12))
                                .foregroundStyle(Color.white.opacity(0.70))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        GeometryReader { geometry in
                            let listHeight = max(320, geometry.size.height * 0.66)

                            VStack(alignment: .leading, spacing: 10) {
                                if appState.fileViewMode == .list {
                                    fileListView
                                        .frame(height: listHeight)
                                } else {
                                    fileIconView
                                        .frame(height: listHeight)
                                }

                                Divider()
                                    .overlay(Color.white.opacity(0.2))

                                previewPane
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            }
                        }
                    }
                }
            }
        }
        .panelCard()
    }

    private var finderSidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sidebarSection(title: "Favorites", items: appState.sidebarFavorites)
                sidebarSection(title: "Locations", items: appState.sidebarLocations)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func sidebarSection(title: String, items: [SidebarLocation]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.custom("Avenir Next", size: 10).weight(.bold))
                .foregroundStyle(Color.white.opacity(0.58))

            ForEach(items) { item in
                let isSelected = appState.currentDirectoryPath.hasPrefix(item.path)
                Button {
                    appState.navigateToSidebar(item)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.iconName)
                            .foregroundStyle(Color(red: 0.28, green: 0.71, blue: 0.98))
                        Text(item.title)
                            .font(.custom("Avenir Next", size: 13).weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isSelected ? Color.white.opacity(0.16) : Color.white.opacity(0.06))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var breadcrumbBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(pathCrumbs) { crumb in
                    Button {
                        appState.loadDirectory(path: crumb.path)
                    } label: {
                        Text(crumb.title)
                            .font(.custom("Avenir Next", size: 11).weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(Color.white.opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var pathCrumbs: [PathCrumb] {
        let rawPath = appState.currentDirectoryPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawPath.isEmpty else { return [] }

        let components = URL(fileURLWithPath: rawPath).pathComponents
        var crumbs: [PathCrumb] = []
        var running = ""

        for component in components {
            if component == "/" {
                running = "/"
                crumbs.append(PathCrumb(title: "Macintosh HD", path: "/"))
            } else {
                running = running == "/" ? "/\(component)" : "\(running)/\(component)"
                crumbs.append(PathCrumb(title: component, path: running))
            }
        }
        return crumbs
    }

    private func fileRow(_ entry: FileSystemEntry) -> some View {
        let isSelected = appState.selectedEntryPath == entry.path
        return Button {
            if entry.isDirectory {
                appState.openEntry(entry)
            } else {
                appState.selectEntry(entry)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: entry.isDirectory ? "folder.fill" : "doc.text")
                    .foregroundStyle(isSelected ? .white : Color.white.opacity(0.75))
                Text(entry.name)
                    .font(.custom("Avenir Next", size: 12).weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer()
                if entry.isDirectory {
                    Button {
                        appState.openEntry(entry)
                    } label: {
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Color.white.opacity(0.72))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Color.cyan.opacity(0.24) : Color.white.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(isSelected ? 0.22 : 0.12), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .onDrag {
            NSItemProvider(object: URL(fileURLWithPath: entry.path) as NSURL)
        }
        .contextMenu {
            Button("Search With This Item") {
                appState.searchWithPathContext(entry.path)
            }
            Button("Create Prompt: How do I fix this?") {
                appState.prepareFixPrompt(for: entry.path)
            }
            Button("Ask Online + Local Now") {
                appState.searchFixPrompt(for: entry.path)
            }
        }
    }

    private var fileListView: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(appState.currentDirectoryEntries) { entry in
                    fileRow(entry)
                }
            }
            .padding(2)
        }
        .scrollIndicators(.hidden)
    }

    private var fileIconView: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 10)], spacing: 10) {
                ForEach(appState.currentDirectoryEntries) { entry in
                    fileIconTile(entry)
                }
            }
            .padding(2)
        }
        .scrollIndicators(.hidden)
    }

    private func fileIconTile(_ entry: FileSystemEntry) -> some View {
        let isSelected = appState.selectedEntryPath == entry.path
        return VStack(spacing: 8) {
            Image(nsImage: thumbnailStore.image(for: entry, size: 56))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 56, height: 56)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(isSelected ? Color.white.opacity(0.55) : Color.clear, lineWidth: 1)
                )
            Text(entry.name)
                .font(.custom("Avenir Next", size: 11).weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? Color.cyan.opacity(0.22) : Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(isSelected ? 0.22 : 0.12), lineWidth: 1)
                )
        )
        .onTapGesture {
            if entry.isDirectory {
                appState.openEntry(entry)
            } else {
                appState.selectEntry(entry)
            }
        }
        .onDrag {
            NSItemProvider(object: URL(fileURLWithPath: entry.path) as NSURL)
        }
        .contextMenu {
            Button("Search With This Item") {
                appState.searchWithPathContext(entry.path)
            }
            Button("Create Prompt: How do I fix this?") {
                appState.prepareFixPrompt(for: entry.path)
            }
            Button("Ask Online + Local Now") {
                appState.searchFixPrompt(for: entry.path)
            }
        }
    }

    private var previewPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Preview")
                .font(.custom("Avenir Next", size: 14).weight(.bold))
                .foregroundStyle(.white)

            Text(appState.selectedFilePath.isEmpty ? "No file selected" : appState.selectedFilePath)
                .font(.custom("Avenir Next", size: 11))
                .foregroundStyle(Color.white.opacity(0.62))
                .lineLimit(1)

            if !appState.selectedFilePath.isEmpty {
                Text(compactPath(appState.selectedFilePath))
                    .font(.custom("Avenir Next", size: 11))
                    .foregroundStyle(Color.white.opacity(0.52))
                    .lineLimit(1)
            }

            ScrollView {
                Text(appState.selectedFilePreview)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.86))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }

    private var preSearchPanel: some View {
        VStack(spacing: 14) {
            Image(systemName: "magnifyingglass.circle")
                .font(.system(size: 54))
                .foregroundStyle(Color.white.opacity(0.68))

            Text("Search results appear after you run a query")
                .font(.custom("Avenir Next", size: 30).weight(.bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            Text("Settings are behind the top-right button. Pick your Root Folder there first.")
                .font(.custom("Avenir Next", size: 14))
                .foregroundStyle(Color.white.opacity(0.72))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panelCard()
    }

    private var resultsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Search Results")
                        .font(.custom("Avenir Next", size: 30).weight(.bold))
                        .foregroundStyle(.white)
                    Text("Shown only after search")
                        .font(.custom("Avenir Next", size: 13))
                        .foregroundStyle(Color.white.opacity(0.7))
                }

                Spacer()

                metricPill(title: "Matches", value: "\(appState.results.count)")
                metricPill(title: "Progress", value: "\(Int(appState.progress * 100))%")
            }

            if appState.results.isEmpty && appState.onlineResults.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "xmark.magnifyingglass")
                        .font(.system(size: 38))
                        .foregroundStyle(Color.white.opacity(0.65))
                    Text("No matches for this search")
                        .font(.custom("Avenir Next", size: 22).weight(.bold))
                        .foregroundStyle(.white)
                    Text("Try broader words or re-index your folder.")
                        .font(.custom("Avenir Next", size: 13))
                        .foregroundStyle(Color.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                    if !appState.assistantSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                                Text(appState.assistantSource.isEmpty ? "Binder Answer" : "Binder Answer (\(appState.assistantSource))")
                                    .font(.custom("Avenir Next", size: 18).weight(.bold))
                                    .foregroundStyle(Color.white.opacity(0.92))
                                Text(appState.assistantSummary)
                                    .font(.custom("Avenir Next", size: 13))
                                    .foregroundStyle(Color.white.opacity(0.84))
                                    .textSelection(.enabled)
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                                    )
                            )
                        }

                        if !appState.onlineResults.isEmpty {
                            Text("Online Results")
                                .font(.custom("Avenir Next", size: 18).weight(.bold))
                                .foregroundStyle(Color.white.opacity(0.92))
                            ForEach(appState.onlineResults) { result in
                                onlineResultRow(result)
                            }
                        }

                        if !appState.results.isEmpty {
                            Text("Indexed Files")
                                .font(.custom("Avenir Next", size: 18).weight(.bold))
                                .foregroundStyle(Color.white.opacity(0.92))
                            ForEach(appState.results) { result in
                                resultRow(result)
                            }
                        }
                    }
                    .padding(2)
                }
                .scrollIndicators(.hidden)
            }
        }
        .panelCard()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func resultRow(_ result: SearchResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text((result.filePath as NSString).lastPathComponent)
                        .font(.custom("Avenir Next", size: 15).weight(.bold))
                        .foregroundStyle(.white)
                    Text(compactPath(result.filePath))
                        .font(.custom("Avenir Next", size: 11))
                        .foregroundStyle(Color.white.opacity(0.58))
                        .lineLimit(1)
                }

                Spacer()

                Text(String(format: "%.3f", result.similarity))
                    .font(.custom("Avenir Next", size: 11).weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.cyan.opacity(0.22)))
            }

            Text(result.content)
                .font(.custom("Avenir Next", size: 13))
                .foregroundStyle(Color.white.opacity(0.82))
                .lineLimit(4)

            HStack(spacing: 8) {
                Button("Open") {
                    openFile(at: result.filePath)
                }
                .buttonStyle(SecondaryGlassButton())

                Button("Reveal") {
                    revealFile(at: result.filePath)
                }
                .buttonStyle(SecondaryGlassButton())

                Spacer()
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.16), lineWidth: 1)
                )
        )
    }

    private func onlineResultRow(_ result: OnlineSearchResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(result.title)
                .font(.custom("Avenir Next", size: 15).weight(.bold))
                .foregroundStyle(.white)

            Text(result.snippet)
                .font(.custom("Avenir Next", size: 13))
                .foregroundStyle(Color.white.opacity(0.82))
                .lineLimit(4)

            if !result.url.isEmpty {
                HStack(spacing: 8) {
                    Text(result.url)
                        .font(.custom("Avenir Next", size: 11))
                        .foregroundStyle(Color.cyan.opacity(0.92))
                        .lineLimit(1)
                    Spacer()
                    Button("Open Link") {
                        openWebLink(result.url)
                    }
                    .buttonStyle(SecondaryGlassButton())
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.16), lineWidth: 1)
                )
        )
    }

    private var settingsSheet: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.13, blue: 0.19), Color(red: 0.08, green: 0.19, blue: 0.24)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                    Text("Settings")
                            .font(.custom("Avenir Next", size: 30).weight(.bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Button("Close") {
                            isSettingsPresented = false
                        }
                        .buttonStyle(SecondaryGlassButton())
                    }

                    labeledField("Supabase URL") {
                        TextField("https://YOUR_PROJECT.supabase.co", text: $appState.supabaseUrl)
                            .textFieldStyle(.plain)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(inputBackground)
                    }

                    labeledField("Anon Key") {
                        SecureField("Supabase anon key", text: $appState.supabaseAnonKey)
                            .textFieldStyle(.plain)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(inputBackground)
                    }

                    Text("Anthropic powers all Binder answers.")
                        .font(.custom("Avenir Next", size: 12))
                        .foregroundStyle(Color.white.opacity(0.74))

                    labeledField("Claude API Key") {
                        SecureField("Anthropic API key", text: $appState.anthropicApiKey)
                            .textFieldStyle(.plain)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(inputBackground)
                    }

                    labeledField("Claude Model") {
                        TextField("claude-3-5-sonnet-latest", text: $appState.claudeModel)
                            .textFieldStyle(.plain)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(inputBackground)
                    }

                    labeledField("Root Folder") {
                        HStack(spacing: 8) {
                            TextField("Choose a folder", text: $appState.rootFolderPath)
                                .textFieldStyle(.plain)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(inputBackground)

                            Button {
                                chooseRootFolder()
                            } label: {
                                Label("Browse", systemImage: "folder")
                            }
                            .buttonStyle(SecondaryGlassButton())
                        }
                    }

                    Text("Root Folder is the top local directory scanned recursively for files to embed and list in the file viewer.")
                        .font(.custom("Avenir Next", size: 12))
                        .foregroundStyle(Color.white.opacity(0.70))

                    labeledField("Semantic Index Mode") {
                        Picker("Semantic Index Mode", selection: $appState.indexingMode) {
                            ForEach(IndexingMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    Text(appState.indexingMode.description)
                        .font(.custom("Avenir Next", size: 12))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )

                    Toggle(isOn: $appState.includeOnlineResults) {
                        Text("Include online web results in search")
                            .font(.custom("Avenir Next", size: 13).weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .cyan))

                    Toggle(isOn: $appState.saveEmbeddingsLocally) {
                        Text("Also save embeddings on this Mac")
                            .font(.custom("Avenir Next", size: 13).weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .cyan))

                    if appState.saveEmbeddingsLocally {
                        labeledField("Local Embeddings File") {
                            HStack(spacing: 8) {
                                TextField("/Users/.../better_finder_embeddings.jsonl", text: $appState.localEmbeddingOutputPath)
                                    .textFieldStyle(.plain)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(inputBackground)

                                Button {
                                    chooseLocalEmbeddingFile()
                                } label: {
                                    Label("Choose", systemImage: "square.and.arrow.down")
                                }
                                .buttonStyle(SecondaryGlassButton())
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Button {
                                appState.refreshFileViewer()
                            } label: {
                                Label("Refresh File Viewer", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(SecondaryGlassButton())

                            Spacer()

                            Button {
                                appState.indexFiles()
                            } label: {
                                Label(appState.isIndexing ? "Indexing" : "Index Now", systemImage: "bolt.fill")
                            }
                            .buttonStyle(PrimaryGlowButton())
                            .disabled(appState.isIndexing)
                        }

                        progressBar(value: appState.progress)

                        Text(appState.statusMessage)
                            .font(.custom("Avenir Next", size: 12))
                            .foregroundStyle(Color.white.opacity(0.72))
                    }
                    .panelCard()
                }
                .padding(20)
            }
        }
    }

    private var statusBadge: some View {
        Text(appState.statusMessage)
            .font(.custom("Avenir Next", size: 11).weight(.semibold))
            .foregroundStyle(statusColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(statusColor.opacity(0.18)))
            .lineLimit(1)
            .truncationMode(.tail)
    }

    private var statusColor: Color {
        let status = appState.statusMessage.lowercased()
        if status.contains("failed") || status.contains("error") {
            return Color(red: 0.98, green: 0.49, blue: 0.43)
        }
        if status.contains("complete") || status.contains("found") {
            return Color(red: 0.46, green: 0.91, blue: 0.67)
        }
        if status.contains("search") || status.contains("scan") || status.contains("index") {
            return Color(red: 0.57, green: 0.79, blue: 0.98)
        }
        return Color.white.opacity(0.85)
    }

    private var searchSubtitle: String {
        let source = appState.includeOnlineResults ? "local + online web" : "local indexed"
        let answerEngine = appState.useClaudeAnswers ? "Claude answers enabled" : "built-in answers"
        switch appState.indexingMode {
        case .fileNamesOnly:
            return "Ask questions over filename/path semantics (\(source), \(answerEngine))"
        case .fileContents:
            return "Ask questions over content + filename context (\(source), \(answerEngine))"
        }
    }

    private func progressBar(value: Double) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.12))
                    .frame(height: 8)

                Capsule()
                    .fill(LinearGradient(colors: [Color.cyan, Color.blue], startPoint: .leading, endPoint: .trailing))
                    .frame(width: geometry.size.width * max(0, min(value, 1)), height: 8)
            }
        }
        .frame(height: 8)
    }

    private func metricPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.custom("Avenir Next", size: 10).weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.62))
            Text(value)
                .font(.custom("Avenir Next", size: 18).weight(.bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
    }

    private func labeledField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.custom("Avenir Next", size: 12).weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.72))
            content()
        }
    }

    private var inputBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.black.opacity(0.22))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
            )
    }

    private func openFile(at path: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    private func openWebLink(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    private func revealFile(at path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    private func compactPath(_ path: String) -> String {
        if path.isEmpty { return path }
        let normalized = (path as NSString).expandingTildeInPath
        let home = NSHomeDirectory()
        if normalized.hasPrefix(home) {
            return "~" + normalized.dropFirst(home.count)
        }

        let components = URL(fileURLWithPath: normalized).pathComponents.filter { $0 != "/" }
        if components.count <= 3 {
            return "/" + components.joined(separator: "/")
        }
        return ".../" + components.suffix(3).joined(separator: "/")
    }

    private func focusSearchInput() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: { $0.isVisible }) ?? NSApp.windows.first {
            window.makeKeyAndOrderFront(nil)
        }
        isSearchInputFocused = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            isSearchInputFocused = true
        }
    }

    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false

        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let paths = filePaths(from: item)
                    guard !paths.isEmpty else { return }
                    Task { @MainActor in
                        for path in paths {
                            appState.addContextPathWithMention(path)
                        }
                    }
                }
                continue
            }

            if provider.canLoadObject(ofClass: NSString.self) {
                accepted = true
                _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                    guard let strObj = object as? NSString else { return }
                    let paths = filePaths(from: strObj)
                    guard !paths.isEmpty else { return }
                    Task { @MainActor in
                        for path in paths {
                            appState.addContextPathWithMention(path)
                        }
                    }
                }
            }
        }
        return accepted
    }

    private func filePaths(from item: NSSecureCoding?) -> [String] {
        if let str = item as? NSString {
            return extractFilePaths(from: str as String)
        }

        if let url = item as? URL, url.isFileURL {
            return [url.path]
        }
        if let nsurl = item as? NSURL, let path = nsurl.path {
            return [path]
        }
        if let data = item as? Data, let raw = String(data: data, encoding: .utf8) {
            return extractFilePaths(from: raw)
        }
        if let str = item as? String {
            return extractFilePaths(from: str)
        }
        return []
    }

    private func extractFilePaths(from raw: String) -> [String] {
        let lines = raw
            .components(separatedBy: CharacterSet.newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var output: [String] = []
        for line in lines {
            if let url = URL(string: line), url.isFileURL {
                output.append(url.path)
                continue
            }
            if line.hasPrefix("/") {
                output.append(line)
            }
        }
        return output
    }

    private func highlightedMentionsText(from query: String) -> AttributedString {
        var attributed = AttributedString(query)
        let pattern = #"\[\[(.*?)\]\]"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let nsRange = NSRange(query.startIndex..<query.endIndex, in: query)
            let matches = regex.matches(in: query, range: nsRange)

            for match in matches {
                guard let range = Range(match.range, in: query) else { continue }
                if let attrRange = Range(range, in: attributed) {
                    attributed[attrRange].foregroundColor = .white
                    attributed[attrRange].backgroundColor = Color.cyan.opacity(0.35)
                    attributed[attrRange].font = .system(size: 12, weight: .semibold)
                }
            }
        }
        return attributed
    }

    private func chooseRootFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK {
            appState.rootFolderPath = panel.url?.path ?? ""
            appState.rootFolderDidChange()
        }
    }

    private func chooseLocalEmbeddingFile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "better_finder_embeddings.jsonl"
        if panel.runModal() == .OK {
            appState.localEmbeddingOutputPath = panel.url?.path ?? ""
        }
    }
}

private struct PrimaryGlowButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.custom("Avenir Next", size: 13).weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.19, green: 0.65, blue: 0.98), Color(red: 0.24, green: 0.43, blue: 0.94)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: Color.cyan.opacity(configuration.isPressed ? 0.1 : 0.35), radius: configuration.isPressed ? 4 : 10)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

private struct SecondaryGlassButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.custom("Avenir Next", size: 12).weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.10 : 0.14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.22), lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

private struct PanelCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )
            )
    }
}

private extension View {
    func panelCard() -> some View {
        modifier(PanelCardModifier())
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environmentObject(AppState())
    }
}

private struct PathCrumb: Identifiable {
    let id: String
    let title: String
    let path: String

    init(title: String, path: String) {
        self.id = path
        self.title = title
        self.path = path
    }
}
