import SwiftUI
import AppKit
struct StorageSettings: View {
    @ObservedObject var m: LibraryModel
    @State private var info: [String: Any] = [:]
    @State private var working = false
    @State private var result = ""
    let categories = [("snapshots", tr("原文快照", "Source snapshots")), ("index", tr("检索索引", "Search index")), ("previews", tr("图片与预览缓存", "Image and preview cache")), ("conversions", tr("格式转换缓存", "Conversion cache")), ("models", tr("向量模型", "Embedding model")), ("components", tr("可选组件", "Optional components"))]
    var body: some View {
        Section {
            Toggle(tr("保留原文快照", "Keep source snapshots"), isOn: $m.preferences.keepSnapshots)
            Picker(tr("缓存保留期限", "Cache retention"), selection: $m.preferences.cacheRetentionDays) {
                Text(tr("7 天", "7 days")).tag(7); Text(tr("30 天", "30 days")).tag(30); Text(tr("90 天", "90 days")).tag(90); Text(tr("1 年", "1 year")).tag(365)
            }
        } header: { Text(tr("引用与缓存", "Citations and cache")) } footer: {
            Text(tr("默认关联原文件，显示真实文件名。开启快照后，同步时另存一份原文用于版本核对。服务每天清理过期缓存与旧索引；开启时保留当前版本快照。", "Citations link to original files by name. Enable snapshots to save a copy at sync time for version checks. The service clears expired caches and old indexes daily, keeping current snapshots while enabled."))
        }
        Section {
            ForEach(categories, id: \.0) { key, name in
                LabeledContent(name, value: size(((info["categories"] as? [String: [String: Any]])?[key])?["bytes"]))
            }
            HStack { Text(tr("统计空间占用", "Calculate storage usage")); Spacer(); Button(tr("刷新", "Refresh")) { Task { await refresh() } } }
            HStack { Text(tr("过期快照、缓存与旧索引", "Expired snapshots, caches and old indexes")); Spacer(); Button(tr("清理过期内容…", "Clear expired data…")) { clean("expired") } }
            HStack { Text(tr("图片、预览和转换缓存", "Image, preview and conversion caches")); Spacer(); Button(tr("清理缓存…", "Clear cache…")) { clean("generated") } }
            HStack { Text(tr("全部原文快照", "All source snapshots")); Spacer(); Button(tr("移除副本…", "Remove copies…")) { clean("snapshots") }.disabled(m.preferences.keepSnapshots) }
            if !result.isEmpty { Text(result).font(.callout).foregroundStyle(.secondary) }
        } header: { Text(tr("空间管理", "Storage management")) } footer: {
            Text(tr("清理不会修改来源文件或移除模型。图片缓存可在下次同步或预览时重建；移除快照会使之前指向副本的链接失效。关闭快照后，可在这里移除已有副本。", "Cleanup keeps source files and models intact. Image caches rebuild on sync or preview. Removing snapshots breaks links to those copies. You can delete existing copies here after disabling snapshots."))
        }
        .disabled(working || !m.running || m.busy || m.modelBusy)
        .task { await refresh() }
    }
    func size(_ n: Any?) -> String { guard let n = n as? NSNumber else { return "—" }; return researchLibraryFileSize(n.int64Value) }
    func refresh() async {
        working = true; defer { working = false }
        do { info = try await m.post("/storage/status") } catch { result = error.localizedDescription }
    }
    func clean(_ mode: String) {
        let a = NSAlert(); a.messageText = mode == "snapshots" ? tr("移除所有原文副本？", "Remove all source copies?") : tr("清理资料库缓存？", "Clear library cache?")
        a.informativeText = tr("来源文件和当前检索文字会保留。已清理的快照链接将失效；图片与转换缓存需要时可重新生成。", "Original files and indexed text will stay intact. Links to deleted snapshots will stop working. Images and converted files can be cached again as needed.")
        a.addButton(withTitle: tr("清理", "Clear")); a.addButton(withTitle: tr("取消", "Cancel"))
        guard a.runModal() == .alertFirstButtonReturn else { return }
        Task {
            working = true; defer { working = false }
            do {
                let r = try await m.post("/storage/cleanup", ["mode": mode]); info = r["storage"] as? [String: Any] ?? [:]
                result = tr("已移除 \(r["removed_files"] as? Int ?? 0) 个缓存文件，释放 \(size(r["released_bytes"]))。", "Removed \(r["removed_files"] as? Int ?? 0) cached files and freed \(size(r["released_bytes"])).")
                if let errors = r["errors"] as? [String], !errors.isEmpty { result += tr("部分内容未清理：", "Couldn’t clear all items: ") + errors.joined(separator: "；") }
            } catch { result = error.localizedDescription }
        }
    }
}

func researchLibraryFileSize(_ bytes: Int64) -> String {
    if bytes == 0 { return "0 KB" }
    return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
