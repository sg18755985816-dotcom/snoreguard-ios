import Foundation

enum LocalStore {
    static var clipsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("SnoreClips", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func cleanupOldLocalClips(keepingDays: Int = 7) {
        let cutoff = Date().addingTimeInterval(-Double(keepingDays * 86400))
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: clipsDirectory,
            includingPropertiesForKeys: [.creationDateKey]
        ) else { return }

        for file in files {
            if let attrs = try? file.resourceValues(forKeys: [.creationDateKey]),
               let created = attrs.creationDate,
               created < cutoff {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}
