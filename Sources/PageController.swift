import UIKit
import WebKit
import Combine

// MARK: - 页面状态

enum PageState: Equatable {
    case idle
    case loading
    case ready
    case challenge
    case failed(String)

    var isBlocking: Bool {
        switch self {
        case .challenge, .failed: return true
        default: return false
        }
    }
}

final class PageController: NSObject, ObservableObject {

    let site: Site
    private(set) var webView: WKWebView!

    @Published var pageTitle: String = ""
    @Published var currentURL: String = ""
    @Published var progress: Double = 0
    @Published var isLoading: Bool = false
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var loadFailed: Bool = false
    @Published var state: PageState = .idle

    var hideBanners: Bool
    var desktopUA: Bool
    var openExternalInApp: Bool
    var fontSettings: FontSettings
    var customFonts: [CustomFont]

    var onFinish: ((String, String) -> Void)?
    var onFontCheck: ((String) -> Void)?
    private let fontHandler = FontSchemeHandler()
    var onImage: ((URL) -> Void)?

    private let startURLString: String?
    private var hasLoaded = false
    private var observers: [NSKeyValueObservation] = []
    private var watchdog: DispatchWorkItem?
    private var probeAttempt = 0

    // 完整 Safari UA：Cloudflare 才会按正常浏览器放行
    static let mobileSafariUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Mobile/15E148 Safari/604.1"
    static let desktopSafariUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Safari/605.1.15"

    init(site: Site, settings: AppSettings, customFonts: [CustomFont], startURL: String? = nil) {
        self.site = site
        self.startURLString = startURL
        self.hideBanners = settings.hideBanners
        self.desktopUA = settings.desktopUserAgent
        self.openExternalInApp = settings.openExternalInApp
        self.fontSettings = settings.font
        self.customFonts = customFonts
        super.init()

        let conf = WKWebViewConfiguration()
        conf.allowsInlineMediaPlayback = true
        conf.defaultWebpagePreferences.allowsContentJavaScript = true
        conf.websiteDataStore = .default()
        if #available(iOS 14.0, *) {
            conf.defaultWebpagePreferences.preferredContentMode = settings.desktopUserAgent ? .desktop : .mobile
        }

        conf.setURLSchemeHandler(fontHandler, forURLScheme: FontCatalog.scheme)

        let userController = WKUserContentController()
        userController.add(self, name: "wikigg")
        let imageJS = WKUserScript(source: PageController.longPressScript,
                                   injectionTime: .atDocumentEnd,
                                   forMainFrameOnly: false)
        userController.addUserScript(imageJS)

        let fontCSS = FontCatalog.css(for: settings.font, customFonts: customFonts)
        let fontJS = WKUserScript(source: FontCatalog.injectionScript(css: fontCSS),
                                  injectionTime: .atDocumentEnd,
                                  forMainFrameOnly: true)
        userController.addUserScript(fontJS)

        conf.userContentController = userController

        let view = WKWebView(frame: .zero, configuration: conf)
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = true
        view.allowsLinkPreview = true
        view.scrollView.contentInsetAdjustmentBehavior = .automatic
        view.customUserAgent = settings.desktopUserAgent
            ? PageController.desktopSafariUA
            : PageController.mobileSafariUA

        let refresh = UIRefreshControl()
        refresh.tintColor = UIColor(hexString: site.accentHex)
        refresh.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        view.scrollView.refreshControl = refresh

        self.webView = view
        observe()
    }

    // MARK: - KVO

    private func observe() {
        observers.append(webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
            DispatchQueue.main.async { self?.progress = view.estimatedProgress }
        })
        observers.append(webView.observe(\.title, options: [.new]) { [weak self] view, _ in
            DispatchQueue.main.async {
                if let t = view.title, !t.isEmpty { self?.pageTitle = t }
            }
        })
        observers.append(webView.observe(\.url, options: [.new]) { [weak self] view, _ in
            DispatchQueue.main.async {
                if let u = view.url?.absoluteString { self?.currentURL = u }
            }
        })
        observers.append(webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
            DispatchQueue.main.async { self?.canGoBack = view.canGoBack }
        })
        observers.append(webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
            DispatchQueue.main.async { self?.canGoForward = view.canGoForward }
        })
        observers.append(webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
            DispatchQueue.main.async { self?.isLoading = view.isLoading }
        })
    }

    // MARK: - 操作

    func loadIfNeeded() {
        guard !hasLoaded else { return }
        hasLoaded = true
        state = .loading
        webView.load(URLRequest(url: initialURL()))
    }

    private func initialURL() -> URL {
        if let raw = startURLString,
           let url = URL(string: raw),
           (url.host ?? "").lowercased() == site.host.lowercased() {
            return url
        }
        return site.homeURL ?? URL(string: "https://" + site.host)!
    }

    func load(urlString: String) {
        guard let url = URL(string: urlString) else { return }
        hasLoaded = true
        state = .loading
        webView.load(URLRequest(url: url))
    }

    func reload() {
        state = .loading
        probeAttempt = 0
        if let url = webView.url {
            webView.load(URLRequest(url: url))
        } else {
            loadIfNeeded()
        }
    }

    func stop() { webView.stopLoading() }

    func goBack() {
        if webView.canGoBack { webView.goBack() }
    }

    func goForward() {
        if webView.canGoForward { webView.goForward() }
    }

    func scrollToTop() {
        webView.scrollView.setContentOffset(.zero, animated: true)
    }

    @objc private func handleRefresh() {
        webView.reload()
    }

    func endRefresh() {
        webView.scrollView.refreshControl?.endRefreshing()
    }

    // MARK: - 搜索

    func searchURL(for keyword: String) -> String? {
        let escaped = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? keyword
        return "https://" + site.host + "/wiki/Special:Search?search=" + escaped
    }

    // MARK: - PDF

    func exportPDF(completion: @escaping (Data?) -> Void) {
        let config = WKPDFConfiguration()
        webView.createPDF(configuration: config) { result in
            switch result {
            case .success(let data): completion(data)
            case .failure: completion(nil)
            }
        }
    }

    // MARK: - 设置

    func apply(settings: AppSettings, customFonts: [CustomFont]) {
        openExternalInApp = settings.openExternalInApp
        self.customFonts = customFonts

        if fontSettings != settings.font {
            fontSettings = settings.font
            applyFonts()
        }

        if desktopUA != settings.desktopUserAgent {
            desktopUA = settings.desktopUserAgent
            if #available(iOS 14.0, *) {
                webView.configuration.defaultWebpagePreferences.preferredContentMode = desktopUA ? .desktop : .mobile
            }
            webView.customUserAgent = desktopUA
                ? PageController.desktopSafariUA
                : PageController.mobileSafariUA
            if webView.url != nil { reload() }
        }

        if hideBanners != settings.hideBanners {
            hideBanners = settings.hideBanners
            setBanners(hidden: hideBanners)
        }
    }

    func applyFonts() {
        let css = FontCatalog.css(for: fontSettings, customFonts: customFonts)
        webView.evaluateJavaScript(FontCatalog.injectionScript(css: css)) { [weak self] _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self?.runFontCheck()
            }
        }
    }

    func runFontCheck() {
        let families = FontCatalog.families(settings: fontSettings, customFonts: customFonts)
        guard !families.isEmpty else {
            onFontCheck?("未使用自定义字体")
            return
        }
        webView.evaluateJavaScript(FontCatalog.checkScript(families: families), completionHandler: nil)
    }

    func setBanners(hidden: Bool) {
        if hidden {
            webView.evaluateJavaScript(PageController.bannerScript, completionHandler: nil)
        } else {
            webView.evaluateJavaScript("(function(){var e=document.getElementById('wikigg-hide');if(e){e.remove();}})();", completionHandler: nil)
        }
    }

    // MARK: - 页面探测

    private func finishReady() {
        state = .ready
        if let title = webView.title, !title.isEmpty {
            pageTitle = title
        } else {
            pageTitle = site.name
        }
        if let url = webView.url?.absoluteString {
            currentURL = url
        }
        onFinish?(pageTitle, currentURL)
        runFontCheck()
    }

    private func armWatchdog() {
        watchdog?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            if self.state == .loading || self.state == .idle {
                self.probePage(attempt: 0)
            }
        }
        watchdog = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: work)
    }

    private func probePage(attempt: Int) {
        probeAttempt = attempt
        let js = "(function(){try{var b=document.body?document.body.innerText:'';return (document.title||'')+'\\u0001'+String(b.length);}catch(e){return '';}})()"
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if self.webView.isLoading && attempt < 10 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        self.probePage(attempt: attempt + 1)
                    }
                    return
                }
                guard let raw = result as? String else {
                    self.finishReady()
                    return
                }
                let parts = raw.components(separatedBy: "\u{0001}")
                let title = parts.first ?? ""
                let length = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
                let lower = title.lowercased()

                let isChallenge = lower.contains("just a second") || lower.contains("attention required")
                let isBlank = title.isEmpty && length == 0

                if isChallenge || isBlank {
                    self.state = .challenge
                    if attempt < 4 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                            self.probePage(attempt: attempt + 1)
                        }
                    }
                } else {
                    self.finishReady()
                }
            }
        }
    }

    // MARK: - 脚本

    static let longPressScript = """
    (function(){
      var timer = null;
      function clear(){ if (timer) { clearTimeout(timer); timer = null; } }
      function fire(img){
        try {
          window.webkit.messageHandlers.wikigg.postMessage({
            type: 'image',
            src: img.currentSrc || img.src || '',
            alt: img.alt || ''
          });
        } catch (e) {}
      }
      document.addEventListener('touchstart', function(e){
        var t = e.target;
        if (t && t.tagName === 'IMG') {
          clear();
          timer = setTimeout(function(){ fire(t); }, 600);
        }
      }, true);
      document.addEventListener('touchend', clear, true);
      document.addEventListener('touchmove', clear, true);
      document.addEventListener('touchcancel', clear, true);
    })();
    """

    static let bannerScript = """
    (function(){
      if (document.getElementById('wikigg-hide')) { return; }
      var style = document.createElement('style');
      style.id = 'wikigg-hide';
      style.textContent = `
        #gg-banner, .gg-banner, #wiki-gg-banner, .wiki-gg-banner, .wikigg-banner,
        #gg-promo, .gg-promo, .gg-ad, #gg-ad,
        .ad-slot, .ad-banner, .adsbygoogle, ins.adsbygoogle,
        #ad-top, #ad-bottom, .ad-container, .ads-container,
        .fan-content-policy, #fan-content-policy,
        div[id^="ad-"], div[class*="banner-ad"] { display: none !important; }
      `;
      (document.head || document.documentElement).appendChild(style);
    })();
    """
}

// MARK: - 导航

extension PageController: WKNavigationDelegate {

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loadFailed = false
        isLoading = true
        progress = 0
        if state != .loading { state = .loading }
        armWatchdog()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        endRefresh()
        progress = 1
        watchdog?.cancel()
        probePage(attempt: 0)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        endRefresh()
        reportFailure(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        endRefresh()
        reportFailure(error)
    }

    private func reportFailure(_ error: Error) {
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled { return }
        if ns.domain == "WebKitErrorDomain" { return }
        loadFailed = true
        let reason: String
        switch ns.code {
        case NSURLErrorNotConnectedToInternet: reason = "设备未联网"
        case NSURLErrorTimedOut: reason = "连接超时，该域名可能被网络拦截"
        case NSURLErrorCannotFindHost: reason = "域名解析失败"
        case NSURLErrorCannotConnectToHost: reason = "无法连接到服务器"
        case NSURLErrorSecureConnectionFailed, NSURLErrorServerCertificateUntrusted:
            reason = "TLS 证书校验失败，疑似被中间拦截"
        case NSURLErrorNetworkConnectionLost: reason = "连接被中断"
        default: reason = ns.localizedDescription
        }
        state = .failed("\(reason)\n（\(ns.domain) \(ns.code)）")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = (url.scheme ?? "").lowercased()
        if scheme != "http" && scheme != "https" {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }
        let host = (url.host ?? "").lowercased()
        let sameSite = host == site.host.lowercased() || host.hasSuffix(".wiki.gg") || host == "wiki.gg"
        if !sameSite && !openExternalInApp && navigationAction.navigationType == .linkActivated {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if let http = navigationResponse.response as? HTTPURLResponse, http.statusCode == 403 {
            let mitigated = http.value(forHTTPHeaderField: "cf-mitigated") ?? ""
            if mitigated.lowercased() == "challenge" {
                DispatchQueue.main.async { [weak self] in
                    self?.state = .challenge
                }
            }
        }
        decisionHandler(.allow)
    }
}

// MARK: - 弹窗 / 新窗口

extension PageController: WKUIDelegate {

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void) {
        showAlert(title: nil, message: message, completion: completionHandler)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
        topViewController()?.present(alert, animated: true)
    }

    private func showAlert(title: String?, message: String, completion: @escaping () -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completion() })
        topViewController()?.present(alert, animated: true)
    }

    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
        guard let windowScene = scenes.first as? UIWindowScene else { return nil }
        var top = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

// MARK: - 图片消息

extension PageController: WKScriptMessageHandler {

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        if type == "fontcheck" {
            if let summary = body["summary"] as? String {
                DispatchQueue.main.async { self.onFontCheck?(summary) }
            }
            return
        }
        guard type == "image",
              let src = body["src"] as? String,
              let url = URL(string: src) else { return }
        if url.scheme == "data" || url.scheme == "blob" { return }
        onImage?(url)
    }
}
