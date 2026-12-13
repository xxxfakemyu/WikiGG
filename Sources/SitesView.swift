import SwiftUI

struct SitesView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    @State private var showEditor = false

    var body: some View {
        NavigationView {
            List {
                Section(footer: Text("左滑删除，点「编辑」可拖动排序")) {
                    ForEach(store.sites) { site in
                        HStack(spacing: 12) {
                            ZStack {
                                Circle().fill(site.accent)
                                Text(site.glyph)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .frame(width: 32, height: 32)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(site.name)
                                    .font(.system(size: 15, weight: .medium))
                                Text(site.host)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete { store.deleteSite(at: $0) }
                    .onMove { store.moveSite(from: $0, to: $1) }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("站点")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("完成") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showEditor = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    EditButton()
                }
            }
            .sheet(isPresented: $showEditor) {
                SiteEditorView(editing: nil) { site in
                    store.addSite(site)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

struct SiteEditorView: View {
    @Environment(\.presentationMode) private var presentationMode
    let editing: Site?
    var onSave: (Site) -> Void

    @State private var name = ""
    @State private var host = ""
    @State private var glyph = ""
    @State private var colorHex = "#3E8E5A"
    @State private var path = "/"

    private let palette = ["#3E8E5A", "#2F6FD0", "#D98A1F", "#C4433D",
                           "#1E9C7A", "#7C5CD6", "#5B6472", "#B03E8E"]

    private var normalizedHost: String {
        var value = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.hasPrefix("https://") { value.removeFirst(8) }
        if value.hasPrefix("http://") { value.removeFirst(7) }
        if let slash = value.firstIndex(of: "/") {
            value = String(value[value.startIndex..<slash])
        }
        return value
    }

    private var valid: Bool {
        !normalizedHost.isEmpty && normalizedHost.contains(".")
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("站点名称")) {
                    TextField("例如 Terraria", text: $name)
                }
                Section(header: Text("域名"),
                        footer: Text("wiki.gg 子域名，例如 terraria.wiki.gg")) {
                    TextField("terraria.wiki.gg", text: $host)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                Section(header: Text("起始路径"),
                        footer: Text("留空或填 / 进英文首页；填 /zh 每次进来直接是中文站")) {
                    TextField("/zh", text: $path)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                Section(header: Text("图标字母"),
                        footer: Text("底部切换条上显示的一个字符，建议用站点首字母")) {
                    TextField("T", text: $glyph)
                }
                Section(header: Text("主题色")) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 12)], spacing: 12) {
                        ForEach(palette, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                ZStack {
                                    Circle().fill(Color(hex: hex))
                                    if colorHex == hex {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                }
                                .frame(width: 36, height: 36)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(editing == nil ? "添加站点" : "编辑站点")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!valid)
                }
            }
            .onAppear { prefill() }
        }
        .navigationViewStyle(.stack)
    }

    private func prefill() {
        guard let site = editing else {
            if glyph.isEmpty { glyph = "" }
            return
        }
        name = site.name
        host = site.host
        glyph = site.glyph
        colorHex = site.accentHex
        path = site.path
    }

    private func save() {
        let finalHost = normalizedHost
        var finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if finalName.isEmpty { finalName = finalHost }
        var finalGlyph = glyph.trimmingCharacters(in: .whitespacesAndNewlines)
        if finalGlyph.isEmpty {
            finalGlyph = String(finalHost.prefix(1)).uppercased()
        }
        finalGlyph = String(finalGlyph.prefix(1)).uppercased()

        var finalPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if !finalPath.hasPrefix("/") { finalPath = "/" + finalPath }
        if finalPath.isEmpty { finalPath = "/" }

        let site = Site(id: editing?.id ?? UUID(),
                        name: finalName,
                        host: finalHost,
                        glyph: finalGlyph,
                        accentHex: colorHex,
                        path: finalPath,
                        isBuiltIn: editing?.isBuiltIn ?? false)
        onSave(site)
        presentationMode.wrappedValue.dismiss()
    }
}
