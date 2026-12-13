import SwiftUI
import WebKit

// MARK: - 引擎（每站点一个会话，切换保留进度与前进后退栈）

final class WebEngine: ObservableObject {

    @Published private(set) var controllers: [UUID: PageController] = [:]

    func sync(sites: [Site],
              settings: AppSettings,
              customFonts: [CustomFont],
              startURLs: [String: String],
              onFinish: @escaping (UUID, String, String, String) -> Void,
              onImage: @escaping (URL) -> Void,
              onFontCheck: @escaping (String) -> Void) {
        var next: [UUID: PageController] = [:]
        for site in sites {
            if let existing = controllers[site.id] {
                next[site.id] = existing
            } else {
                next[site.id] = PageController(site: site,
                                               settings: settings,
                                               customFonts: customFonts,
                                               startURL: startURLs[site.id.uuidString])
            }
        }

        for site in sites {
            guard let controller = next[site.id] else { continue }
            let host = site.host
            let siteID = site.id
            controller.onFinish = { title, url in
                onFinish(siteID, title, url, host)
            }
            controller.onImage = onImage
            controller.onFontCheck = onFontCheck
        }

        if next.keys.sorted(by: { $0.uuidString < $1.uuidString }) != controllers.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
            controllers = next
        } else {
            controllers = next
        }
    }

    func apply(settings: AppSettings, customFonts: [CustomFont]) {
        for controller in controllers.values {
            controller.apply(settings: settings, customFonts: customFonts)
        }
    }

    func controller(for id: UUID?) -> PageController? {
        guard let id = id else { return nil }
        return controllers[id]
    }
}

// MARK: - WKWebView 承载

struct WebHost: UIViewRepresentable {
    let controller: PageController

    func makeUIView(context: Context) -> WKWebView {
        controller.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
