import SwiftUI

struct PDFFile: Identifiable {
    let id: String
    let url: URL
}

struct LibraryView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.presentationMode) private var presentationMode
    var onOpen: (String) -> Void

    @State private var tab = 0
    @State private var pdfFile: PDFFile?

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("收藏 \(store.favorites.count)").tag(0)
                    Text("历史 \(store.history.count)").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                if tab == 0 {
                    favoriteList
                } else {
                    historyList
                }
            }
            .navigationTitle("资料库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if tab == 1 && !store.history.isEmpty {
                        Button("清空") { store.clearHistory() }
                            .foregroundColor(.red)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .sheet(item: $pdfFile) { file in
            PDFPreview(url: file.url)
        }
    }

    private var favoriteList: some View {
        Group {
            if store.favorites.isEmpty {
                emptyView(text: "还没有收藏，浏览页面时点「⋯ → 收藏本页」")
            } else {
                List {
                    ForEach(store.favorites) { item in
                        Button {
                            onOpen(item.url)
                        } label: {
                            row(title: item.title,
                                subtitle: item.host,
                                badge: item.pdfFileName != nil ? "PDF" : nil)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                store.favorites.removeAll { $0.id == item.id }
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            if let name = item.pdfFileName {
                                Button {
                                    pdfFile = PDFFile(id: name, url: store.pdfURL(name))
                                } label: {
                                    Label("离线 PDF", systemImage: "doc.richtext")
                                }
                                .tint(.orange)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private var historyList: some View {
        Group {
            if store.history.isEmpty {
                emptyView(text: "还没有浏览记录")
            } else {
                List {
                    ForEach(store.history) { item in
                        Button {
                            onOpen(item.url)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.primary)
                                    .lineLimit(2)
                                Text(item.host + " · " + shortTime(item.visitedAt))
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                store.history.removeAll { $0.id == item.id }
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func row(title: String, subtitle: String, badge: String?) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            Spacer()
            if let badge = badge {
                Text(badge)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.orange))
            }
        }
        .padding(.vertical, 2)
    }

    private func emptyView(text: String) -> some View {
        VStack {
            Spacer()
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
    }

    private func shortTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
