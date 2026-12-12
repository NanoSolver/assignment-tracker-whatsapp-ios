import Foundation

public enum SharedStorage {
    public static var folder: URL? {
        let group = "group.com.parik.assignment-sync"
        // xtool prefixes the app and group with the same signing identifier.
        if let prefix = Bundle.main.bundleIdentifier?.split(separator:".").first,
           prefix.hasPrefix("XTL-"),
           let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:"group.\(prefix).com.parik.assignment-sync") {
            return folder
        }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:group)
    }
}
