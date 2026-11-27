import Foundation

/// Favorite chats and projects, stored in `~/Library/Application Support/Stove/favorites.json`.
/// Nothing is ever written to the Claude app's own files.
final class Favorites {
    private(set) var chats: Set<String> = []      // chat ids
    private(set) var projects: Set<String> = []   // project keys (folder path, or "quick")
    private let persists: Bool
    private let file = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/Stove/favorites.json")

    /// Pass `saves: false` to keep favorites in memory only (demo mode).
    init(saves: Bool) {
        persists = saves
        guard saves,
              let data = try? Data(contentsOf: file),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: [String]]
        else { return }
        chats = Set(json["chats"] ?? [])
        projects = Set(json["projects"] ?? [])
    }

    func toggleChat(_ id: String) {
        if chats.remove(id) == nil { chats.insert(id) }
        save()
    }

    func toggleProject(_ key: String) {
        if projects.remove(key) == nil { projects.insert(key) }
        save()
    }

    private func save() {
        guard persists else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let json = ["chats": chats.sorted(), "projects": projects.sorted()]
        guard let data = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted]) else { return }
        try? data.write(to: file, options: .atomic)
    }
}
