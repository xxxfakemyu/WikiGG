import Foundation
import SwiftUI

// MARK: - 站点

struct Site: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var host: String
    var glyph: String
    var accentHex: String
    var path: String
    var isBuiltIn: Bool

    init(id: UUID = UUID(),
         name: String,
         host: String,
         glyph: String,
         accentHex: String,
         path: String = "/",
         isBuiltIn: Bool = false) {
        self.id = id
        self.name = name
        self.host = host
        self.glyph = glyph
        self.accentHex = accentHex
        self.path = path
        self.isBuiltIn = isBuiltIn
    }

    var homeURL: URL? {
        URL(string: "https://" + host + path)
    }

    var accent: Color { Color(hex: accentHex) }

    static let presets: [Site] = [
        Site(name: "Terraria", host: "terraria.wiki.gg", glyph: "T", accentHex: "#3E8E5A", isBuiltIn: true),
        Site(name: "Palworld", host: "palworld.wiki.gg", glyph: "P", accentHex: "#2F6FD0", isBuiltIn: true),
        Site(name: "Deep Rock", host: "deeprockgalactic.wiki.gg", glyph: "D", accentHex: "#D98A1F", isBuiltIn: true),
        Site(name: "Risk of Rain 2", host: "riskofrain2.wiki.gg", glyph: "R", accentHex: "#C4433D", isBuiltIn: true),
        Site(name: "ARK", host: "ark.wiki.gg", glyph: "A", accentHex: "#1E9C7A", isBuiltIn: true),
        Site(name: "wiki.gg", host: "wiki.gg", glyph: "W", accentHex: "#5B6472", isBuiltIn: true)
    ]
}

// MARK: - 收藏 / 历史

struct FavoriteItem: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var url: String
    var host: String
    var addedAt: Date
    var pdfFileName: String?

    init(id: UUID = UUID(), title: String, url: String, host: String, addedAt: Date = Date(), pdfFileName: String? = nil) {
        self.id = id
        self.title = title
        self.url = url
        self.host = host
        self.addedAt = addedAt
        self.pdfFileName = pdfFileName
    }
}

struct HistoryItem: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var url: String
    var host: String
    var visitedAt: Date

    init(id: UUID = UUID(), title: String, url: String, host: String, visitedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.url = url
        self.host = host
        self.visitedAt = visitedAt
    }
}

// MARK: - 设置

struct AppSettings: Codable, Equatable {
    var hideBanners: Bool = true
    var desktopUserAgent: Bool = false
    var openExternalInApp: Bool = false
    var resumeLastPage: Bool = true
    var font = FontSettings()

    init() {}

    enum CodingKeys: String, CodingKey {
        case hideBanners, desktopUserAgent, openExternalInApp, resumeLastPage, font
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        hideBanners = try container.decodeIfPresent(Bool.self, forKey: .hideBanners) ?? true
        desktopUserAgent = try container.decodeIfPresent(Bool.self, forKey: .desktopUserAgent) ?? false
        openExternalInApp = try container.decodeIfPresent(Bool.self, forKey: .openExternalInApp) ?? false
        resumeLastPage = try container.decodeIfPresent(Bool.self, forKey: .resumeLastPage) ?? true
        font = try container.decodeIfPresent(FontSettings.self, forKey: .font) ?? FontSettings()
    }
}

// MARK: - Color(hex:)

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: s).scanHexInt64(&value)
        let r, g, b, a: Double
        if s.count == 8 {
            r = Double((value >> 24) & 0xFF) / 255.0
            g = Double((value >> 16) & 0xFF) / 255.0
            b = Double((value >> 8) & 0xFF) / 255.0
            a = Double(value & 0xFF) / 255.0
        } else {
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
            a = 1.0
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

extension UIColor {
    convenience init(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: s).scanHexInt64(&value)
        self.init(red: CGFloat((value >> 16) & 0xFF) / 255.0,
                  green: CGFloat((value >> 8) & 0xFF) / 255.0,
                  blue: CGFloat(value & 0xFF) / 255.0,
                  alpha: 1.0)
    }
}
