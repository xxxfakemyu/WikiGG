import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode

    @State private var clearing = false
    @State private var cacheNote: String?

    private var hideBanners: Binding<Bool> {
        Binding(get: { store.settings.hideBanners },
                set: { store.settings.hideBanners = $0 })
    }

    private var desktopUA: Binding<Bool> {
        Binding(get: { store.settings.desktopUserAgent },
                set: { store.settings.desktopUserAgent = $0 })
    }

    private var resumeLastPage: Binding<Bool> {
        Binding(get: { store.settings.resumeLastPage },
                set: { store.settings.resumeLastPage = $0 })
    }

    private var openInApp: Binding<Bool> {
        Binding(get: { store.settings.openExternalInApp },
                set: { store.settings.openExternalInApp = $0 })
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("阅读"),
                        footer: Text("去除 wiki.gg 顶部横幅与广告位；桌面版会在页面加载后自动刷新一次。登录 wiki.gg 时记得勾「保持登录」，否则大退会掉登录。")) {
                    Toggle("隐藏横幅与广告位", isOn: hideBanners)
                    Toggle("使用桌面版排版", isOn: desktopUA)
                    Toggle("启动恢复上次页面", isOn: resumeLastPage)
                }

                Section(header: Text("链接"),
                        footer: Text("关闭时，非 wiki.gg 的链接会跳到 Safari 打开")) {
                    Toggle("站外链接在应用内打开", isOn: openInApp)
                }

                Section(header: Text("数据")) {
                    Button {
                        clearCache()
                    } label: {
                        HStack {
                            Text("清除网页缓存")
                            Spacer()
                            if clearing {
                                ProgressView()
                            } else if let note = cacheNote {
                                Text(note)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .disabled(clearing)
                }

                Section(header: Text("阅读外观")) {
                    NavigationLink(destination: FontSettingsView().environmentObject(store)) {
                        HStack {
                            Label("字体", systemImage: "textformat")
                            Spacer()
                            Text(store.settings.font.mode.title)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Section(header: Text("排查")) {
                    NavigationLink(destination: DiagnosticsView().environmentObject(store)) {
                        Label("网络诊断", systemImage: "waveform.path.ecg")
                    }
                }

                Section(header: Text("关于")) {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("站点数")
                        Spacer()
                        Text("\(store.sites.count)")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func clearCache() {
        clearing = true
        cacheNote = nil
        store.clearWebCache {
            clearing = false
            cacheNote = "已清除"
        }
    }
}
