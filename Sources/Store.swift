import Foundation
import Combine
import WebKit

final class AppStore: ObservableObject {
    static let shared = AppStore()

    @Published var sites: [Site] { didSet { persist(sites, "sites") } }
    @Published var favorites: [FavoriteItem] { didSet { persist(favorites, "favorites") } }
    @Published var history: [HistoryItem] { didSet { persist(history, "history") } }
    @Published var settings: AppSettings { didSet { persist(settings, "settings") } }
    @Published var customFonts: [CustomFont] { didSet { persist(customFonts, "customFonts") } }
    @Published var lastURLs: [String: String] { didSet { persist(lastURLs, "lastURLs") } }
    @Published var fontCheckSummary: String = "打开任意页面后自动检测"

    private init() {
        sites = AppStore.restore([Site].self, "sites") ?? Site.presets
        favorites = AppStore.restore([FavoriteItem].self, "favorites") ?? []
        history = AppStore.restore([HistoryItem].self, "history") ?? []
        settings = AppStore.restore(AppSettings.self, "settings") ?? AppSettings()
        customFonts = AppStore.restore([CustomFont].self, "customFonts") ?? []
        lastURLs = AppStore.restore([String: String].self, "lastURLs") ?? [:]
        if sites.isEmpty { sites = Site.presets }
    }

    // MARK: - 持久化

    private func persist<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: "wikigg." + key)
        }
    }

    private static func restore<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: "wikigg." + key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    // MARK: - 站点

    func addSite(_ site: Site) {
        sites.append(site)
    }

    func updateSite(_ site: Site) {
        if let idx = sites.firstIndex(where: { $0.id == site.id }) {
            sites[idx] = site
        }
    }

    func deleteSite(at offsets: IndexSet) {
        sites.remove(atOffsets: offsets)
        if sites.isEmpty { sites = Site.presets }
    }

    func moveSite(from source: IndexSet, to destination: Int) {
        sites.move(fromOffsets: source, toOffset: destination)
    }

    // MARK: - 收藏

    func favorite(for url: String) -> FavoriteItem? {
        favorites.first { $0.url == url }
    }

    func isFavorite(url: String) -> Bool {
        favorite(for: url) != nil
    }

    @discardableResult
    func toggleFavorite(title: String, url: String, host: String) -> Bool {
        if let existing = favorite(for: url) {
            if let name = existing.pdfFileName {
                try? FileManager.default.removeItem(at: pdfURL(name))
            }
            favorites.removeAll { $0.url == url }
            return false
        }
        favorites.insert(FavoriteItem(title: title, url: url, host: host), at: 0)
        return true
    }

    func attachPDF(_ fileName: String, to url: String) {
        if let idx = favorites.firstIndex(where: { $0.url == url }) {
            favorites[idx].pdfFileName = fileName
        }
    }

    // MARK: - 历史

    func addHistory(title: String, url: String, host: String) {
        guard url.hasPrefix("http") else { return }
        var items = history.filter { $0.url != url }
        items.insert(HistoryItem(title: title.isEmpty ? url : title, url: url, host: host), at: 0)
        if items.count > 300 { items = Array(items.prefix(300)) }
        history = items
    }

    func clearHistory() {
        history = []
    }

    // MARK: - PDF

    func pdfDirectory() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("PDF", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func pdfURL(_ fileName: String) -> URL {
        pdfDirectory().appendingPathComponent(fileName)
    }

    func savePDF(_ data: Data, title: String) -> String {
        let safe = title.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        let name = (safe.isEmpty ? "page" : String(safe.prefix(60))) + "-" + String(UUID().uuidString.prefix(6)) + ".pdf"
        try? data.write(to: pdfURL(name))
        return String(name)
    }

    // MARK: - 每站点最后地址

    func setLastURL(_ id: UUID, url: String) {
        guard url.hasPrefix("http") else { return }
        if lastURLs[id.uuidString] == url { return }
        lastURLs[id.uuidString] = url
    }

    func lastURL(for id: UUID) -> String? {
        lastURLs[id.uuidString]
    }

    // MARK: - 自定义字体

    @discardableResult
    func importCustomFont(from url: URL) -> Bool {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return false }
        let ext = url.pathExtension.lowercased()
        guard ["ttf", "otf", "woff", "woff2"].contains(ext) else { return false }

        let fileName = UUID().uuidString + "." + ext
        let target = CustomFontStore.directory.appendingPathComponent(fileName)
        do {
            try data.write(to: target)
        } catch {
            return false
        }

        var name = url.deletingPathExtension().lastPathComponent
        if name.isEmpty { name = "自定义字体" }
        if customFonts.contains(where: { $0.name == name }) {
            name += " 2"
        }
        customFonts.append(CustomFont(id: UUID(), name: name, fileName: fileName))
        return true
    }

    func deleteCustomFont(_ font: CustomFont) {
        CustomFontStore.remove(fileName: font.fileName)
        customFonts.removeAll { $0.id == font.id }
        if let id = settings.font.heading.customID, id == font.id {
            settings.font.heading = .inherit
        }
        if let id = settings.font.body.customID, id == font.id {
            settings.font.body = .inherit
        }
    }

    // MARK: - 缓存

    func clearWebCache(completion: @escaping () -> Void) {
        let store = WKWebsiteDataStoreHolder.shared
        store.clear(completion: completion)
    }
}

// 隔离 WebKit 依赖，方便调用
final class WKWebsiteDataStoreHolder {
    static let shared = WKWebsiteDataStoreHolder()

    func clear(completion: @escaping () -> Void) {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: Date(timeIntervalSince1970: 0)) {
            DispatchQueue.main.async { completion() }
        }
    }

    func sizeText(completion: @escaping (String) -> Void) {
        WKWebsiteDataStore.default().fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { _ in
            DispatchQueue.main.async { completion("已清除") }
        }
    }
}
