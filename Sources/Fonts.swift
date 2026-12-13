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
        case .site: return "不改站点排版，只把站点的网页字体换成本地内置，省流量、防加载失败"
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

// MARK: - 内置字体表

struct BundledFont {
    let family: String
    let file: String
    let weightRange: String
}

enum FontCatalog {

    static let bundled: [BundledFont] = [
        BundledFont(family: "Nunito", file: "nunito.woff2", weightRange: "200 1000"),
        BundledFont(family: "Open Sans", file: "opensans.woff2", weightRange: "300 800"),
        BundledFont(family: "Rubik", file: "rubik.woff2", weightRange: "300 900"),
        BundledFont(family: "Noto Sans SC", file: "notosanssc.woff2", weightRange: "100 900"),
        BundledFont(family: "Noto Serif SC", file: "notoserifsc.woff2", weightRange: "200 900")
    ]

    static let scheme = "wikiggfont"

    static let sansStack = "'Noto Sans SC', -apple-system, 'PingFang SC', 'Helvetica Neue', sans-serif"
    static let serifStack = "'Noto Serif SC', 'Songti SC', 'STSong', serif"
    static let systemStack = "-apple-system, 'PingFang SC', system-ui, -apple-system-body, sans-serif"
    static let nunitoStack = "'Nunito', -apple-system, 'PingFang SC', sans-serif"
    static let openSansStack = "'Open Sans', -apple-system, 'PingFang SC', sans-serif"
    static let rubikStack = "'Rubik', -apple-system, 'PingFang SC', sans-serif"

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

    static func fontFaceCSS(customFonts: [CustomFont]) -> String {
        var css = ""
        for font in bundled {
            css += "@font-face{font-family:'\(font.family)';src:url('\(scheme)://local/\(font.file)') format('woff2');"
            css += "font-weight:\(font.weightRange);font-style:normal;font-display:swap;}\n"
        }
        for font in customFonts {
            let ext = (font.fileName as NSString).pathExtension.lowercased()
            let format: String
            switch ext {
            case "woff2": format = "woff2"
            case "woff": format = "woff"
            case "otf": format = "opentype"
            default: format = "truetype"
            }
            css += "@font-face{font-family:'\(font.familyName)';src:url('\(scheme)://custom/\(font.fileName)') format('\(format)');"
            css += "font-weight:100 900;font-style:normal;font-display:swap;}\n"
        }
        return css
    }

    static func css(for settings: FontSettings, customFonts: [CustomFont]) -> String {
        var css = fontFaceCSS(customFonts: customFonts)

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

    static func bundledData(named file: String) -> Data? {
        let base = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        if let url = Bundle.main.url(forResource: base, withExtension: ext) {
            return try? Data(contentsOf: url)
        }
        if let url = Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "Fonts") {
            return try? Data(contentsOf: url)
        }
        return nil
    }

    static func mime(for file: String) -> String {
        switch (file as NSString).pathExtension.lowercased() {
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "otf": return "font/otf"
        default: return "font/ttf"
        }
    }
}

// MARK: - 本地字体协议

final class FontSchemeHandler: NSObject, WKURLSchemeHandler {

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(NSError(domain: "WikiGGFont", code: -1))
            return
        }
        let file = url.lastPathComponent
        let isCustom = (url.host ?? "") == "custom"

        var data: Data?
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
        let headers = [
            "Content-Type": mime,
            "Content-Length": "\(payload.count)",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "public, max-age=31536000"
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: "HTTP/1.1",
                                             headerFields: headers) else {
            urlSchemeTask.didFailWithError(NSError(domain: "WikiGGFont", code: -3))
            return
        }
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
