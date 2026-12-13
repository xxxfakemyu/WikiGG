import SwiftUI
import WebKit

enum TopMenuAction {
    case favorite, pdf, share, safari, reload, library, sites, settings
    case langZH, langEN
}

struct SheetRoute: Identifiable {
    enum Kind: String {
        case sites, library, settings, search, addSite
    }
    let id = UUID()
    let kind: Kind
}

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var engine = WebEngine()

    @State private var selectedID: UUID?
    @State private var route: SheetRoute?
    @State private var toastText: String?
    @State private var toastWork: DispatchWorkItem?

    private var selectedSite: Site? {
        store.sites.first { $0.id == selectedID }
    }

    private var selectedController: PageController? {
        engine.controller(for: selectedID)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let site = selectedSite, let controller = selectedController {
                TopBar(controller: controller,
                       site: site,
                       onSites: { route = SheetRoute(kind: .sites) },
                       onSearch: { route = SheetRoute(kind: .search) },
                       onMenu: handle)
                Divider()
                ZStack {
                    Color(UIColor.systemBackground)
                    ForEach(store.sites) { item in
                        if let view = engine.controllers[item.id] {
                            WebHost(controller: view)
                                .opacity(item.id == selectedID ? 1 : 0)
                                .allowsHitTesting(item.id == selectedID)
                        }
                    }
                    PageStatusOverlay(controller: controller, site: site)
                }
                Divider()
                BottomBar(controller: controller,
                          sites: store.sites,
                          selectedID: selectedID,
                          onSelect: select,
                          onAdd: { route = SheetRoute(kind: .addSite) })
            } else {
                Spacer()
                ProgressView()
                Spacer()
            }
        }
        .overlay(alignment: .bottom) {
            if let text = toastText {
                Text(text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.black.opacity(0.78)))
                    .padding(.bottom, 70)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: toastText)
        .onAppear { bootstrap() }
        .onChange(of: store.sites) { _ in sync() }
        .onChange(of: store.settings) { newValue in
            engine.apply(settings: newValue, customFonts: store.customFonts)
        }
        .onChange(of: store.customFonts) { _ in
            engine.apply(settings: store.settings, customFonts: store.customFonts)
        }
        .sheet(item: $route) { item in
            switch item.kind {
            case .sites:
                SitesView().environmentObject(store)
            case .library:
                LibraryView(onOpen: open).environmentObject(store)
            case .settings:
                SettingsView().environmentObject(store)
            case .search:
                if let controller = selectedController {
                    SearchSheet(controller: controller)
                }
            case .addSite:
                SiteEditorView(editing: nil) { site in
                    store.addSite(site)
                    select(site)
                }
            }
        }
    }

    // MARK: - 生命周期

    private func bootstrap() {
        if selectedID == nil {
            selectedID = store.sites.first?.id
        }
        sync()
        selectedController?.loadIfNeeded()
    }

    private func sync() {
        engine.sync(sites: store.sites,
                    settings: store.settings,
                    customFonts: store.customFonts,
                    startURLs: startURLMap(),
                    onFinish: { id, title, url, host in
                        store.addHistory(title: title, url: url, host: host)
                        store.setLastURL(id, url: url)
                    },
                    onImage: { url in
                        shareImage(url)
                    },
                    onFontCheck: { summary in
                        store.fontCheckSummary = summary
                    })
    }

    private func startURLMap() -> [String: String] {
        guard store.settings.resumeLastPage else { return [:] }
        var map: [String: String] = [:]
        for site in store.sites {
            if let url = store.lastURL(for: site.id) {
                map[site.id.uuidString] = url
            }
        }
        return map
    }

    private func select(_ site: Site) {
        selectedID = site.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            engine.controller(for: site.id)?.loadIfNeeded()
        }
    }

    private func open(_ urlString: String) {
        route = nil
        guard let url = URL(string: urlString) else { return }
        let host = (url.host ?? "").lowercased()
        if let site = store.sites.first(where: { $0.host.lowercased() == host }) {
            selectedID = site.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                engine.controller(for: site.id)?.load(urlString: urlString)
            }
        } else {
            selectedController?.load(urlString: urlString)
        }
    }

    // MARK: - 菜单

    private func handle(_ action: TopMenuAction) {
        guard let site = selectedSite, let controller = selectedController else { return }
        switch action {
        case .favorite:
            let added = store.toggleFavorite(title: controller.pageTitle,
                                             url: controller.currentURL,
                                             host: site.host)
            flash(added ? "已收藏" : "已取消收藏")

        case .pdf:
            controller.exportPDF { data in
                DispatchQueue.main.async {
                    guard let data = data else {
                        flash("导出失败，请等页面加载完成")
                        return
                    }
                    let title = controller.pageTitle.isEmpty ? site.name : controller.pageTitle
                    let name = store.savePDF(data, title: title)
                    let url = controller.currentURL
                    if !store.isFavorite(url: url) {
                        store.toggleFavorite(title: title, url: url, host: site.host)
                    }
                    store.attachPDF(name, to: url)
                    flash("已存为 PDF，可离线阅读")
                }
            }

        case .share:
            if let url = URL(string: controller.currentURL) {
                SharePresenter.present(items: [url])
            }

        case .safari:
            if let url = URL(string: controller.currentURL) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }

        case .reload:
            controller.reload()

        case .library:
            route = SheetRoute(kind: .library)

        case .sites:
            route = SheetRoute(kind: .sites)

        case .settings:
            route = SheetRoute(kind: .settings)

        case .langZH:
            controller.load(urlString: "https://" + site.host + "/zh")

        case .langEN:
            controller.load(urlString: "https://" + site.host + "/")
        }
    }

    private func shareImage(_ url: URL) {
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data = data else {
                DispatchQueue.main.async { flash("图片获取失败") }
                return
            }
            let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent("wikigg-\(UUID().uuidString).\(ext)")
            try? data.write(to: tmp)
            DispatchQueue.main.async {
                SharePresenter.present(items: [tmp])
            }
        }.resume()
    }

    private func flash(_ text: String) {
        toastWork?.cancel()
        toastText = text
        let work = DispatchWorkItem { toastText = nil }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }
}

// MARK: - 顶栏

struct TopBar: View {
    @ObservedObject var controller: PageController
    @EnvironmentObject var store: AppStore
    let site: Site
    var onSites: () -> Void
    var onSearch: () -> Void
    var onMenu: (TopMenuAction) -> Void

    private var isFavorite: Bool {
        store.isFavorite(url: controller.currentURL)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onSites) {
                    HStack(spacing: 5) {
                        ZStack {
                            Circle().fill(site.accent)
                            Text(site.glyph)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 20, height: 20)

                        Text(site.name)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.secondary)
                    }
                    .foregroundColor(.primary)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 6)

                Text(controller.pageTitle.isEmpty ? site.name : controller.pageTitle)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                Button(action: onSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                }
                .buttonStyle(.plain)

                Menu {
                    Button { onMenu(.favorite) } label: {
                        Label(isFavorite ? "取消收藏" : "收藏本页",
                              systemImage: isFavorite ? "star.slash" : "star")
                    }
                    Button { onMenu(.pdf) } label: {
                        Label("存为 PDF（离线）", systemImage: "doc.richtext")
                    }
                    Button { onMenu(.share) } label: {
                        Label("分享本页", systemImage: "square.and.arrow.up")
                    }
                    Button { onMenu(.safari) } label: {
                        Label("在 Safari 打开", systemImage: "safari")
                    }
                    Divider()
                    Button { onMenu(.langZH) } label: {
                        Label("中文首页（/zh）", systemImage: "character.book.closed")
                    }
                    Button { onMenu(.langEN) } label: {
                        Label("English 首页", systemImage: "globe")
                    }
                    Divider()
                    Button { onMenu(.library) } label: {
                        Label("收藏与历史", systemImage: "bookmark")
                    }
                    Button { onMenu(.sites) } label: {
                        Label("站点管理", systemImage: "square.grid.2x2")
                    }
                    Button { onMenu(.reload) } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }
                    Divider()
                    Button { onMenu(.settings) } label: {
                        Label("设置", systemImage: "gearshape")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 17, weight: .medium))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Color.clear
                    Rectangle()
                        .fill(site.accent)
                        .frame(width: geo.size.width * CGFloat(min(max(controller.progress, 0), 1)), height: 2)
                }
            }
            .frame(height: 2)
            .opacity(controller.isLoading ? 1 : 0)
        }
        .background(Color(UIColor.secondarySystemBackground))
    }
}

// MARK: - 底栏

struct BottomBar: View {
    @ObservedObject var controller: PageController
    let sites: [Site]
    let selectedID: UUID?
    var onSelect: (Site) -> Void
    var onAdd: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                Button { controller.goBack() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .disabled(!controller.canGoBack)
                .opacity(controller.canGoBack ? 1 : 0.28)

                Button { controller.goForward() } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .disabled(!controller.canGoForward)
                .opacity(controller.canGoForward ? 1 : 0.28)
            }
            .foregroundColor(.primary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(sites) { site in
                        Button {
                            onSelect(site)
                        } label: {
                            Text(site.glyph)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(site.accent))
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary.opacity(site.id == selectedID ? 0.55 : 0), lineWidth: 2)
                                        .padding(-3)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 7)
                .padding(.horizontal, 2)
            }

            Button(action: onAdd) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .background(Color(UIColor.secondarySystemBackground))
    }
}


// MARK: - 加载状态浮层（验证 / 失败）

struct PageStatusOverlay: View {
    @ObservedObject var controller: PageController
    let site: Site
    @State private var copied = false

    var body: some View {
        if controller.state == .challenge {
            card(icon: "hand.raised.fill",
                 tint: .orange,
                 title: "站点正在人机验证",
                 message: "wiki.gg 前面有 Cloudflare 验证，正常几秒内会自动通过。如果一直停在这里，点「用 Safari 打开」。",
                 showSpinner: true)
        } else if case .failed(let reason) = controller.state {
            card(icon: "exclamationmark.triangle.fill",
                 tint: .red,
                 title: "打不开这个页面",
                 message: reason,
                 showSpinner: false)
        } else {
            EmptyView()
        }
    }

    private func card(icon: String, tint: Color, title: String, message: String, showSpinner: Bool) -> some View {
        ZStack {
            Color(UIColor.systemBackground).opacity(0.97)

            VStack(spacing: 14) {
                ZStack {
                    Circle().fill(tint.opacity(0.14)).frame(width: 56, height: 56)
                    Image(systemName: icon)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(tint)
                }

                Text(title)
                    .font(.system(size: 16, weight: .semibold))

                Text(message)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if showSpinner {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("等待验证通过…")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 2)
                }

                HStack(spacing: 8) {
                    actionButton("重试", tint: site.accent) {
                        controller.reload()
                    }
                    actionButton("用 Safari 打开", tint: .blue) {
                        openInSafari()
                    }
                    actionButton(copied ? "已复制" : "复制链接", tint: .gray) {
                        UIPasteboard.general.string = controller.currentURL.isEmpty ? "https://" + site.host : controller.currentURL
                        copied = true
                    }
                }
                .padding(.top, 4)
            }
            .padding(22)
            .frame(maxWidth: 320)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color(UIColor.secondarySystemBackground)))
            .shadow(color: Color.black.opacity(0.12), radius: 18, y: 8)
            .padding(.horizontal, 24)
            .padding(.bottom, 30)
        }
    }

    private func actionButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(tint)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Capsule().fill(tint.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    private func openInSafari() {
        let raw = controller.currentURL.isEmpty ? "https://" + site.host : controller.currentURL
        if let url = URL(string: raw) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }
}
