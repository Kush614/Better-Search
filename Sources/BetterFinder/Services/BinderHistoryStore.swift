import Foundation

actor BinderHistoryStore {
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let binderDir = appSupport.appendingPathComponent("Binder", isDirectory: true)
        if !fm.fileExists(atPath: binderDir.path) {
            try? fm.createDirectory(at: binderDir, withIntermediateDirectories: true)
        }
        fileURL = binderDir.appendingPathComponent("history.json")
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    func appendSearch(_ entry: BinderSearchHistoryEntry) {
        var snapshot = load()
        snapshot.searches.insert(entry, at: 0)
        if snapshot.searches.count > 500 {
            snapshot.searches = Array(snapshot.searches.prefix(500))
        }
        save(snapshot)
    }

    func appendTask(_ entry: BinderTaskHistoryEntry) {
        var snapshot = load()
        snapshot.tasks.insert(entry, at: 0)
        if snapshot.tasks.count > 1200 {
            snapshot.tasks = Array(snapshot.tasks.prefix(1200))
        }
        save(snapshot)
    }

    func recentSnapshot(searchLimit: Int, taskLimit: Int) -> BinderHistorySnapshot {
        let snapshot = load()
        return BinderHistorySnapshot(
            searches: Array(snapshot.searches.prefix(max(0, searchLimit))),
            tasks: Array(snapshot.tasks.prefix(max(0, taskLimit)))
        )
    }

    private func load() -> BinderHistorySnapshot {
        guard let data = try? Data(contentsOf: fileURL) else {
            return .empty
        }
        guard let snapshot = try? decoder.decode(BinderHistorySnapshot.self, from: data) else {
            return .empty
        }
        return snapshot
    }

    private func save(_ snapshot: BinderHistorySnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
