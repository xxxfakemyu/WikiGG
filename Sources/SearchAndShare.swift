import SwiftUI
import UIKit
import QuickLook

// MARK: - 搜索

struct SearchSheet: View {
    @ObservedObject var controller: PageController
    @Environment(\.presentationMode) private var presentationMode
    @State private var keyword = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField("搜索 " + controller.site.name, text: $keyword)
                            .focused($focused)
                            .submitLabel(.search)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .onSubmit { search() }
                        if !keyword.isEmpty {
                            Button {
                                keyword = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(UIColor.tertiarySystemBackground)))

                    Button("搜索") { search() }
                        .disabled(keyword.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(14)

                List {
                    Section {
                        Button { openPath("/wiki/Special:Random") } label: {
                            Label("随机页面", systemImage: "shuffle")
                        }
                        Button { openPath("/") } label: {
                            Label("回到首页", systemImage: "house")
                        }
                        Button { openPath("/zh") } label: {
                            Label("中文首页（/zh）", systemImage: "character.book.closed")
                        }
                        Button { openPath("/wiki/Special:AllPages") } label: {
                            Label("全部页面", systemImage: "list.bullet")
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationTitle("搜索")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { presentationMode.wrappedValue.dismiss() }
                }
            }
            .onAppear { focused = true }
        }
        .navigationViewStyle(.stack)
    }

    private func search() {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = controller.searchURL(for: text) else { return }
        controller.load(urlString: url)
        presentationMode.wrappedValue.dismiss()
    }

    private func openPath(_ path: String) {
        controller.load(urlString: "https://" + controller.site.host + path)
        presentationMode.wrappedValue.dismiss()
    }
}

// MARK: - 分享面板

enum SharePresenter {
    static func present(items: [Any]) {
        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  var top = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
            while let presented = top.presentedViewController { top = presented }
            let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
            if let popover = activity.popoverPresentationController {
                popover.sourceView = top.view
                popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
            top.present(activity, animated: true)
        }
    }
}

// MARK: - PDF 预览

struct PDFPreview: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UINavigationController {
        let preview = PreviewController()
        preview.url = url
        let nav = UINavigationController(rootViewController: preview)
        return nav
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {}
}

final class PreviewController: UIViewController, QLPreviewControllerDataSource {
    var url: URL?

    private lazy var preview: QLPreviewController = {
        let p = QLPreviewController()
        p.dataSource = self
        return p
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        addChild(preview)
        preview.view.frame = view.bounds
        preview.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(preview.view)
        preview.didMove(toParent: self)
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { url == nil ? 0 : 1 }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        (url ?? URL(fileURLWithPath: "/")) as NSURL
    }
}
