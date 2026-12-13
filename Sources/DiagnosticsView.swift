import SwiftUI

struct DiagnosticsView: View {
    @EnvironmentObject var store: AppStore

    struct Row: Identifiable {
        let id = UUID()
        let name: String
        let host: String
        var result: String = "等待检测"
        var ok: Bool = false
        var ms: Int = 0
    }

    @State private var rows: [Row] = []
    @State private var running = false

    var body: some View {
        List {
            Section(footer: Text("「Cloudflare 验证」表示域名可达、但需要过人机验证；「超时 / 无法连接」表示网络层面就不通。")) {
                ForEach(rows) { row in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.name)
                                .font(.system(size: 14, weight: .medium))
                            Text(row.host)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if running && row.result == "等待检测" {
                            ProgressView()
                                .scaleEffect(0.7)
                        } else {
                            Text(row.result)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(row.ok ? .green : .orange)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section {
                Button(running ? "检测中…" : "重新检测") {
                    rows = []
                    run()
                }
                .disabled(running)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("网络诊断")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if rows.isEmpty && !running { run() }
        }
    }

    private func run() {
        running = true
        let sites = store.sites
        rows = sites.map { Row(name: $0.name, host: $0.host) }
        Task {
            for (index, site) in sites.enumerated() {
                let result = await check(host: site.host)
                await MainActor.run {
                    if index < rows.count {
                        rows[index].result = result.0
                        rows[index].ok = result.1
                        rows[index].ms = result.2
                    }
                }
            }
            await MainActor.run { running = false }
        }
    }

    private func check(host: String) async -> (String, Bool, Int) {
        guard let url = URL(string: "https://" + host + "/") else {
            return ("地址错误", false, 0)
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue(PageController.mobileSafariUA, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                         forHTTPHeaderField: "Accept")

        let start = Date()
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            guard let http = response as? HTTPURLResponse else {
                return ("无响应", false, ms)
            }
            let mitigated = (http.value(forHTTPHeaderField: "cf-mitigated") ?? "").lowercased()
            if http.statusCode == 403 && mitigated == "challenge" {
                return ("Cloudflare 验证", false, ms)
            }
            if http.statusCode == 200 {
                return ("正常 \(ms)ms", true, ms)
            }
            return ("HTTP \(http.statusCode)", false, ms)
        } catch {
            let ns = error as NSError
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            switch ns.code {
            case NSURLErrorTimedOut:
                return ("超时 \(ms)ms", false, ms)
            case NSURLErrorCannotFindHost:
                return ("DNS 失败", false, ms)
            default:
                return ("无法连接 \(ns.code)", false, ms)
            }
        }
    }
}
