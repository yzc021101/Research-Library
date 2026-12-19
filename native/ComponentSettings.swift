import SwiftUI
import AppKit
struct ComponentSettings: View {
    @ObservedObject var m: LibraryModel
    var items: [[String: Any]] { m.componentInfo["items"] as? [[String: Any]] ?? [] }
    var job: [String: Any] { m.componentInfo["job"] as? [String: Any] ?? [:] }
    var working: Bool { ["installing", "downloading"].contains(job["phase"] as? String ?? "") }
    var body: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("基础运行环境", "Core runtime")).font(.headline)
                    Text(FileManager.default.isExecutableFile(atPath: AppRuntime.executable(root: m.root).path) ? tr("已就绪 · 独立发行版包含 Python 和基础解析依赖", "Ready · Python and document readers are included") : tr("运行环境缺失 · 请下载完整发行版并保留整个应用包", "Runtime missing · Download the full package and keep the app bundle intact"))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if let url = AppRuntime.releaseURL { Link(tr("下载完整安装包", "Download full installer"), destination: url) }
            }
            if AppRuntime.releaseURL == nil { Text(tr("此构建尚未连接公开发布仓库；发布时会提供完整安装包下载入口。", "No release repository is configured for this build. The installer will be available when the app is published.")).font(.callout).foregroundStyle(.secondary) }
            HStack { Text(tr("组件官方来源", "Official sources")); Spacer(); Link("Python", destination: URL(string: "https://www.python.org/downloads/")!); Link("OCR", destination: URL(string: "https://tesseract-ocr.github.io/tessdoc/Installation.html")!); Link("LibreOffice", destination: URL(string: "https://www.libreoffice.org/download/download-libreoffice/")!) }
            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                let installed = item["installed"] as? Bool ?? false
                let external = item["external"] as? Bool ?? false
                VStack(alignment: .leading, spacing: 8) {
                    Text(ServiceText.message(item["name"] as? String ?? "")).font(.headline)
                    Text(ServiceText.message(item["description"] as? String ?? "")).font(.callout).foregroundStyle(.secondary)
                    Text(installed ? tr("已安装 · ", "Installed · ") + size(item["installed_bytes"]) : (external ? tr("已复用本机组件；无需重复安装", "Using the existing system installation") : tr("按需安装 · 下载 ", "Optional · Download ") + size(item["download_bytes"]) + tr(" · 安装后 ", " · Installed size ") + size(item["expanded_bytes"])))
                        .font(.callout).foregroundStyle(.secondary)
                    if !installed && !external && item["url"] == nil { Text(tr("发布者尚未提供此组件的下载地址。", "The publisher has not provided a download link for this component.")).font(.callout).foregroundStyle(.secondary) }
                    HStack {
                        if let source = item["url"] as? String, let url = URL(string: source) { Link(tr("下载来源", "Download source"), destination: url) }
                        Spacer()
                        if installed { Button(tr("移除…", "Remove…")) { act(item, remove: true) } }
                        else {
                            Button(tr("导入组件包…", "Import package…")) { act(item, remove: false) }
                            Button(tr("下载并安装", "Download and install")) { act(item, remove: false, online: true) }
                                .disabled(item["url"] == nil || external)
                        }
                    }.disabled(working || m.busy || m.modelBusy || !m.running)
                }.padding(.vertical, 4)
            }
            if working {
                if job["phase"] as? String == "downloading" {
                    ProgressView(tr("正在下载 \(size(job["done"])) / \(size(job["total"]))", "Downloading \(size(job["done"])) of \(size(job["total"]))"), value: (job["done"] as? NSNumber)?.doubleValue ?? 0, total: max(1,(job["total"] as? NSNumber)?.doubleValue ?? 1))
                } else { HStack { ProgressView().controlSize(.small); Text(tr("正在校验和安装组件…", "Verifying and installing component…")) } }
                HStack { Spacer(); Button(tr("取消", "Cancel")) { Task { _ = try? await m.post("/components/cancel") } } }
            }
            if let text = job["message"] as? String { Text(ServiceText.message(text)).font(.callout).foregroundStyle(.secondary) }
            if let text = job["error"] as? String { Text(ServiceText.message(text)).font(.callout).foregroundStyle(.secondary) }
            HStack { Text(tr("AGPL-3.0 开源软件", "Open source under AGPL-3.0")); Spacer(); Link(tr("许可证与对应源码", "License and source code"), destination: URL(string: "https://github.com/yzc021101/Research-Library/tree/v0.6.15")!) }
        } header: { Text(tr("运行环境与可选组件", "Runtime and optional components")) } footer: { Text(tr("基础运行环境随完整 App 提供，无需单独安装 Python。OCR 与旧版 Office 转换器按需联网下载，校验后安装到本应用的资料库目录。安装或移除后重启服务；系统已有软件保持不变。", "The full app includes Python. You can download OCR and the legacy Office converter separately. The app verifies each package before installing it in your library folder. Restart the service after adding or removing a component. Existing system installations stay unchanged.")) }
    }
    func size(_ value: Any?) -> String { researchLibraryFileSize((value as? NSNumber)?.int64Value ?? 0) }
    func act(_ item: [String: Any], remove: Bool, online: Bool = false) {
        guard let id = item["id"] as? String else { return }
        var payload: [String: Any] = ["id": id]
        if remove {
            let alert = NSAlert(); alert.messageText = tr("移除此可选组件？", "Remove this component?"); alert.informativeText = tr("保留已录入的文字与原始资料，需要时可重新安装。", "Your original files and indexed text will stay in the library. You can reinstall the component at any time."); alert.addButton(withTitle: tr("移除", "Remove")); alert.addButton(withTitle: tr("取消", "Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        } else if !online {
            let panel = NSOpenPanel(); panel.title = tr("选择与此版本配套的组件 ZIP", "Choose a component ZIP for this version"); panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
            guard panel.runModal() == .OK, let url = panel.url else { return }
            payload["path"] = url.path
        }
        Task { do { _ = try await m.post(remove ? "/components/remove" : "/components/install", payload); await m.refresh() } catch { m.message = error.localizedDescription } }
    }
}
