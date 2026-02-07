import AppKit
import Foundation
import QuickLookThumbnailing

@MainActor
final class ThumbnailStore: ObservableObject {
    @Published private var cache: [String: NSImage] = [:]
    private var loading: Set<String> = []

    func image(for entry: FileSystemEntry, size: CGFloat = 56) -> NSImage {
        if let cached = cache[entry.path] {
            return cached
        }

        let fallback = fallbackIcon(for: entry.path, size: size)

        if !loading.contains(entry.path) {
            loading.insert(entry.path)
            let path = entry.path
            Task {
                let generated = await generateThumbnail(path: path, size: size) ?? fallbackIcon(for: path, size: size)
                cache[path] = generated
                loading.remove(path)
            }
        }

        return fallback
    }

    private func fallbackIcon(for path: String, size: CGFloat) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: size, height: size)
        return icon
    }

    private func generateThumbnail(path: String, size: CGFloat) async -> NSImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: URL(fileURLWithPath: path),
            size: CGSize(width: size * 2, height: size * 2),
            scale: NSScreen.main?.backingScaleFactor ?? 2,
            representationTypes: [.thumbnail, .icon]
        )

        return await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                continuation.resume(returning: representation?.nsImage)
            }
        }
    }
}
