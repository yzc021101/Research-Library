import SwiftUI
import AppKit

struct MCPConnectionView: View {
    @ObservedObject var m: LibraryModel
    var body: some View {
        MCPStatusSection(m: m)
        MCPClientSections(m: m, openOnboarding: m.openOnboarding)
    }
}

struct MCPClientSections: View {
    @ObservedObject var m: LibraryModel
    var root: URL { m.root }
    var openOnboarding: (() -> Void)? = nil
    @State private var client: MCPClient = .codex
    @State private var copied: String?
    var body: some View {
        Section {
            Picker(tr("使用的客户端", "AI client"), selection: $client) {
                ForEach(MCPClient.allCases) { Text($0.name).tag($0) }
            }.id(m.language)
            LabeledContent(tr("服务名称", "Server name"), value: tr("投研纵览（research_library）", "Research Library (research_library)"))
            LabeledContent(tr("配置位置", "Configuration location"), value: client.destination)
        } header: { Text(tr("选择客户端", "Choose a client")) } footer: {
            FormNote(client.steps)
        }
        Section {
            ScrollView([.horizontal, .vertical]) {
                Text(client.configuration(root: root)).font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled).fixedSize(horizontal: true, vertical: true)
                    .padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: client == .claudeCode ? 72 : 158)
            HStack {
                if let copied { Text(copied).font(.callout).foregroundStyle(.secondary) }
                Spacer()
                Button(client == .claudeCode ? tr("复制添加命令", "Copy command") : tr("复制完整配置", "Copy configuration"), systemImage: "doc.on.doc") {
                    copy(client.configuration(root: root), label: tr("已复制", "Copied"))
                }.buttonStyle(.borderedProminent)
                Button(tr("复制启动路径", "Copy launch path")) { copy(MCPConfiguration.command(root: root), label: tr("启动路径已复制", "Launch path copied")) }
            }
        } header: { Text(client.formatLabel) }
        Section {
            HStack {
                Text(tr("在客户端验证连接", "Test in your client"))
                Spacer()
                Button(tr("复制验证提示词", "Copy test prompt")) { copy(MCPClient.verificationPrompt, label: tr("验证提示词已复制", "Test prompt copied")) }
            }
            HStack {
                Text(tr("让 AI 主动检索本地资料", "Let AI search your library automatically"))
                Spacer()
                Button(tr("复制使用建议", "Copy instructions")) { copy(MCPClient.usageRule, label: tr("使用建议已复制", "Instructions copied")) }
            }
            if let openOnboarding {
                HStack {
                    Text(tr("重新查看接入步骤", "Review setup steps"))
                    Spacer()
                    Button(tr("打开接入引导", "Open setup guide"), action: openOnboarding)
                }
            }
        } header: { Text(tr("验证与帮助", "Testing and help")) } footer: {
            VStack(alignment: .leading, spacing: 6) {
                FormNote(tr("完成客户端配置后，把验证提示词发给该客户端；需自行检查目标客户端是否正常调用。", "After setup, send the test prompt to your AI client and check that it calls the tools successfully."))
                FormNote(tr("可将使用建议加入 Codex 的 AGENTS.md、Claude Code 的 CLAUDE.md，或 WorkBuddy 项目指令。保留原有规则，重新加载 MCP 并在新对话验证。", "Add the instructions to AGENTS.md for Codex, CLAUDE.md for Claude Code or your WorkBuddy project instructions. Keep existing rules, reload MCP and test in a new chat."))
                if openOnboarding != nil {
                    FormNote(tr("独立版运行环境包含在 App 内；资料、模型与可选组件保存在资料库目录，更新 App 不会覆盖资料。", "The app includes its runtime. Your files, models and optional components stay in the library folder when you update."))
                }
            }
        }
        .onChange(of: client) { copied = nil }
    }
    func copy(_ value: String, label: String) {
        NSPasteboard.general.clearContents()
        let ok = NSPasteboard.general.setString(value, forType: .string)
        copied = ok && NSPasteboard.general.string(forType: .string) == value ? label : tr("复制失败，请重试", "Couldn’t copy. Try again.")
    }
}

struct MCPStatusSection: View {
    @ObservedObject var m: LibraryModel
    var showClientReminder = false
    @State private var checking = false
    @State private var checkResult: String?
    @State private var checkOK = false
    var body: some View {
        Section {
            LabeledContent(tr("本地服务", "Local service"), value: m.stateLabel)
            HStack {
                Spacer()
                Button(checking ? tr("检查中…", "Checking…") : tr("检查 MCP 连接", "Test MCP connection")) { Task { await check() } }.disabled(checking)
                if !m.running { Button(tr("启动服务", "Start service")) { Task { await m.start() } }.disabled(m.starting) }
                if checking { ProgressView().controlSize(.small) }
            }
            if let result = checkResult {
                Label(result, systemImage: checkOK ? "checkmark.circle" : "exclamationmark.circle")
                    .font(.callout).textSelection(.enabled)
            }
        } header: { Text(tr("连接信息", "Connection")) } footer: {
            VStack(alignment: .leading, spacing: 6) {
                FormNote(tr("本地连接无需填写 URL 或 MCP Key。使用 MCP 时保持 App 的服务运行。", "Local connections need no URL or MCP key. Keep the service running while using MCP."))
                if showClientReminder { FormNote(tr("需自行检查目标客户端是否正常调用。", "Check that your AI client can call the tools.")) }
            }
        }
    }
    func check() async {
        guard !checking else { return }
        checking = true; checkResult = nil
        defer { checking = false }
        let root = m.root
        let result = await Task.detached(priority: .userInitiated) { () -> (Bool, String) in
            guard FileManager.default.isExecutableFile(atPath: MCPConfiguration.command(root: root)) else { return (false, tr("启动程序不存在或不可执行，请检查 App 所在目录。", "The launcher is missing or can’t run. Check the app folder.")) }
            let process = Process()
            process.executableURL = AppRuntime.executable(root: root)
            process.arguments = AppRuntime.arguments("check_mcp", root: root)
            process.currentDirectoryURL = root
            var env = ProcessInfo.processInfo.environment
            env["PYTHONDONTWRITEBYTECODE"] = "1"
            env["RESEARCH_LIBRARY_ROOT"] = root.path
            env["TMPDIR"] = root.appendingPathComponent("tmp").path
            env["XDG_CACHE_HOME"] = root.appendingPathComponent("cache").path
            process.environment = env
            let pipe = Pipe(); process.standardOutput = pipe
            let log = root.appendingPathComponent("logs/mcp-check.stderr.log")
            FileManager.default.createFile(atPath: log.path, contents: nil)
            let errors = try? FileHandle(forWritingTo: log); process.standardError = errors
            defer { try? errors?.close() }
            do {
                try process.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return (false, tr("检查结果无法读取，请查看运行日志。", "Couldn’t read the test result. See the service log.")) }
                if process.terminationStatus == 0 && json["ok"] as? Bool == true {
                    return (true, tr("连接成功 · 发现 \(json["tool_count"] as? Int ?? 0) 个工具，资料库状态可读取", "Connected · \(json["tool_count"] as? Int ?? 0) tools found. Library status is available."))
                }
                return (false, json["error"] as? String ?? tr("连接失败，请启动服务后重试。", "Connection failed. Start the service and try again."))
            } catch { return (false, tr("检查失败：\(error.localizedDescription)", "Check failed: \(error.localizedDescription)")) }
        }.value
        checkOK = result.0; checkResult = result.1
    }
}

/// Supporting copy belongs outside grouped controls, using the same quiet style.
struct FormNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
