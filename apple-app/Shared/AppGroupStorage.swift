import Foundation

enum AppGroupConfig {
    static let groupId = "group.ir.chapyar.apple"
    static let serverUrlKey = "chapyar_server_url"
    static let defaultServerUrl = "http://10.1.8.2:5150"
    static let settingsKey = "chapyar_saved_settings"
    static let themeOverrideKey = "chapyar_theme_override" // "light" | "dark" | nil

    static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: groupId) ?? .standard
    }

    static var serverUrl: String {
        get {
            let val = sharedDefaults.string(forKey: serverUrlKey) ?? UserDefaults.standard.string(forKey: serverUrlKey)
            return (val?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? val! : defaultServerUrl
        }
        set {
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            sharedDefaults.set(clean, forKey: serverUrlKey)
            UserDefaults.standard.set(clean, forKey: serverUrlKey)
        }
    }

    static func inboxDirectory() -> URL? {
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupId) {
            let dir = container.appendingPathComponent("ShareInbox", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }
        return nil
    }

    static func saveFileToInbox(name: String, data: Data) {
        guard let dir = inboxDirectory() else { return }
        let safeName = name.replacingOccurrences(of: "/", with: "_")
        let dest = dir.appendingPathComponent("\(UUID().uuidString.prefix(8))_\(safeName)")
        try? data.write(to: dest)
    }

    static func consumeInboxFiles() -> [LocalPickedFile] {
        guard let dir = inboxDirectory(),
              let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return []
        }

        var result: [LocalPickedFile] = []
        for url in urls {
            if let data = try? Data(contentsOf: url), !data.isEmpty {
                let rawName = url.lastPathComponent
                let cleanName: String
                if let idx = rawName.firstIndex(of: "_") {
                    cleanName = String(rawName[rawName.index(after: idx)...])
                } else {
                    cleanName = rawName
                }
                result.append(LocalPickedFile(name: cleanName, data: data, mimeType: "application/octet-stream"))
            }
            try? FileManager.default.removeItem(at: url)
        }
        return result
    }
}
