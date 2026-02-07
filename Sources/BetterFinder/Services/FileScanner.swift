import Foundation

struct FileScanner {
    private let allowedExtensions: Set<String> = [
        "txt", "md", "rtf", "swift", "m", "mm", "h", "cpp", "c", "json",
        "js", "ts", "tsx", "jsx", "html", "css", "scss", "csv", "yaml", "yml",
        "py", "rb", "java", "kt", "go", "rs", "sql"
    ]

    func listEligibleFiles(in rootUrl: URL, includeAllFileTypes: Bool = false) throws -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isReadableKey]
        let enumerator = FileManager.default.enumerator(at: rootUrl, includingPropertiesForKeys: keys)

        var files: [URL] = []
        while let url = enumerator?.nextObject() as? URL {
            let values = try url.resourceValues(forKeys: Set(keys))
            guard values.isRegularFile == true, values.isReadable == true else { continue }

            if !includeAllFileTypes {
                let ext = url.pathExtension.lowercased()
                guard allowedExtensions.contains(ext) else { continue }
            }
            files.append(url)
        }
        return files
    }

    func readText(from url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let text = String(data: data, encoding: .utf8) {
            return text
        }
        return String(data: data, encoding: .utf16)
    }
}
