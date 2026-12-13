import Foundation
import WebKit

// MARK: - 字体方案

enum FontMode: String, Codable, CaseIterable, Identifiable {
    case site
    case sans
    case serif
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .site: return "跟随站点（推荐）"
        case .sans: return "思源黑体"
        case .serif: return "思源宋体"
        case .system: return "系统苹方"
        }
    }

    var detail: String {
        switch self {
        case .site: return "不改站点排版，只把站点的网页字体换成本地内置，省流量、不怕加载失败"
        case .sans: return "全站正文强制无衬线，中文用思源黑体"
        case .serif: return "全站正文强制衬线，中文用思源宋体"
        case .system: return "全站使用 iOS 系统字体（苹方）"
        }
    }
}

struct FontChoice: Codable, Hashable, Identifiable {
    var raw: String
    var id: String { raw }

    init(raw: String) { self.raw = raw }

    static let inherit = FontChoice(raw: "inherit")
    static let nunito = FontChoice(raw: "nunito")
    static let openSans = FontChoice(raw: "opensans")
    static let rubik = FontChoice(raw: "rubik")
    static let sans = FontChoice(raw: "sans")
    static let serif = FontChoice(raw: "serif")
    static let system = FontChoice(raw: "system")

    static func custom(_ id: UUID) -> FontChoice { FontChoice(raw: "custom:" + id.uuidString) }

    var customID: UUID? {
        guard raw.hasPrefix("custom:") else { return nil }
        return UUID(uuidString: String(raw.dropFirst("custom:".count)))
    }

    var title: String {
        switch raw {
        case "inherit": return "跟随方案"
        case "nunito": return "Nunito（站点原生）"
        case "opensans": return "Open Sans"
        case "rubik": return "Rubik"
        case "sans": return "思源黑体"
        case "serif": return "思源宋体"
        case "system": return "系统苹方"
        default:
            return customID == nil ? "自定义" : "自定义字体"
        }
    }
}

struct FontSettings: Codable, Equatable {
    var mode: FontMode = .site
    var heading: FontChoice = .inherit
    var body: FontChoice = .inherit
    var scale: Double = 1.0
}

struct CustomFont: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var fileName: String

    var familyName: String { "WikiGG-" + id.uuidString }
}

// MARK: - 字体文件与 CSS

struct FontAsset {
    let key: String
    let family: String
    let file: String
    let mime: String
    let format: String
    let weight: String
}

enum FontCatalog {

    static let latinAssets: [FontAsset] = [
        FontAsset(key: "nunito", family: "Nunito", file: "nunito.woff2",
                  mime: "font/woff2", format: "woff2", weight: "200 1000"),
        FontAsset(key: "opensans", family: "Open Sans", file: "opensans.woff2",
                  mime: "font/woff2", format: "woff2", weight: "300 800"),
        FontAsset(key: "rubik", family: "Rubik", file: "rubik.woff2",
                  mime: "font/woff2", format: "woff2", weight: "300 900")
    ]

    static let sansSC = FontAsset(key: "notosanssc", family: "Noto Sans SC",
                                  file: "notosanssc.woff2", mime: "font/woff2",
                                  format: "woff2", weight: "100 900")

    static let serifSC = FontAsset(key: "notoserifsc", family: "Noto Serif SC",
                                   file: "notoserifsc.woff2", mime: "font/woff2",
                                   format: "woff2", weight: "200 900")

    static let sansStack = "'Noto Sans SC', -apple-system, 'PingFang SC', 'Helvetica Neue', sans-serif"
    static let serifStack = "'Noto Serif SC', 'Songti SC', 'STSong', serif"
    static let systemStack = "-apple-system, 'PingFang SC', system-ui, sans-serif"
    static let nunitoStack = "'Nunito', -apple-system, 'PingFang SC', sans-serif"
    static let openSansStack = "'Open Sans', -apple-system, 'PingFang SC', sans-serif"
    static let rubikStack = "'Rubik', -apple-system, 'PingFang SC', sans-serif"

    static let scheme = "wikiggfont"

    static var base64Cache: [String: String] = [:]
    private static let maxCustomBytes = 12 * 1024 * 1024

    static func stack(for choice: FontChoice, customFonts: [CustomFont]) -> String? {
        switch choice.raw {
        case "inherit": return nil
        case "nunito": return nunitoStack
        case "opensans": return openSansStack
        case "rubik": return rubikStack
        case "sans": return sansStack
        case "serif": return serifStack
        case "system": return systemStack
        default:
            if let id = choice.customID,
               let font = customFonts.first(where: { $0.id == id }) {
                return "'\(font.familyName)', -apple-system, 'PingFang SC', sans-serif"
            }
            return nil
        }
    }

    // MARK: 需要注入哪些字体

    private static func needed(settings: FontSettings, customFonts: [CustomFont]) -> (assets: [FontAsset], customIDs: [UUID]) {
        var keys = Set<String>()
        var customs: [UUID] = []

        func collect(_ choice: FontChoice) {
            switch choice.raw {
            case "nunito": keys.insert("nunito")
            case "opensans": keys.insert("opensans")
            case "rubik": keys.insert("rubik")
            case "sans": keys.insert("notosanssc")
            case "serif": keys.insert("notoserifsc")
            default:
                if let id = choice.customID,
                   customFonts.contains(where: { $0.id == id }),
                   !customs.contains(id) {
                    customs.append(id)
                }
            }
        }

        collect(settings.heading)
        collect(settings.body)

        switch settings.mode {
        case .site:
            keys.formUnion(["nunito", "opensans", "rubik"])
        case .sans:
            keys.insert("notosanssc")
        case .serif:
            keys.insert("notoserifsc")
        case .system:
            break
        }

        var assets: [FontAsset] = []
        for asset in latinAssets + [sansSC, serifSC] where keys.contains(asset.key) {
            assets.append(asset)
        }
        return (assets, customs)
    }

    // MARK: base64

    private static func base64(for asset: FontAsset) -> String? {
        if let cached = base64Cache[asset.key] { return cached }
        guard let data = bundledData(named: asset.file), !data.isEmpty else { return nil }
        let text = data.base64EncodedString()
        base64Cache[asset.key] = text
        return text
    }

    private static func base64(forCustom font: CustomFont) -> (String, String, String)? {
        if let cached = base64Cache["custom:" + font.id.uuidString] {
            return (cached, mime(for: font.fileName), format(for: font.fileName))
        }
        let url = CustomFontStore.directory.appendingPathComponent(font.fileName)
        guard let data = try? Data(contentsOf: url), !data.isEmpty, data.count <= maxCustomBytes else {
            return nil
        }
        let text = data.base64EncodedString()
        base64Cache["custom:" + font.id.uuidString] = text
        return (text, mime(for: font.fileName), format(for: font.fileName))
    }

    static func mime(for file: String) -> String {
        switch (file as NSString).pathExtension.lowercased() {
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "otf": return "font/otf"
        default: return "font/ttf"
        }
    }

    static func format(for file: String) -> String {
        switch (file as NSString).pathExtension.lowercased() {
        case "woff2": return "woff2"
        case "woff": return "woff"
        case "otf": return "opentype"
        default: return "truetype"
        }
    }

    static func bundledData(named file: String) -> Data? {
        let base = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        if let url = Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "Fonts") {
            return try? Data(contentsOf: url)
        }
        if let url = Bundle.main.url(forResource: base, withExtension: ext) {
            return try? Data(contentsOf: url)
        }
        return nil
    }

    // MARK: CSS

    static func fontFaceCSS(settings: FontSettings, customFonts: [CustomFont]) -> String {
        var css = ""
        let plan = needed(settings: settings, customFonts: customFonts)

        for asset in plan.assets {
            guard let encoded = base64(for: asset) else { continue }
            css += "@font-face{font-family:'\(asset.family)';"
            css += "src:url(data:\(asset.mime);base64,\(encoded)) format('\(asset.format)');"
            css += "font-weight:\(asset.weight);font-style:normal;font-display:swap;}\n"
        }

        for id in plan.customIDs {
            guard let font = customFonts.first(where: { $0.id == id }) else { continue }
            let ext = (font.fileName as NSString).pathExtension.lowercased()
            css += "@font-face{font-family:'\(font.familyName)';"
            css += "src:url('\(FontCatalog.scheme)://custom/\(font.fileName)') format('\(FontCatalog.format(for: ext))'),"
            css += "local('\(font.name)');"
            css += "font-weight:100 900;font-style:normal;font-display:swap;}\n"
        }

        return css
    }

    static func css(for settings: FontSettings, customFonts: [CustomFont]) -> String {
        var css = fontFaceCSS(settings: settings, customFonts: customFonts)

        let percent = Int((settings.scale * 100).rounded())
        if percent != 100 {
            css += "html{-webkit-text-size-adjust:\(percent)% !important;}\n"
        }

        var bodyChoice = settings.body
        if bodyChoice == .inherit {
            switch settings.mode {
            case .site: break
            case .sans: bodyChoice = .sans
            case .serif: bodyChoice = .serif
            case .system: bodyChoice = .system
            }
        }

        if let stack = stack(for: bodyChoice, customFonts: customFonts) {
            css += """
            html, body,
            .mw-parser-output, .mw-parser-output p, .mw-parser-output li, .mw-parser-output dd,
            .mw-parser-output td, .mw-parser-output th, .mw-parser-output blockquote,
            .mw-body-content, #content, #mw-content-text, .vector-body, #firstHeading {
              font-family: \(stack) !important;
            }
            pre, code, kbd, samp, .mw-highlight, .mw-highlight pre { font-family: ui-monospace, Menlo, monospace !important; }
            """
        }

        if let stack = stack(for: settings.heading, customFonts: customFonts) {
            css += """
            h1, h2, h3, h4, h5, h6, #firstHeading, .mw-headline, .vector-menu-heading {
              font-family: \(stack) !important;
            }
            """
        }

        return css
    }

    static func families(settings: FontSettings, customFonts: [CustomFont]) -> [String] {
        var names: [String] = []
        let plan = needed(settings: settings, customFonts: customFonts)
        for asset in plan.assets { names.append(asset.family) }
        for id in plan.customIDs {
            if let font = customFonts.first(where: { $0.id == id }) {
                names.append(font.familyName)
            }
        }
        return names
    }

    static func checkScript(families: [String]) -> String {
        let literal: String
        if let data = try? JSONEncoder().encode(families),
           let text = String(data: data, encoding: .utf8) {
            literal = text
        } else {
            literal = "[]"
        }
        return """
        (function(){
          var fams = \(literal);
          if (!document.fonts || !fams.length) { return; }
          var out = [];
          var pending = fams.length;
          fams.forEach(function(f){
            document.fonts.load('16px "' + f + '"').then(function(){
              var ok = document.fonts.check('16px "' + f + '"');
              out.push(f + (ok ? ' ✓' : ' ✗'));
            }).catch(function(){
              out.push(f + ' ✗');
            }).then(function(){
              pending -= 1;
              if (pending === 0) {
                try {
                  window.webkit.messageHandlers.wikigg.postMessage({ type: 'fontcheck', summary: out.join(' · ') });
                } catch (e) {}
              }
            });
          });
        })();
        """
    }

    static func injectionScript(css: String) -> String {
        let literal = jsString(css)
        return """
        (function(){
          var id='wikigg-font';
          var old=document.getElementById(id);
          if(old){old.remove();}
          var style=document.createElement('style');
          style.id=id;
          style.textContent=\(literal);
          (document.head || document.documentElement).appendChild(style);
        })();
        """
    }

    static func jsString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let text = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return text
    }
}

// MARK: - 本地字体协议（自定义字体流式读取）

final class FontSchemeHandler: NSObject, WKURLSchemeHandler {

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(NSError(domain: "WikiGGFont", code: -1))
            return
        }
        let file = url.lastPathComponent
        let isCustom = (url.host ?? "") == "custom"

        let data: Data?
        if isCustom {
            data = try? Data(contentsOf: CustomFontStore.directory.appendingPathComponent(file))
        } else {
            data = FontCatalog.bundledData(named: file)
        }

        guard let payload = data, !payload.isEmpty else {
            urlSchemeTask.didFailWithError(NSError(domain: "WikiGGFont", code: -2))
            return
        }

        let mime = FontCatalog.mime(for: file)
        let response = URLResponse(url: url,
                                   mimeType: mime,
                                   expectedContentLength: payload.count,
                                   textEncodingName: nil)
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(payload)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}

// MARK: - 自定义字体目录

enum CustomFontStore {
    static var directory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Fonts", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func remove(fileName: String) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(fileName))
    }
}
