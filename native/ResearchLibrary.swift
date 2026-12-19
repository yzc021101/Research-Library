import AppKit
import SwiftUI
import ServiceManagement

struct Preferences: Codable, Equatable {
    var sourceFolders: [String] = []
    var topK = 8
    var searchMode = "hybrid"
    var experimentalModelLookup = false
    var largeFileMode = false
    var autoScan = true
    var scanInterval = 30
    var startServiceOnLaunch = true
    var keepInMenuBar = true
    var appManaged = true
    var automaticUpdates = false
    var keepSnapshots = false
    var cacheRetentionDays = 30
    enum CodingKeys: String, CodingKey {
        case sourceFolders = "source_folders", topK = "top_k", searchMode = "search_mode"
        case experimentalModelLookup = "experimental_model_lookup"
        case largeFileMode = "large_file_mode"
        case autoScan = "auto_scan", scanInterval = "scan_interval"
        case automaticUpdates = "automatic_updates"
        case keepSnapshots = "keep_snapshots", cacheRetentionDays = "cache_retention_days"
        case startServiceOnLaunch = "start_service_on_launch", keepInMenuBar = "keep_in_menu_bar", appManaged = "app_managed"
    }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceFolders = try c.decodeIfPresent([String].self, forKey: .sourceFolders) ?? []
        topK = try c.decodeIfPresent(Int.self, forKey: .topK) ?? 8
        searchMode = try c.decodeIfPresent(String.self, forKey: .searchMode) ?? "hybrid"
        experimentalModelLookup = try c.decodeIfPresent(Bool.self, forKey: .experimentalModelLookup) ?? false
        largeFileMode = try c.decodeIfPresent(Bool.self, forKey: .largeFileMode) ?? false
        autoScan = try c.decodeIfPresent(Bool.self, forKey: .autoScan) ?? true
        scanInterval = try c.decodeIfPresent(Int.self, forKey: .scanInterval) ?? 30
        startServiceOnLaunch = try c.decodeIfPresent(Bool.self, forKey: .startServiceOnLaunch) ?? true
        keepInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .keepInMenuBar) ?? true
        appManaged = try c.decodeIfPresent(Bool.self, forKey: .appManaged) ?? true
        automaticUpdates = try c.decodeIfPresent(Bool.self, forKey: .automaticUpdates) ?? false
        keepSnapshots = try c.decodeIfPresent(Bool.self, forKey: .keepSnapshots) ?? false
        cacheRetentionDays = try c.decodeIfPresent(Int.self, forKey: .cacheRetentionDays) ?? 30
    }
}

struct Passage: Identifiable {
    let id: String, docID: String, text: String, path: String
    private let originalTitle: String?, originalDate: String?, originalSource: String?, originalLocation: String?
    var title: String { originalTitle ?? tr("未命名文档", "Untitled document") }
    var source: String { originalSource ?? tr("本地资料", "Local file") }
    var date: String { originalDate ?? tr("日期未标注", "No date") }
    var location: String { originalLocation.map(ServiceText.location) ?? tr("PDF 第 \(page) 页", "PDF page \(page)") }
    let page: Int
    let fileFormat: String
    let review: Bool
    let tables: [SourceTable]
    init(_ d: [String: Any]) {
        id = d["chunk_id"] as? String ?? UUID().uuidString
        docID = d["doc_id"] as? String ?? ""
        originalTitle = d["title"] as? String
        let warning = d["citation_warning"] as? String
        tables = SourceTable.parse(d["tables"])
        text = (warning.map { "⚠ " + $0 + "\n\n" } ?? "") + (d["display_text"] as? String ?? d["text"] as? String ?? "")
        originalSource = d["institution"] as? String
        originalDate = d["publication_date_display"] as? String ?? d["published_date"] as? String
        path = d["original_path"] as? String ?? ""
        page = d["unit_index"] as? Int ?? d["pdf_page"] as? Int ?? 1
        fileFormat = d["file_format"] as? String ?? "pdf"
        originalLocation = (d["location"] as? [String: Any])?["label"] as? String
        review = d["needs_review"] as? Bool ?? false
    }
}

struct ModelOption: Identifiable, Decodable {
    let id: String
    let name: String
    let dimensions: Int
    let downloadGB: Double
    let description: String
    let source: String
    let active: Bool
    let downloaded: Bool
    enum CodingKeys: String, CodingKey {
        case id, name, dimensions, description, source, active, downloaded
        case downloadGB = "download_gb"
    }
}

@MainActor final class LibraryModel: ObservableObject {
    let root: URL
    let updater: AppUpdater
    @Published var preferences = Preferences()
    @Published var selected = "overview"
    @Published private(set) var language = InterfaceLanguage.choice
    var onLanguageChanged: (() -> Void)?
    func setLanguage(_ value: String) {
        guard language != value else { return }
        do {
            try value.write(to: InterfaceLanguage.file(root), atomically: true, encoding: .utf8)
            InterfaceLanguage.choice = value
            language = value
            message = nil
            if ["尚未同步", "Not synced yet", "等待首次同步", "Waiting for first sync"].contains(lastSync) {
                lastSync = tr("等待首次同步", "Waiting for first sync")
            }
            onLanguageChanged?()
        } catch { message = error.localizedDescription }
    }
    @Published var settingsPane = "general"
    var openSources: (() -> Void)?
    var openOnboarding: (() -> Void)?
    @Published var running = false
    @Published var starting = false
    @Published var busy = false
    @Published var syncProgress = ""
    @Published var docCount = 0
    @Published var chunkCount = 0
    @Published var modelLoaded = false
    @Published var models: [ModelOption] = []
    @Published var modelJob: [String: Any] = [:]
    @Published var componentInfo: [String: Any] = [:]
    @Published var requestingModel = false
    var modelBusy: Bool { requestingModel || ["starting", "downloading", "indexing", "ready"].contains(modelJob["phase"] as? String ?? "") }
    var activeModelName: String { models.first { $0.active }?.name ?? "Multilingual MiniLM L12" }
    @Published var lastSync = tr("尚未同步", "Not synced yet")
    @Published var files: [[String: Any]] = []
    private var messageDismissTask: Task<Void, Never>?
    private var lastServiceError: String?
    @Published var message: String? {
        didSet {
            messageDismissTask?.cancel()
            guard message != nil else { return }
            messageDismissTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard !Task.isCancelled else { return }
                self?.message = nil
            }
        }
    }
    @Published var query = ""
    @Published var searchSuggestions: [String] = []
    @Published var hits: [Passage] = []
    @Published var searching = false
    @Published var hasSearched = false
    @Published var searchSeconds = 0.0
    @Published var preview: NSImage?
    @Published var previewText: String?
    @Published var previewTables: [SourceTable] = []
    @Published var previewTitle = ""
    @Published var loginEnabled = false
    @Published var loginApproval = false
    private var worker: Process?
    private var timer: Timer?
    private var saving: Task<Void, Never>?
    var didChangeStatus: (() -> Void)?

    init(root: URL) {
        self.root = root
        self.updater = AppUpdater(root: root)
        preferences.sourceFolders = [root.appendingPathComponent("inbox").path]
        if let data = try? Data(contentsOf: settingsURL), let p = try? JSONDecoder().decode(Preferences.self, from: data) { preferences = p }
        preferences.appManaged = true
        persist()
        updateLoginStatus()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        if preferences.startServiceOnLaunch { Task { await start() } }
    }
    var settingsURL: URL { root.appendingPathComponent("data/settings.json") }
    var stateLabel: String { starting ? tr("正在启动", "Starting") : (running ? (busy ? tr("正在整理资料", "Indexing") : tr("服务运行中", "Service running")) : tr("服务已停止", "Service stopped")) }
    var modeLabel: String { ["hybrid":tr("混合检索", "Hybrid search"), "keyword":tr("关键词检索", "Keyword search"), "semantic":tr("语义检索", "Semantic search")][preferences.searchMode] ?? tr("混合检索", "Hybrid search") }
    var visibleFiles: [[String: Any]] { files.filter { $0["state"] as? String != "missing" } }
    var failedCount: Int { files.filter { $0["state"] as? String == "failed" }.count }

    func persist() {
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(preferences).write(to: settingsURL, options: .atomic)
        } catch { message = tr("保存设置失败：\(error.localizedDescription)", "Couldn’t save settings: \(error.localizedDescription)") }
    }
    func save() {
        persist()
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, running else { return }
            do {
                let data = try JSONEncoder().encode(preferences)
                _ = try await request("/settings", body: data)
                await refresh()
            } catch { if !Task.isCancelled { message = error.localizedDescription } }
        }
    }

    func request(_ path: String, body: Data? = nil) async throws -> [String: Any] {
        let configData = try Data(contentsOf: root.appendingPathComponent("data/service.json"))
        guard let info = try JSONSerialization.jsonObject(with: configData) as? [String: Any],
              let port = info["port"] as? Int, let token = info["token"] as? String,
              let url = URL(string: "http://127.0.0.1:\(port)\(path)") else { throw Failure(tr("服务连接信息不可用", "Service connection details unavailable")) }
        var request = URLRequest(url: url)
        request.timeoutInterval = path == "/status" ? 3 : 180
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "POST"; request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let result = (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if (response as? HTTPURLResponse)?.statusCode != 200 { throw Failure(ServiceText.message(result["error"] as? String ?? tr("请求失败", "Request failed"))) }
        return result
    }
    func post(_ path: String, _ payload: [String: Any] = [:]) async throws -> [String: Any] {
        try await request(path, body: JSONSerialization.data(withJSONObject: payload))
    }
    func retryImports(path: String? = nil) async {
        guard !busy && !modelBusy else { return }
        busy = true
        do {
            let result = try await post("/imports/retry", path.map { ["path": $0] } ?? [:])
            message = result["accepted"] as? Bool == true ? tr("已开始重试未完整入库文件", "Retrying incomplete imports") : tr("请等待当前任务完成后重试", "Wait for the current task to finish and try again.")
        } catch { message = error.localizedDescription }
        await refresh()
    }
    func refresh() async {
        do {
            let s = try await request("/status")
            running = true; busy = s["busy"] as? Bool ?? false
            let progress = s["sync_progress"] as? [String: Any] ?? [:]
            let stage = progress["stage"] as? String ?? ""
            let file = progress["file"] as? String ?? ""
            let index = progress["file_index"] as? Int ?? 0
            let total = progress["file_total"] as? Int ?? 0
            let detail = stage == "ocr" ? tr("识别图片 \(progress["image"] as? Int ?? 0)", "Recognizing image \(progress["image"] as? Int ?? 0)") : (stage == "embedding" ? tr("建立检索索引", "Building search index") : (stage == "converting" ? tr("转换旧版 Office", "Converting legacy Office files") : tr("读取资料", "Reading files")))
            syncProgress = busy ? "\(index)/\(total) · \(file) · \(detail)" : ""
            docCount = s["active_documents"] as? Int ?? 0
            chunkCount = s["chunk_count"] as? Int ?? 0
            modelLoaded = s["model_loaded"] as? Bool ?? false
            files = s["sources"] as? [[String: Any]] ?? []
            let suggestions = s["search_suggestions"] as? [String] ?? []
            if searchSuggestions != suggestions { searchSuggestions = suggestions }
            if let list = s["models"], let data = try? JSONSerialization.data(withJSONObject: list), let values = try? JSONDecoder().decode([ModelOption].self, from: data) { models = values }
            modelJob = s["model_job"] as? [String: Any] ?? [:]
            componentInfo = s["components"] as? [String: Any] ?? [:]
            lastSync = s["last_sync"] as? String ?? tr("等待首次同步", "Waiting for first sync")
            let serviceError = s["last_error"] as? String
            if let error = serviceError, error != lastServiceError { message = error }
            lastServiceError = serviceError
        } catch { running = false; busy = false; modelLoaded = false; modelJob = [:]; searchSuggestions = [] }
        updateLoginStatus(); didChangeStatus?()
    }
    func start() async {
        guard !starting else { return }
        await refresh()
        if running { return }
        starting = true; message = nil; didChangeStatus?()
        defer { starting = false; didChangeStatus?() }
        let executable = AppRuntime.executable(root: root)
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            message = tr("运行环境缺失。请在设置 → 模型 → 运行环境与可选组件中下载完整安装包。", "Runtime missing. Go to Settings → Models → Runtime and optional components to download the full installer."); return
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = AppRuntime.arguments("backend", root: root)
        process.currentDirectoryURL = root
        var env = ProcessInfo.processInfo.environment
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        env["RESEARCH_LIBRARY_ROOT"] = root.path
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["TMPDIR"] = root.appendingPathComponent("tmp").path
        env["XDG_CACHE_HOME"] = root.appendingPathComponent("cache").path
        process.environment = env
        let log = root.appendingPathComponent("logs/native-backend.log")
        if !FileManager.default.fileExists(atPath: log.path) { FileManager.default.createFile(atPath: log.path, contents: nil) }
        let handle = try? FileHandle(forWritingTo: log); _ = try? handle?.seekToEnd()
        process.standardOutput = handle; process.standardError = handle
        do { try process.run(); worker = process }
        catch { message = tr("启动失败：\(error.localizedDescription)", "Couldn’t start: \(error.localizedDescription)"); return }
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(250))
            await refresh()
            if running { return }
            if !process.isRunning { break }
        }
        message = tr("服务未能启动，请查看运行日志。", "The service couldn’t start. Check the service log.")
    }
    func stop() async {
        do { _ = try await post("/shutdown") } catch { }
        // All work is owned by this helper; stopping drops the model and frees its process.
        if let worker, worker.isRunning { worker.terminate() }
        for _ in 0..<16 {
            try? await Task.sleep(for: .milliseconds(150))
            await refresh()
            if !running { break }
        }
        if let worker, worker.isRunning { kill(worker.processIdentifier, SIGKILL) }
        worker = nil
        running = false; busy = false; starting = false; modelLoaded = false; didChangeStatus?()
    }
    func sync() async {
        if !running { await start() }
        guard running else { return }
        do { _ = try await post("/sync"); message = nil; await refresh() }
        catch { message = error.localizedDescription }
    }
    func search() async {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard running else { message = tr("先启动本地服务，再检索资料。", "Start the local service to search."); return }
        searching = true; message = nil; hasSearched = true
        let begun = Date()
        defer { searching = false; searchSeconds = Date().timeIntervalSince(begun) }
        do {
            let response = try await post("/tool", ["name":"search_passages", "arguments":["query":query]])
            hits = (response["results"] as? [[String: Any]] ?? []).map(Passage.init)
            await refresh()
        } catch { hits = []; message = error.localizedDescription }
    }
    func cancelSync() async {
        do { _ = try await post("/sync/cancel"); message = tr("正在取消同步，已完成的文档会保留。", "Canceling sync. Imported documents will be kept.") }
        catch { message = error.localizedDescription }
    }
    func showPage(_ hit: Passage) async {
        do {
            preview = nil; previewText = nil; previewTables = []
            previewTitle = "\(hit.location) · \(hit.title)"
            if hit.fileFormat != "pdf" {
                let d = try await post("/tool", ["name":"read_unit", "arguments":["doc_id":hit.docID,"unit_index":hit.page]])
                let unit = d["unit"] as? [String: Any] ?? [:]
                let document = d["document"] as? [String: Any] ?? [:]
                let warnings = document["extraction_warnings"] as? [String] ?? []
                if let path = d["image_path"] as? String { preview = NSImage(contentsOfFile: path) }
                previewTables = SourceTable.parse(unit["tables"])
                previewText = (unit["display_text"] as? String ?? unit["text"] as? String ?? "") + (warnings.isEmpty ? "" : tr("\n\n—— 读取说明 ——\n", "\n\n—— Reading notes ——\n") + warnings.map(ServiceText.message).joined(separator: "\n"))
                return
            }
            let d = try await post("/tool", ["name":"read_page", "arguments":["doc_id":hit.docID,"pdf_page":hit.page,"render":true]])
            if let path = d["image_path"] as? String {
                preview = NSImage(contentsOfFile: path); previewTitle = tr("第 \(hit.page) 页 · \(hit.title)", "Page \(hit.page) · \(hit.title)")
            }
        } catch { message = error.localizedDescription }
    }
    func addFolder() {
        let panel = NSOpenPanel()
        panel.title = tr("选择资料文件夹", "Choose a source folder"); panel.message = tr("支持 PDF、Word（DOC/DOCX）、PPT（PPT/PPTX）、Excel（XLS/XLSX）、TXT、MD、RTF、CSV、TSV。原文件只读，索引和缓存保存在资料库目录。", "Supports PDF, Word (DOC/DOCX), PowerPoint (PPT/PPTX), Excel (XLS/XLSX), TXT, MD, RTF, CSV and TSV. Original files are read-only. The index and cache stay in your library.")
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            for url in panel.urls where !preferences.sourceFolders.contains(url.path) { preferences.sourceFolders.append(url.path) }
            save()
        }
    }
    func removeFolder(_ path: String) { preferences.sourceFolders.removeAll { $0 == path }; save() }
    func reveal(_ path: String) { guard !path.isEmpty else { message = tr("原文件已变化或不可用，请先同步资料。", "The original file changed or is unavailable. Sync first."); return }; NSWorkspace.shared.open(URL(fileURLWithPath: path)) }
    func switchModel(_ id: String) async {
        guard running else { message = tr("请先启动服务。", "Start the service first."); return }
        requestingModel = true
        defer { requestingModel = false }
        do { _ = try await post("/models/switch", ["model": id]); await refresh() }
        catch { message = error.localizedDescription }
    }
    func cancelModel() async {
        do { _ = try await post("/models/cancel"); await refresh() }
        catch { message = error.localizedDescription }
    }
    func updateLoginStatus() {
        let state = SMAppService.mainApp.status
        loginEnabled = state == .enabled || state == .requiresApproval
        loginApproval = state == .requiresApproval
    }
    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            updateLoginStatus()
        } catch { updateLoginStatus(); message = tr("登录项设置未完成：\(error.localizedDescription)", "Couldn’t update login items: \(error.localizedDescription)") }
    }
    struct Failure: LocalizedError { let text: String; init(_ text: String) { self.text = text }; var errorDescription: String? { text } }
}

struct MainView: View {
    @ObservedObject var m: LibraryModel
    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var failedRecordsExpanded = true
    @State private var partialRecordsExpanded = true
    @State private var skippedRecordsExpanded = false
    @State private var readyRecordsExpanded = false
    var title: String { ["overview":tr("概览", "Overview"), "sources":tr("资料来源", "Sources"), "search":tr("检索资料", "Search"), "mcp":tr("MCP 接入", "MCP setup")][m.selected] ?? tr("资料库", "Library") }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: Binding<String?>(get: { m.selected }, set: { if let value = $0 { m.selected = value } })) {
                Section(tr("资料库", "Library")) {
                    Label(tr("概览", "Overview"), systemImage: "books.vertical").tag("overview")
                    Label(tr("资料来源", "Sources"), systemImage: "folder").tag("sources")
                    Label(tr("检索资料", "Search"), systemImage: "magnifyingglass").tag("search")
                    Label(tr("MCP 接入", "MCP setup"), systemImage: "point.3.connected.trianglepath.dotted").tag("mcp")
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 260)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 5) {
                    Label(m.stateLabel, systemImage: m.running ? "checkmark.circle" : "pause.circle")
                    Text(tr("\(m.docCount) 份文档", "Documents: \(m.docCount)")).foregroundStyle(.secondary)
                }.font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding()
            }
        } detail: {
            VStack(spacing: 0) {
                if let error = m.message {
                    HStack {
                        Label(ServiceText.message(error), systemImage: "exclamationmark.triangle").textSelection(.enabled)
                        Spacer()
                        Button(tr("关闭提示", "Dismiss"), systemImage: "xmark") { m.message = nil }.labelStyle(.iconOnly).buttonStyle(.borderless)
                    }.font(.callout).padding().background(.quaternary)
                    Divider()
                }
                switch m.selected {
                case "sources": sources
                case "search": search
                case "mcp": Form { MCPConnectionView(m: m) }.formStyle(.grouped)
                default: overview
                }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItemGroup {
                    if m.busy {
                        ProgressView().controlSize(.small)
                            .frame(width: 32, height: 28).padding(.horizontal, 4)
                            .accessibilityLabel(tr("正在同步资料", "Syncing files")).help(m.syncProgress)
                        Button(tr("取消同步", "Cancel sync"), systemImage: "xmark.circle") { Task { await m.cancelSync() } }
                    }
                    Button(tr("添加文件夹", "Add folder"), systemImage: "folder.badge.plus") { m.addFolder() }
                    Button(tr("立即同步", "Sync now"), systemImage: "arrow.clockwise") { Task { await m.sync() } }.disabled(m.busy || m.starting)
                    Button(m.running ? tr("停止服务", "Stop service") : tr("启动服务", "Start service"), systemImage: m.running ? "stop.circle" : "play.circle") {
                        Task { if m.running { await m.stop() } else { await m.start() } }
                    }.disabled(m.starting)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .toolbarBackground(Color(nsColor: .windowBackgroundColor).opacity(0.96), for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .frame(minWidth: 800, minHeight: 540)
        .onChange(of: m.preferences) { m.save() }
        .sheet(isPresented: Binding(get: { m.preview != nil || m.previewText != nil }, set: { if !$0 { m.preview = nil; m.previewText = nil } })) {
            VStack(spacing: 0) {
                HStack {
                    Text(m.previewTitle).font(.headline).lineLimit(1)
                    Spacer()
                    Button(tr("完成", "Done")) { m.preview = nil; m.previewText = nil }.keyboardShortcut(.cancelAction)
                }.padding()
                Divider()
                if let text = m.previewText {
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 20) {
                            if let image = m.preview {
                                Text(tr("内嵌图片 · 请核对下方 OCR 文字", "Embedded image · Check the OCR text below")).font(.headline)
                                Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: .infinity)
                                Text(tr("图片预览已应用裁剪和旋转，不代表整页排版。", "The preview reflects cropping and rotation. Open the original to see the page layout.")).font(.callout).foregroundStyle(.secondary)
                                Divider()
                            }
                            ForEach(m.previewTables) { table in TableContentView(table: table, preview: true) }
                            if !text.isEmpty {
                                Text(text).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                            }
                        }.padding(24)
                    }.background(Color(nsColor: .textBackgroundColor))
                } else {
                    ScrollView([.horizontal, .vertical]) {
                        if let image = m.preview { Image(nsImage: image).resizable().scaledToFit().frame(width: 720).padding() }
                    }.background(Color(nsColor: .underPageBackgroundColor))
                }
            }.frame(width: 790, height: 720)
        }
    }

    func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16, content: content)
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1.25))
    }
    func page<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            // Result count is capped at 20. Stable eager layout avoids recycling
            // selectable AppKit text views while the scroll extent is changing.
            VStack(alignment: .leading, spacing: 18, content: content)
                .padding(24).frame(maxWidth: .infinity, alignment: .topLeading)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
    }
    func stat(_ value: Int, _ title: String, _ icon: String) -> some View {
        card {
            Label(title, systemImage: icon).font(.callout).foregroundStyle(.secondary)
            Text(value, format: .number).font(.system(.largeTitle, design: .rounded).weight(.semibold))
        }
    }
    var overview: some View {
        page {
            HStack(spacing: 16) {
                stat(m.docCount, tr("已收录文档", "Documents"), "doc.text")
                stat(m.preferences.sourceFolders.count, tr("资料文件夹", "Source folders"), "folder")
                stat(m.preferences.topK, tr("返回片段 · Top K", "Passages · Top K"), "text.alignleft")
            }
            card {
                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: m.running ? "checkmark.circle" : "power")
                        .font(.largeTitle).foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(m.stateLabel).font(.title3.weight(.semibold))
                        Text(m.running ? tr("App 与 MCP 共用本地资料库，可从菜单栏随时停止服务。", "The app and MCP share one local library. You can stop the service from the menu bar.") : tr("启动服务后可以同步资料和检索原文。", "Start the service to sync and search your files."))
                            .foregroundStyle(.secondary)
                        if m.busy { Text(m.syncProgress).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
                        HStack {
                            Spacer()
                            if m.busy { Button(tr("取消同步", "Cancel sync")) { Task { await m.cancelSync() } } }
                            Button(m.running ? tr("停止服务", "Stop service") : tr("启动服务", "Start service")) { Task { if m.running { await m.stop() } else { await m.start() } } }
                                .disabled(m.starting)
                            Button(tr("立即同步", "Sync now")) { Task { await m.sync() } }.disabled(m.busy || m.starting)
                            if m.busy { ProgressView().controlSize(.small) }
                        }
                    }
                    Spacer(minLength: 0)
                }
                Divider()
                HStack {
                    Label(m.modelLoaded ? tr("模型已载入", "Model loaded") : tr("模型按需载入", "Model loads on demand"), systemImage: "cpu")
                    Spacer()
                    Text(tr("上次同步：\(m.lastSync)", "Last sync: \(m.lastSync)"))
                }.font(.callout).foregroundStyle(.secondary)
            }
            card {
                Text(tr("检索资料", "Search")).font(.headline)
                Text(tr("输入公司、产品或参数，查找相关原文与出处。", "Enter a company, product or specification to find passages and their sources.")).foregroundStyle(.secondary)
                HStack {
                    Text(m.modeLabel).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("开始检索", "Start searching"), systemImage: "magnifyingglass") { m.selected = "search" }.buttonStyle(.borderedProminent)
                    Button(tr("添加资料文件夹", "Add folder"), systemImage: "folder.badge.plus") { m.addFolder() }
                }
            }
            card {
                Label(tr("MCP 接入", "MCP setup"), systemImage: "point.3.connected.trianglepath.dotted").font(.headline)
                Text(tr("把资料库连接到 Codex、WorkBuddy、Claude Code 等 AI 工具。", "Connect your library to Codex, WorkBuddy, Claude Code or another AI client.")).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button(tr("查看配置与指南", "View setup guide")) { m.selected = "mcp" }.buttonStyle(.borderedProminent)
                    Button(tr("打开接入引导", "Open setup guide")) { m.openOnboarding?() }
                }
            }
            if m.failedCount > 0 {
                Label(tr("\(m.failedCount) 份文件入库失败，可在资料来源中查看。", "Failed imports: \(m.failedCount). See Sources for details."), systemImage: "exclamationmark.triangle")
            }
        }
    }

    var sources: some View {
        page {
            HStack {
                Text(tr("\(m.preferences.sourceFolders.count) 个来源文件夹", "Source folders: \(m.preferences.sourceFolders.count)")).font(.headline)
                Spacer()
                Button(tr("添加文件夹…", "Add folder…"), systemImage: "plus") { m.addFolder() }.buttonStyle(.borderedProminent)
            }
            if m.preferences.sourceFolders.isEmpty {
                card {
                    Label(tr("添加资料来源", "Add a source"), systemImage: "folder").font(.headline)
                    Text(tr("支持 PDF、DOC/DOCX、PPT/PPTX、XLS/XLSX、TXT、MD、RTF、CSV、TSV，子文件夹也会一并收录。", "Supports PDF, DOC/DOCX, PPT/PPTX, XLS/XLSX, TXT, MD, RTF, CSV and TSV. Includes subfolders.")).foregroundStyle(.secondary)
                    Text(tr("旧版 Office 自动在后台转换，原文件保持不变；转换后的排版、数字和图片请对照原文件。", "Legacy Office files are converted in the background. Check layout, numbers and images against the unchanged originals.")).font(.callout).foregroundStyle(.secondary)
                    HStack { Spacer(); Button(tr("选择文件夹…", "Choose folder…")) { m.addFolder() } }
                }
            }
            ForEach(m.preferences.sourceFolders, id: \.self) { path in
                card {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "folder.fill").font(.title2).foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(URL(fileURLWithPath: path).lastPathComponent).font(.headline)
                            Text(path).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                            if !FileManager.default.fileExists(atPath: path) {
                                Label(tr("文件夹不可访问", "Folder unavailable"), systemImage: "exclamationmark.triangle").font(.callout)
                            }
                        }
                        Spacer()
                        Button(tr("在 Finder 中打开", "Open in Finder"), systemImage: "arrow.up.forward.square") { m.reveal(path) }.labelStyle(.iconOnly)
                        Button(tr("移除来源", "Remove source"), systemImage: "minus.circle") { m.removeFolder(path) }.labelStyle(.iconOnly).help(tr("保留原文件，停止收录", "Stop indexing and keep original files"))
                    }
                }
            }
            Text(tr("移除来源只停止收录，保留原文件。", "Removing a source stops indexing and keeps the original files.")).font(.callout).foregroundStyle(.secondary)
            if !m.visibleFiles.isEmpty {
                card {
                    Text(tr("入库记录", "Import history")).font(.headline)
                    importGroup(tr("导入失败", "Failed"), files: m.visibleFiles.filter { $0["state"] as? String == "failed" }, expanded: $failedRecordsExpanded, failed: true)
                    Divider()
                    importGroup(tr("部分入库", "Partially imported"), files: m.visibleFiles.filter { $0["state"] as? String == "partial" }, expanded: $partialRecordsExpanded, failed: true, partial: true)
                    Divider()
                    importGroup(tr("已入库", "Imported"), files: m.visibleFiles.filter { $0["state"] as? String == "ready" }, expanded: $readyRecordsExpanded, failed: false)
                    Divider()
                    importGroup(tr("已跳过：无可检索文字", "Skipped · No searchable text"), files: m.visibleFiles.filter { $0["state"] as? String == "skipped" }, expanded: $skippedRecordsExpanded, failed: false)
                }
            }
        }
    }

    func importGroup(_ title: String, files: [[String: Any]], expanded: Binding<Bool>, failed: Bool, partial: Bool = false) -> some View {
        DisclosureGroup(isExpanded: expanded) {
            if expanded.wrappedValue {
                if files.isEmpty {
                    Text(failed ? tr("没有失败的导入记录", "No failed imports") : tr("暂无已入库文档", "No documents imported yet")).font(.callout).foregroundStyle(.secondary).padding(.top, 8)
                } else {
                    if failed {
                        HStack { Spacer(); Button(tr("重试所有未完整入库文件", "Retry all incomplete imports")) { Task { await m.retryImports() } }
                            .disabled(m.busy || m.modelBusy).accessibilityIdentifier("RetryAllImports") }
                    }
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(files, id: \.pathIdentity) { file in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .top) {
                                    Image(systemName: failed ? "exclamationmark.circle.fill" : "doc.text")
                                        .foregroundStyle(failed ? (partial ? Color.orange : Color.red) : Color.secondary)
                                    Text(URL(fileURLWithPath: file["path"] as? String ?? "").lastPathComponent)
                                        .lineLimit(2).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                                        .help(file["path"] as? String ?? "")
                                    if failed {
                                        Button(tr("重试", "Retry")) { Task { await m.retryImports(path: file["path"] as? String) } }
                                            .disabled(m.busy || m.modelBusy).accessibilityIdentifier("RetryImport")
                                    }
                                }
                                if let error = file["error"] as? String, !error.isEmpty {
                                    Text(ServiceText.message(error)).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                                }
                            }
                            Divider()
                        }
                    }.padding(.top, 10)
                }
            }
        } label: {
            HStack {
                Label(title, systemImage: failed ? "exclamationmark.circle.fill" : "checkmark.circle")
                    .foregroundStyle(failed && !files.isEmpty ? (partial ? Color.orange : Color.red) : Color.primary)
                Spacer()
                Text(tr("\(files.count) 份", "\(files.count) files")).foregroundStyle(.secondary)
            }.font(.headline).padding(.vertical, 4)
        }.accessibilityIdentifier(partial ? "PartialImports" : failed ? "FailedImports" : "ReadyImports")
    }

    var search: some View {
        page {
            card {
                HStack(spacing: 12) {
                    LibrarySearchField(text: $m.query) { Task { await m.search() } }.id(m.language)
                        .frame(minWidth: 200, maxWidth: .infinity).frame(height: 26)
                    Button(tr("检索", "Search")) { Task { await m.search() } }.buttonStyle(.borderedProminent)
                        .disabled(m.searching || m.query.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                HStack {
                    Text(m.modeLabel)
                    Spacer()
                    Text(tr("最多返回 \(m.preferences.topK) 个片段", "Up to \(m.preferences.topK) passages"))
                }.font(.callout).foregroundStyle(.secondary)
            }
            if m.preferences.experimentalModelLookup { card { ModelMetricView(m: m) } }
            if m.searching {
                card { HStack { ProgressView().controlSize(.small); Text(tr("正在检索…", "Searching…")).foregroundStyle(.secondary) } }
            } else if !m.hasSearched || m.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                card {
                    Label(m.docCount == 0 ? tr("先添加研究资料", "Add research materials") : tr("查找原文和参数", "Find passages and figures"), systemImage: "doc.text.magnifyingglass").font(.headline)
                    Text(m.docCount == 0 ? tr("选择资料文件夹，同步完成后即可检索。", "Choose a folder and wait for sync to finish before searching.") : tr("输入问题或关键词，结果会保留文件名称、来源和原文位置。", "Enter a question or keywords to see matching files, sources and locations."))
                        .foregroundStyle(.secondary)
                    HStack {
                        Spacer()
                        if m.docCount == 0 {
                            Button(tr("添加资料文件夹…", "Add folder…")) { m.addFolder() }
                            Button(tr("管理来源", "Manage sources")) { m.selected = "sources" }
                        } else if !m.searchSuggestions.isEmpty {
                            VStack(alignment: .trailing, spacing: 8) {
                                ForEach(m.searchSuggestions, id: \.self) { suggestion in
                                    Button {
                                        m.query = suggestion; Task { await m.search() }
                                    } label: {
                                        Text(tr("试试：\(suggestion)", "Try: \(suggestion)")).lineLimit(1).truncationMode(.tail)
                                    }.help(suggestion)
                                }
                            }
                        }
                    }
                }
            } else {
                HStack {
                    Text(tr("\(m.hits.count) 个相关片段", "Matching passages: \(m.hits.count)")).font(.headline)
                    Spacer()
                    Text(String(format: tr("%.2f 秒", "%.2f s"), m.searchSeconds)).font(.callout).foregroundStyle(.secondary)
                }
                if m.hits.isEmpty {
                    card {
                        Label(tr("没有找到匹配内容", "No matches"), systemImage: "magnifyingglass").font(.headline)
                        Text(m.docCount == 0 ? tr("资料库暂无已收录文档，请先添加来源文件夹。", "Your library is empty. Add a source folder first.") : tr("试试其他关键词，或检查资料范围与检索方式。", "Try other keywords or check the search scope and mode."))
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(m.hits) { hit in
                    card {
                        HStack {
                            Text(hit.source).font(.subheadline.weight(.medium))
                            Text(hit.date).font(.callout).foregroundStyle(.secondary)
                            Spacer()
                            Text(hit.fileFormat == "pdf" ? hit.location : "\(hit.fileFormat.uppercased()) · \(hit.location)").font(.callout).foregroundStyle(.secondary)
                        }
                        Text(hit.title).font(.headline).textSelection(.enabled)
                        if !hit.text.isEmpty {
                            Text(hit.text).lineSpacing(4).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                        ForEach(hit.tables) { table in TableContentView(table: table).id(m.language) }
                        Divider()
                        HStack {
                            if hit.review { Label(tr("OCR 内容，请核对原图", "OCR text · Check the original image"), systemImage: "eye").font(.callout).foregroundStyle(.secondary) }
                            Spacer()
                            Button(hit.fileFormat == "pdf" ? tr("查看原页", "View page") : tr("查看原文", "View passage"), systemImage: "doc.richtext") { Task { await m.showPage(hit) } }
                            Button(tr("打开原文件", "Open original"), systemImage: "arrow.up.forward.square") { m.reveal(hit.path) }.disabled(hit.path.isEmpty)
                        }
                    }
                }
            }
        }
    }

}

// Keep search input in SwiftUI. An embedded NSSearchField can invalidate hosting
// constraints while AppKit updates cursor tracking during a scroll (macOS 26).
struct LibrarySearchField: View {
    @Binding var text: String
    var submit: () -> Void
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(tr("搜索资料", "Search library"), text: $text)
                .textFieldStyle(.plain)
                .accessibilityLabel(tr("搜索资料", "Search library"))
                .focused($focused)
                .onSubmit(submit)
            if !text.isEmpty {
                Button {
                    text = ""; focused = true
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("清除搜索", "Clear search"))
            }
        }
        .padding(.horizontal, 7).padding(.vertical, 4)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.75))
    }
}

struct TopKField: View {
    @Binding var value: Int
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
        TextField("1–20", text: $text)
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .frame(width: 72)
            .focused($focused)
            .accessibilityLabel(tr("返回片段数 Top K", "Passage limit (Top K)"))
            .help(tr("输入 1 至 20 的整数", "Enter a whole number from 1 to 20"))
            .onAppear { text = String(value) }
            .onChange(of: text) { if let n = Int(text), (1...20).contains(n) { value = n } }
            .onChange(of: value) { if !focused { text = String(value) } }
            .onChange(of: focused) { if !focused { text = String(value) } }
            .onSubmit { text = String(value); focused = false }
    }
}

struct SettingsView: View {
    @ObservedObject var m: LibraryModel
    @State private var pendingModel: ModelOption?
    var body: some View {
        Form {
            switch m.settingsPane {
            case "retrieval":
                Section {
                    LabeledContent(tr("返回片段数（Top K）", "Passage limit (Top K)")) { TopKField(value: $m.preferences.topK) }
                    Picker(tr("检索方式", "Search mode"), selection: $m.preferences.searchMode) {
                        Text(tr("混合检索", "Hybrid search")).tag("hybrid")
                        Text(tr("关键词", "Keywords")).tag("keyword")
                        Text(tr("语义检索", "Semantic search")).tag("semantic")
                    }.id(m.language)
                } header: { Text(tr("检索", "Search")) } footer: { Text(tr("App 与 MCP 共用默认值，单次 MCP 请求可另行指定。", "The app and MCP share these defaults. Individual MCP requests can override them.")) }
                Section {
                    Toggle(tr("财务模型指标检索", "Financial model lookup"), isOn: $m.preferences.experimentalModelLookup)
                } header: { Text(tr("实验性功能", "Experimental features")) } footer: { Text(tr("让 AI 按年度查找 Excel 模型中的公司和分部指标，并引用原表单元格。", "Let AI look up company and segment metrics by year in Excel models and cite the original cells.")) }
                Section(tr("模型", "Model")) { LabeledContent(tr("当前模型", "Current model"), value: m.activeModelName) }
            case "mcp":
                MCPConnectionView(m: m)
            case "models":
                modelControls
            case "data":
                Section {
                    Toggle(tr("大文件模式", "Large spreadsheets"), isOn: $m.preferences.largeFileMode)
                    Toggle(tr("自动检测文件变化", "Detect file changes automatically"), isOn: $m.preferences.autoScan)
                    Picker(tr("检查间隔", "Check every"), selection: $m.preferences.scanInterval) {
                        Text(tr("15 秒", "15 seconds")).tag(15); Text(tr("30 秒", "30 seconds")).tag(30); Text(tr("1 分钟", "1 minute")).tag(60)
                        Text(tr("5 分钟", "5 minutes")).tag(300); Text(tr("10 分钟", "10 minutes")).tag(600)
                    }.id(m.language).disabled(!m.preferences.autoScan)
                } header: { Text(tr("资料同步", "Sync")) } footer: { Text(tr("服务运行时检查来源文件夹。默认读取最多 200 万个有效单元格；大文件模式提高到 500 万格，处理时间和索引空间也会增加。部分入库的文件将在切换模式后重新读取。", "While running, the service checks source folders for changes. Large spreadsheet mode raises the limit from 2 to 5 million populated cells, increasing processing time and index size. Changing modes rescans partially imported files.")) }
                Section {
                    LabeledContent(tr("来源文件夹", "Source folders")) { Text(m.preferences.sourceFolders.count, format: .number) }
                    HStack {
                        Spacer()
                        Button(tr("管理来源文件夹…", "Manage sources…")) { m.openSources?() }
                        Button(tr("打开资料库文件夹…", "Open library folder…")) { m.reveal(m.root.path) }
                    }
                } header: { Text(tr("储存", "Storage")) } footer: { Text(tr("索引、模型和日志保存在资料库目录。外部来源文件夹只读。", "The library folder contains indexes, models and logs. External source folders are read-only.")) }
                StorageSettings(m: m)
            default:
                Section { LanguagePicker(m: m) }
                Section {
                    Toggle(tr("登录 Mac 时启动", "Open at login"), isOn: Binding(get: { m.loginEnabled }, set: { m.setLogin($0) }))
                    if m.loginApproval { HStack { Spacer(); Button(tr("在系统设置中允许登录项…", "Allow login items in System Settings…")) { SMAppService.openSystemSettingsLoginItems() } } }
                    Toggle(tr("打开 App 时启动服务", "Start service when the app opens"), isOn: $m.preferences.startServiceOnLaunch)
                } header: { Text(tr("启动", "Startup")) }
                Section {
                    Toggle(tr("关闭窗口后保留在菜单栏", "Keep in menu bar after closing windows"), isOn: $m.preferences.keepInMenuBar)
                } header: { Text(tr("后台运行", "Background activity")) } footer: { Text(tr("在菜单栏中选择“停止服务”可释放模型内存；选择“退出并停止服务”可完全退出。", "Choose Stop Service in the menu bar to free model memory. Choose Quit and Stop Service to exit completely.")) }
                UpdateSettings(m: m, updater: m.updater)
            }
            if let error = m.message { Section { Label(ServiceText.message(error), systemImage: "exclamationmark.triangle").font(.callout).textSelection(.enabled) } }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: m.settingsPane == "mcp" ? 650 : (["models", "data"].contains(m.settingsPane) ? 650 : 620))
        .alert(tr("切换向量模型？", "Switch embedding models?"), isPresented: Binding(get: { pendingModel != nil }, set: { if !$0 { pendingModel = nil } })) {
            if let option = pendingModel {
                Button(option.downloaded ? tr("重建索引并切换", "Rebuild and switch") : tr("下载并切换", "Download and switch")) { pendingModel = nil; Task { await m.switchModel(option.id) } }
                Button(tr("取消", "Cancel"), role: .cancel) { pendingModel = nil }
            }
        } message: {
            if let option = pendingModel {
                Text(option.downloaded ? tr("将为 \(option.name) 重建向量索引，成功后启用。", "The app will rebuild the vector index for \(option.name) before switching.") : String(format: tr("将下载 %@（约 %.2f GB）并重建向量索引。成功后才启用新模型，失败或取消会继续使用当前模型。", "Download %@ (about %.2f GB) and rebuild the vector index. Your current model stays active until the new index is ready, even if you cancel or the download fails."), option.name, option.downloadGB))
            }
        }
        .onChange(of: m.preferences) { m.save() }
    }
    @ViewBuilder var modelControls: some View {
        if !m.running {
            Section { Text(tr("启动服务后可管理向量模型。", "Start the service to manage embedding models.")).foregroundStyle(.secondary); HStack { Spacer(); Button(tr("启动服务", "Start service")) { Task { await m.start() } }.disabled(m.starting) } }
        }
        Section {
            ForEach(m.models) { option in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(option.name).font(.headline)
                        Spacer()
                        if option.active && option.downloaded { Button(tr("重建索引…", "Rebuild index…")) { pendingModel = option }.disabled(!m.running || m.modelBusy || m.busy) }
                        else {
                            Button(option.downloaded ? tr("切换…", "Switch…") : tr("下载并切换…", "Download and switch…")) { pendingModel = option }
                                .disabled(!m.running || m.modelBusy || m.busy)
                        }
                    }
                    Text(ServiceText.message(option.description)).font(.callout).foregroundStyle(.secondary)
                    HStack {
                        Text(tr("\(option.dimensions) 维 · ", "\(option.dimensions) dimensions · ") + (option.downloaded ? tr("已下载", "Downloaded") : String(format: tr("约 %.2f GB", "About %.2f GB"), option.downloadGB)))
                        Spacer()
                        if let url = URL(string: option.source) { Link(tr("模型说明", "Model details"), destination: url) }
                    }.font(.caption).foregroundStyle(.secondary)
                    if option.downloaded {
                        HStack { Spacer(); Button(tr("移除模型…", "Remove model…")) {
                            let alert = NSAlert(); alert.messageText = tr("移除本机模型文件？", "Remove local model files?"); alert.informativeText = tr("保留文档与文本索引。当前模型移除后仍可使用关键词检索。", "Your documents and text index will stay available for keyword search."); alert.addButton(withTitle: tr("移除", "Remove")); alert.addButton(withTitle: tr("取消", "Cancel"))
                            if alert.runModal() == .alertFirstButtonReturn { Task { do { _ = try await m.post("/models/remove", ["model": option.id]); await m.refresh() } catch { m.message = error.localizedDescription } } }
                        }.disabled(m.busy || m.modelBusy) }
                    }
                }.padding(.vertical, 4)
            }
        } header: { Text(tr("本地向量模型", "Local embedding models")) } footer: {
            Text(tr("只在选择下载后联网获取模型，文件统一保存在资料库目录。下载量为估计值，不代表内存占用；切换时需要额外的模型与索引空间。", "Models download to your library folder only when you request them. Sizes are estimated downloads, not memory usage. Allow extra space for the new model and index when switching."))
        }
        ComponentSettings(m: m)
        if m.modelBusy {
            Section {
                if m.modelJob["phase"] as? String == "indexing" {
                    let done = m.modelJob["completed"] as? Int ?? 0
                    let total = m.modelJob["total"] as? Int ?? 0
                    ProgressView(tr("重建索引：\(done) / \(total) 个片段", "Rebuilding index: \(done) of \(total) passages"), value: Double(done), total: Double(max(total, 1)))
                } else { HStack { ProgressView().controlSize(.small); Text(tr("正在下载或准备模型…", "Downloading or preparing model…")) } }
                HStack { Spacer(); Button(tr("取消任务", "Cancel task"), role: .cancel) { Task { await m.cancelModel() } } }
            }
        } else if let error = m.modelJob["error"] as? String {
            Section { Label(ServiceText.message(error), systemImage: "exclamationmark.circle").font(.callout).textSelection(.enabled) }
        } else if m.modelJob["phase"] as? String == "complete" {
            Section { Label(tr("模型与索引已切换", "Model and index switched"), systemImage: "checkmark.circle") }
        }
    }

}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSToolbarDelegate {
    var model: LibraryModel!
    var window: NSWindow!
    var settingsWindow: NSWindow?
    var onboardingWindow: NSWindow?
    private var closeObserver: NSObjectProtocol?
    var statusItem: NSStatusItem!
    var panes: [(String,String,String)] { [("general", tr("通用", "General"), "gearshape"), ("retrieval", tr("检索", "Search"), "magnifyingglass"), ("data", tr("资料", "Data"), "folder"), ("models", tr("模型", "Model"), "cpu"), ("mcp", tr("MCP 接入", "MCP setup"), "point.3.connected.trianglepath.dotted")] }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A second copy must reopen the running library instead of competing for its Dock tile.
        if ProcessInfo.processInfo.environment["RESEARCH_LIBRARY_ROOT"] == nil, let identifier = Bundle.main.bundleIdentifier,
           let existing = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated }),
           let url = existing.bundleURL {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in
                DispatchQueue.main.async { NSApp.terminate(nil) }
            }
            return
        }
        let sibling = Bundle.main.bundleURL.deletingLastPathComponent()
        let configured = (Bundle.main.object(forInfoDictionaryKey: "ResearchLibraryDataRoot") as? String).map { URL(fileURLWithPath: $0, isDirectory: true) }
        // Development builds follow their adjacent library; installed builds use the
        // signed, build-time location without writing user data into /Applications.
        let dataHome = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/research_library")
        let override = ProcessInfo.processInfo.environment["RESEARCH_LIBRARY_ROOT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        let root = override ?? (AppRuntime.packaged ? AppRuntime.libraryRoot(defaultRoot: dataHome) : (FileManager.default.fileExists(atPath: sibling.appendingPathComponent("src/backend.py").path) ? sibling : (configured ?? sibling)))
        do { try AppRuntime.prepare(root: root) } catch { NSApp.terminate(nil); return }
        guard FileManager.default.isWritableFile(atPath: root.appendingPathComponent("data").path) else {
            let alert = NSAlert()
            alert.messageText = tr("找不到本机资料库", "Local library unavailable")
            alert.informativeText = tr("资料库目录不可写，或应用运行环境不完整。请检查目录权限或重新安装 App。\n\n\(root.path)", "Can’t write to the library folder or the runtime is incomplete. Check permissions or reinstall the app.\n\n\(root.path)")
            alert.addButton(withTitle: tr("退出", "Quit"))
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        InterfaceLanguage.load(root)
        model = LibraryModel(root: root)
        model.onLanguageChanged = { [weak self] in self?.refreshLanguage() }
        model.openOnboarding = { [weak self] in self?.showOnboarding() }
        model.openSources = { [weak self] in self?.model.selected = "sources"; self?.showWindow() }
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 740), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = tr("投研纵览", "Research Library")
        window.titlebarAppearsTransparent = false
        window.titlebarSeparatorStyle = .line
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 820, height: 580)
        window.delegate = self
        window.contentViewController = NSHostingController(rootView: MainView(m: model))
        window.center()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let url = Bundle.main.url(forResource: "MenuBarTemplate", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 22, height: 22)
            image.isTemplate = true
            image.accessibilityDescription = tr("投研纵览", "Research Library")
            statusItem.button?.image = image
        } else {
            statusItem.button?.image = NSImage(systemSymbolName: "books.vertical", accessibilityDescription: tr("投研纵览", "Research Library"))
        }
        statusItem.button?.toolTip = tr("投研纵览", "Research Library")
        model.didChangeStatus = { [weak self] in self?.refreshMenu() }
        refreshMenu()
        makeMainMenu()
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] note in
            let closing = note.object as? NSWindow
            Task { @MainActor in self?.updateActivationPolicy(excluding: closing) }
        }
        let event = NSAppleEventManager.shared().currentAppleEvent
        let loginLaunch = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if loginLaunch { NSApp.setActivationPolicy(.accessory) } else { showWindow() }
    }
    func presentAsApplication() {
        // Let macOS render the bundle icon, including its system rounded mask.
        // Assigning applicationIconImage uses the raw bitmap as a custom Dock tile.
        NSApp.setActivationPolicy(.regular)
    }
    var onboardingURL: URL { model.root.appendingPathComponent("data/onboarding.json") }
    var needsOnboarding: Bool {
        guard let data = try? Data(contentsOf: onboardingURL),
              let state = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return true }
        return state["status"] as? String != "completed" && state["status"] as? String != "deferred"
    }
    @discardableResult func saveOnboarding(completed: Bool) -> Bool {
        do {
            let data = try JSONSerialization.data(withJSONObject: ["version": 1, "status": completed ? "completed" : "deferred"], options: [.prettyPrinted, .sortedKeys])
            try data.write(to: onboardingURL, options: .atomic)
            return true
        } catch { model.message = tr("保存引导状态失败：\(error.localizedDescription)", "Couldn’t save setup progress: \(error.localizedDescription)"); return false }
    }
    @objc func showOnboarding() {
        presentAsApplication()
        if onboardingWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 680), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = tr("MCP 接入引导", "MCP setup guide"); w.isReleasedWhenClosed = false; w.delegate = self
            w.contentViewController = NSHostingController(rootView: OnboardingView(m: model) { [weak self] completed in
                guard let self, self.saveOnboarding(completed: completed) else { return }
                self.onboardingWindow?.close()
            })
            w.center(); onboardingWindow = w
        }
        onboardingWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc func showMCP() { model.selected = "mcp"; showWindow() }
    func updateActivationPolicy(excluding closed: NSWindow? = nil) {
        let hasWindow = NSApp.windows.contains { candidate in
            candidate !== closed && candidate !== statusItem?.button?.window && (candidate.isVisible || candidate.isMiniaturized) && candidate.level == .normal && (candidate.canBecomeMain || candidate.canBecomeKey)
        }
        if hasWindow { presentAsApplication() } else { NSApp.setActivationPolicy(.accessory) }
    }
    func windowWillClose(_ notification: Notification) {
        let closing = notification.object as? NSWindow
        if closing === onboardingWindow { onboardingWindow = nil }
        DispatchQueue.main.async { [weak self] in self?.updateActivationPolicy(excluding: closing) }

    }
    func refreshLanguage() {
        model.updater.refreshLanguage()
        window.title = tr("投研纵览", "Research Library")
        statusItem.button?.image?.accessibilityDescription = window.title
        statusItem.button?.toolTip = window.title
        onboardingWindow?.title = tr("MCP 接入引导", "MCP setup guide")
        settingsWindow?.title = panes.first { $0.0 == model.settingsPane }?.1 ?? ""
        for item in settingsWindow?.toolbar?.items ?? [] {
            if let pane = panes.first(where: { $0.0 == item.itemIdentifier.rawValue }) {
                item.label = pane.1
                item.paletteLabel = pane.1
                item.toolTip = pane.1
            }
        }
        makeMainMenu()
        refreshMenu()
    }
    func makeMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); let appMenu = NSMenu(title: tr("投研纵览", "Research Library"))
        add(appMenu, tr("关于 投研纵览", "About Research Library"), #selector(about), "")
        appMenu.addItem(.separator())
        add(appMenu, tr("设置…", "Settings…"), #selector(settings), ",")
        add(appMenu, tr("MCP 接入", "MCP setup"), #selector(showMCP), "")
        add(appMenu, tr("接入引导…", "Setup Guide…"), #selector(showOnboarding), "")
        appMenu.addItem(.separator())
        add(appMenu, tr("退出并停止服务", "Quit and Stop Service"), #selector(quit), "q")
        appItem.submenu = appMenu; main.addItem(appItem)
        let editItem = NSMenuItem(); let editMenu = NSMenu(title: tr("编辑", "Edit"))
        for (title, action, key) in [(tr("撤销", "Undo"), "undo:", "z"), (tr("剪切", "Cut"), "cut:", "x"), (tr("复制", "Copy"), "copy:", "c"), (tr("粘贴", "Paste"), "paste:", "v"), (tr("全选", "Select All"), "selectAll:", "a")] {
            editMenu.addItem(NSMenuItem(title: title, action: Selector(action), keyEquivalent: key))
        }
        editItem.submenu = editMenu; main.addItem(editItem)
        let winItem = NSMenuItem(); let winMenu = NSMenu(title: tr("窗口", "Window"))
        add(winMenu, tr("打开资料库", "Open Library"), #selector(showWindow), "0")
        let closeItem = NSMenuItem(title: tr("关闭窗口", "Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winMenu.addItem(closeItem); winItem.submenu = winMenu; main.addItem(winItem)
        NSApp.mainMenu = main
        NSApp.windowsMenu = winMenu
    }
    func refreshMenu() {
        let menu = NSMenu()
        let state = NSMenuItem(title: model.stateLabel, action: nil, keyEquivalent: ""); state.isEnabled = false; menu.addItem(state)
        menu.addItem(.separator())
        add(menu, tr("打开资料库", "Open Library"), #selector(showWindow), "0")
        add(menu, model.running ? tr("停止服务", "Stop service") : tr("启动服务", "Start service"), #selector(toggleService), "")
        add(menu, tr("立即同步", "Sync now"), #selector(sync), "")
        add(menu, tr("设置…", "Settings…"), #selector(settings), ",")
        add(menu, tr("MCP 接入", "MCP setup"), #selector(showMCP), "")
        menu.addItem(.separator())
        add(menu, tr("退出并停止服务", "Quit and Stop Service"), #selector(quit), "q")
        statusItem.menu = menu
    }
    func add(_ menu: NSMenu, _ title: String, _ selector: Selector, _ key: String) {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key); item.target = self; menu.addItem(item)
    }
    @objc func showWindow() {
        presentAsApplication()
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        if needsOnboarding { showOnboarding() }
    }
    @objc func settings() {
        presentAsApplication()
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 420), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false; w.delegate = self
            w.contentViewController = NSHostingController(rootView: SettingsView(m: model))
            w.toolbarStyle = .preference
            let toolbar = NSToolbar(identifier: "ResearchLibrary.Settings")
            toolbar.delegate = self; toolbar.allowsUserCustomization = false; toolbar.autosavesConfiguration = false
            toolbar.displayMode = .iconAndLabel
            w.toolbar = toolbar
            w.center(); settingsWindow = w
        }
        settingsWindow?.title = panes.first { $0.0 == model.settingsPane }?.1 ?? tr("通用", "General")
        settingsWindow?.toolbar?.selectedItemIdentifier = NSToolbarItem.Identifier(model.settingsPane)
        settingsWindow?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { panes.map { NSToolbarItem.Identifier($0.0) } }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }
    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let pane = panes.first(where: { $0.0 == id.rawValue }) else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = pane.1; item.image = NSImage(systemSymbolName: pane.2, accessibilityDescription: pane.1)
        item.target = self; item.action = #selector(selectPane(_:)); return item
    }
    @objc func selectPane(_ sender: NSToolbarItem) {
        model.settingsPane = sender.itemIdentifier.rawValue
        settingsWindow?.title = sender.label
        settingsWindow?.toolbar?.selectedItemIdentifier = sender.itemIdentifier
    }
    @objc func about() { presentAsApplication(); NSApp.orderFrontStandardAboutPanel(options: [.applicationName: tr("投研纵览", "Research Library"), .applicationVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "", .version: tr("独立试用版", "Standalone preview")]) }
    @objc func toggleService() { Task { if model.running { await model.stop() } else { await model.start() } } }
    @objc func sync() { Task { await model.sync() } }
    @objc func quit() { Task { await model.stop(); NSApp.terminate(nil) } }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === onboardingWindow {
            if needsOnboarding && !saveOnboarding(completed: false) { return false }
            return true
        }
        if sender === settingsWindow { return true }
        if model.preferences.keepInMenuBar {
            sender.orderOut(nil)
            updateActivationPolicy(excluding: sender)
            return false
        }
        quit(); return false
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showWindow(); return true }
}

@main struct ResearchLibraryMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
        _ = delegate
    }
}

private extension Dictionary where Key == String, Value == Any {
    var pathIdentity: String { self["path"] as? String ?? "" }
}
