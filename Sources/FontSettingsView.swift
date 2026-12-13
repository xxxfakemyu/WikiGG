import SwiftUI
import UniformTypeIdentifiers

struct FontSettingsView: View {
    @EnvironmentObject var store: AppStore

    @State private var importing = false
    @State private var importFailed = false

    private var modeBinding: Binding<FontMode> {
        Binding(get: { store.settings.font.mode },
                set: { store.settings.font.mode = $0 })
    }

    private var headingBinding: Binding<FontChoice> {
        Binding(get: { store.settings.font.heading },
                set: { store.settings.font.heading = $0 })
    }

    private var bodyBinding: Binding<FontChoice> {
        Binding(get: { store.settings.font.body },
                set: { store.settings.font.body = $0 })
    }

    private var scaleBinding: Binding<Double> {
        Binding(get: { store.settings.font.scale },
                set: { store.settings.font.scale = $0 })
    }

    private var fontTypes: [UTType] {
        var types: [UTType] = [.font]
        for ext in ["ttf", "otf", "woff", "woff2"] {
            if let type = UTType(filenameExtension: ext) {
                types.append(type)
            }
        }
        return types
    }

    var body: some View {
        Form {
            Section(header: Text("字体方案"),
                    footer: Text(store.settings.font.mode.detail)) {
                Picker("方案", selection: modeBinding) {
                    ForEach(FontMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()

                VStack(spacing: 6) {
                    HStack {
                        Text("字号缩放")
                        Spacer()
                        Text("\(Int((store.settings.font.scale * 100).rounded()))%")
                            .font(.system(size: 13, weight: .medium).monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    Slider(value: scaleBinding, in: 0.85...1.25, step: 0.05)
                }
                .padding(.vertical, 2)
            }

            Section(header: Text("分别设置"),
                    footer: Text("默认「跟随方案」。可以只把标题换成 Nunito、正文保持思源黑体这种组合。")) {
                Picker("标题字体", selection: headingBinding) {
                    choices
                }
                Picker("正文字体", selection: bodyBinding) {
                    choices
                }
            }

            Section(header: Text("自定义字体"),
                    footer: Text("支持 ttf / otf / woff / woff2，从「文件」App 导入后出现在上面的字体列表里。")) {
                if store.customFonts.isEmpty {
                    Text("还没有导入字体")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                } else {
                    ForEach(store.customFonts) { font in
                        HStack(spacing: 8) {
                            Text(font.name)
                                .font(.system(size: 14))
                            Spacer()
                            Text((font.fileName as NSString).pathExtension.uppercased())
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.secondary.opacity(0.12)))
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                store.deleteCustomFont(font)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button {
                                store.settings.font.body = .custom(font.id)
                            } label: {
                                Label("设为正文", systemImage: "textformat")
                            }
                            .tint(.blue)
                        }
                    }
                }

                Button {
                    importing = true
                } label: {
                    Label("导入字体文件", systemImage: "plus.circle")
                }
            }

            Section(header: Text("网页内自检"),
                    footer: Text("打开任意 wiki 页面后自动检测：✓ 表示字体已在网页里加载成功，✗ 表示没加载上。")) {
                Text(store.fontCheckSummary)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section(header: Text("内置字体")) {
                infoRow("Nunito", note: "wiki.gg 站点原生字体")
                infoRow("Open Sans", note: "通用无衬线")
                infoRow("Rubik", note: "常见 wiki 标题字体")
                infoRow("Noto Sans SC", note: "思源黑体，6858 常用字")
                infoRow("Noto Serif SC", note: "思源宋体，6858 常用字")
            }
        }
        .navigationTitle("字体")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: fontTypes,
                      allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .alert(isPresented: $importFailed) {
            Alert(title: Text("导入失败"),
                  message: Text("请确认文件是 ttf / otf / woff / woff2 格式的字体。"),
                  dismissButton: .default(Text("好")))
        }
    }

    @ViewBuilder
    private var choices: some View {
        Text("跟随方案").tag(FontChoice.inherit)
        Text("Nunito").tag(FontChoice.nunito)
        Text("Open Sans").tag(FontChoice.openSans)
        Text("Rubik").tag(FontChoice.rubik)
        Text("思源黑体").tag(FontChoice.sans)
        Text("思源宋体").tag(FontChoice.serif)
        Text("系统苹方").tag(FontChoice.system)
        ForEach(store.customFonts) { font in
            Text(font.name).tag(FontChoice.custom(font.id))
        }
    }

    private func infoRow(_ name: String, note: String) -> some View {
        HStack {
            Text(name)
                .font(.system(size: 14))
            Spacer()
            Text(note)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else {
            importFailed = true
            return
        }
        if store.importCustomFont(from: url) {
            if let font = store.customFonts.last {
                store.settings.font.body = .custom(font.id)
            }
        } else {
            importFailed = true
        }
    }
}
