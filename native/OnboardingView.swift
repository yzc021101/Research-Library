import SwiftUI
import AppKit

struct OnboardingView: View {
    @ObservedObject var m: LibraryModel
    var finish: (Bool) -> Void
    @State private var step = 0
    private var titles: [String] { [tr("选择模型与 OCR", "Choose a model and OCR"), tr("准备资料库", "Set up your library"), tr("连接你的 AI 工具", "Connect your AI client"), tr("验证连接", "Test the connection")] }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("接入 投研纵览", "Set up Research Library")).font(.title2.weight(.semibold))
                    Text(tr("第 \(step + 1) 步，共 4 步 · \(titles[step])", "Step \(step + 1) of 4 · \(titles[step])")).foregroundStyle(.secondary)
                }
                Spacer()
                LanguagePicker(m: m).labelsHidden().frame(width: 160).overlay(alignment: .leading) { Image(systemName: "globe").offset(x: -24).accessibilityHidden(true) }
            }.padding(24)
            Divider()
            Form {
                if step == 0 {
                    OnboardingComponents(m: m)
                } else if step == 1 {
                    Section {
                        LabeledContent(tr("资料来源", "Sources"), value: tr("\(m.preferences.sourceFolders.count) 个文件夹", "Folders: \(m.preferences.sourceFolders.count)"))
                        HStack { Spacer(); Button(tr("添加资料文件夹…", "Add folder…")) { m.addFolder() } }
                    } header: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(tr("欢迎使用", "Welcome")).font(.headline).foregroundStyle(.primary)
                            FormNote(tr("让你的 AI 工具检索本机报告、Word、PPT、表格和文本，并取回原文及出处。\n接下来会生成适合你所用客户端的配置，再检查本地 MCP 是否可以连接。", "Let your AI client search local reports, documents, slides, spreadsheets and text files, then retrieve passages with citations.\nNext, generate client settings and test the local MCP connection."))
                            Text(tr("准备资料", "Add documents")).font(.headline).foregroundStyle(.primary).padding(.top, 18)
                        }
                    } footer: {
                        FormNote(tr("可以稍后添加。来源文件只读，索引和模型保存在资料库目录中。", "You can add folders later. Source files are read-only. The library folder holds your index and models."))
                    }
                    Section {
                        HStack {
                            LabeledContent(tr("服务状态", "Service status"), value: m.stateLabel)
                            if !m.running { Button(tr("启动服务", "Start service")) { Task { await m.start() } }.disabled(m.starting) }
                        }
                    } header: { Text(tr("连接准备", "Before you connect")) } footer: {
                        VStack(alignment: .leading, spacing: 6) {
                            FormNote(tr("客户端通过本地启动命令接入，无需填写 URL 或密钥。", "Your client runs a local command. No URL or key is needed."))
                            FormNote(tr("经 MCP 提供给 AI 客户端的原文片段会进入它的对话上下文。", "Passages sent to your AI client through MCP become part of its chat context."))
                        }
                    }
                } else if step == 2 {
                    MCPClientSections(m: m)
                } else {
                    MCPStatusSection(m: m, showClientReminder: true)
                    Section {
                        HStack {
                            Text(tr("在客户端验证连接", "Test in your client"))
                            Spacer()
                            Button(tr("复制验证提示词", "Copy test prompt")) {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(MCPClient.verificationPrompt, forType: .string)
                            }
                        }
                    } header: { Text(tr("在客户端中验证", "Test in your AI client")) } footer: {
                        VStack(alignment: .leading, spacing: 8) {
                            FormNote(tr("返回你使用的 AI 客户端，确认服务器已经启用，然后发送以下提示词：", "Check that the server is enabled in your client, then send this prompt:"))
                            Text(MCPClient.verificationPrompt)
                                .font(.system(.body, design: .monospaced)).foregroundStyle(.primary)
                                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor)))
                                .accessibilityIdentifier("VerificationPrompt")
                            FormNote(tr("客户端能调用 library_status 后即可开始使用。文档数为 0 时，可以先添加资料来源。", "Once your client can call library_status, you’re ready. If the document count is zero, add a source folder first."))
                            Text(tr("日常使用", "Everyday use")).font(.headline).foregroundStyle(.primary).padding(.top, 18)
                            FormNote(tr("关闭所有窗口后可继续留在菜单栏运行；从菜单栏重新打开窗口。需要释放资源时选择“停止服务”。", "Keep the app running in the menu bar after closing its windows. Reopen it there or choose Stop Service to free up resources."))
                        }
                    }

                }
                if let message = m.message { Section { } footer: { FormNote(message) } }
            }.formStyle(.grouped)
            Divider()
            HStack {
                Button(tr("稍后配置", "Set up later")) { finish(false) }
                Spacer()
                if step > 0 { Button(tr("上一步", "Back")) { step -= 1 } }
                Button(step == 3 ? tr("完成引导", "Finish") : tr("下一步", "Next")) {
                    if step < 3 { step += 1 } else { finish(true) }
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }.padding(20)
        }.frame(width: 720, height: 680)
    }
}

struct OnboardingComponents: View {
    @ObservedObject var m: LibraryModel
    @State private var selected = "sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2"
    var option: ModelOption? { m.models.first { $0.id == selected } }
    var ocr: [String: Any] { (m.componentInfo["items"] as? [[String: Any]] ?? []).first { $0["id"] as? String == "ocr" } ?? [:] }
    var job: [String: Any] { m.componentInfo["job"] as? [String: Any] ?? [:] }
    var working: Bool { m.busy || m.modelBusy || ["downloading", "installing"].contains(job["phase"] as? String ?? "") }
    var body: some View {
        Section {
            Picker(tr("向量模型", "Embedding model"), selection: $selected) {
                ForEach(m.models) { item in Text(item.name + (item.id.contains("MiniLM") ? tr("（推荐）", " (recommended)") : "")).tag(item.id) }
            }.id(m.language)
            HStack {
                Text(option?.downloaded == true ? tr("已安装，无需重复下载", "Already installed") : String(format: tr("预计下载 %.2f GB · 请预留至少 %.2f GB 空间", "Download: %.2f GB · Allow at least %.2f GB of free space"), option?.downloadGB ?? 0.22, (option?.downloadGB ?? 0.22) * 2))
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button(option?.downloaded == true ? tr("已安装", "Installed") : tr("下载并安装模型", "Download and install model")) { Task { await m.switchModel(selected) } }
                    .disabled(working || !m.running || option?.downloaded == true)
            }
            if m.modelBusy {
                ProgressView(m.modelJob["phase"] as? String == "indexing" ? tr("正在建立向量索引…", "Building vector index…") : tr("正在下载并准备模型…", "Downloading and preparing model…"))
                HStack { Spacer(); Button(tr("取消模型任务", "Cancel model task")) { Task { await m.cancelModel() } } }
            }
            if let error = m.modelJob["error"] as? String, !error.isEmpty { FormNote(ServiceText.message(error) + tr(" 可点击下载按钮重试。", " Click Download to try again.")) }
        } header: { Text(tr("向量模型 · 推荐 MiniLM", "Embedding model · MiniLM recommended")) } footer: {
            FormNote(tr("用于按语义检索本地资料。MiniLM 较轻量，支持中文和多语言；可以稍后安装，暂时使用关键词检索。", "Search by meaning across languages, including Chinese. MiniLM is lightweight. You can start with keyword search and install it later."))
        }
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("图片文字识别（OCR）", "Text recognition (OCR)"))
                    Text((ocr["installed"] as? Bool == true || ocr["external"] as? Bool == true) ? tr("已就绪，无需重复安装", "Already available") : tr("下载 ", "Download ") + size(ocr["download_bytes"]) + tr(" · 安装后 ", " · Installed size ") + size(ocr["expanded_bytes"]))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button(tr("下载并安装 OCR", "Download and install OCR")) { Task { do { _ = try await m.post("/components/install", ["id": "ocr"]); await m.refresh() } catch { m.message = error.localizedDescription } } }
                    .disabled(working || !m.running || ocr["url"] == nil || ocr["installed"] as? Bool == true || ocr["external"] as? Bool == true)
            }
            if ["downloading", "installing"].contains(job["phase"] as? String ?? "") {
                if job["phase"] as? String == "downloading" {
                    ProgressView(tr("正在下载 ", "Downloading ") + size(job["done"]) + " / " + size(job["total"]), value: (job["done"] as? NSNumber)?.doubleValue ?? 0, total: max(1, (job["total"] as? NSNumber)?.doubleValue ?? 1))
                } else { ProgressView(tr("正在校验和安装 OCR…", "Verifying and installing OCR…")) }
                HStack { Spacer(); Button(tr("取消 OCR 安装", "Cancel OCR installation")) { Task { _ = try? await m.post("/components/cancel") } } }
            }
            if let error = job["error"] as? String, !error.isEmpty { FormNote(ServiceText.message(error) + tr(" 可点击安装按钮重试。", " Click Install to try again.")) }
        } header: { Text(tr("OCR 模块 · 按需安装", "OCR · Optional")) } footer: {
            FormNote(tr("用于扫描文件和内嵌图片中的文字。可以稍后安装，普通文本、Office 正文及 PDF 文字层仍可读取。点击安装才会下载；下载期间可以继续引导。", "Read text in scans and embedded images. Plain text, Office documents and searchable PDFs work without OCR. Downloads start when you choose Install. You can continue setup during the download."))
        }
        if !m.running {
            Section { HStack { Text(tr("启动服务以检查已安装组件", "Start service to check components")); Spacer(); Button(tr("启动服务", "Start service")) { Task { await m.start() } }.disabled(m.starting) } }
        }
        if m.busy { Section { } footer: { FormNote(tr("正在同步资料，完成后即可安装组件。", "Sync in progress. You can install components when it finishes.")) } }
    }
    func size(_ value: Any?) -> String { researchLibraryFileSize((value as? NSNumber)?.int64Value ?? 0) }
}
