import AppKit
import SwiftUI

@MainActor final class AppUpdater: ObservableObject {
    let root: URL
    @Published var state: [String: Any] = [:]
    @Published var working = false
    @Published var error: String?
    private var pollTimer: Timer?
    private var autoTimer: Timer?
    private var progressWindow: NSWindow?
    private var previousPhase = ""
    func refreshLanguage() {
        progressWindow?.title = tr("更新投研纵览", "Update Research Library")
        objectWillChange.send()
    }
    func showProgress() {
        if progressWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 230), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = tr("更新投研纵览", "Update Research Library"); window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: UpdateProgressWindow(updater: self))
            window.center(); progressWindow = window
        }
        progressWindow?.makeKeyAndOrderFront(nil)
    }
    var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.6.15" }
    var phase: String { state["phase"] as? String ?? "idle" }
    var release: [String: Any] { state["release"] as? [String: Any] ?? [:] }
    init(root: URL) {
        self.root = root
        poll()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.poll() } }
        autoTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in Task { @MainActor in await self?.automatic() } }
        Task { _ = await run("finish"); await automatic() }
    }
    func poll() {
        if let data = try? Data(contentsOf: root.appendingPathComponent("updates/state.json")), let s = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            state = s
            if phase != previousPhase {
                if ["downloading", "preparing"].contains(phase) { showProgress() }
                previousPhase = phase
            }
        }
    }
    func automatic() async {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("data/settings.json")), let s = try? JSONSerialization.jsonObject(with: data) as? [String: Any], s["automatic_updates"] as? Bool == true else { return }
        _ = await run("check", automatic: true)
    }
    @discardableResult func run(_ action: String, automatic: Bool = false) async -> Bool {
        guard !working else { return false }
        working = true; error = nil
        defer { working = false; poll() }
        let process = Process()
        process.executableURL = AppRuntime.executable(root: root)
        process.arguments = AppRuntime.arguments("updater", root: root) + [action, "--current", current, "--target", Bundle.main.bundleURL.path, "--pid", String(ProcessInfo.processInfo.processIdentifier)] + (automatic ? ["--automatic"] : [])
        process.currentDirectoryURL = root
        var env = ProcessInfo.processInfo.environment; env["RESEARCH_LIBRARY_ROOT"] = root.path
        process.environment = env
        let log = root.appendingPathComponent("logs/updater.log")
        if !FileManager.default.fileExists(atPath: log.path) { FileManager.default.createFile(atPath: log.path, contents: nil) }
        let handle = try? FileHandle(forWritingTo: log); _ = try? handle?.seekToEnd()
        process.standardOutput = handle; process.standardError = handle
        return await withCheckedContinuation { continuation in
            process.terminationHandler = { p in continuation.resume(returning: p.terminationStatus == 0) }
            do { try process.run() } catch { self.error = error.localizedDescription; process.terminationHandler = nil; continuation.resume(returning: false) }
        }
    }
    func cancel() { try? Data().write(to: root.appendingPathComponent("updates/cancel")) }
}

struct UpdateSettings: View {
    @ObservedObject var m: LibraryModel
    @ObservedObject var updater: AppUpdater
    var body: some View {
        Section {
            HStack { Text(tr("当前版本", "Current version")); Spacer(); Text(updater.current).foregroundStyle(.secondary); Button(tr("检查更新", "Check for updates")) { Task { await updater.run("check") } }.disabled(updater.working) }
            Toggle(tr("自动更新", "Automatic updates"), isOn: $m.preferences.automaticUpdates)
                .onChange(of: m.preferences.automaticUpdates) { _, enabled in if enabled { m.save(); Task { try? await Task.sleep(for: .milliseconds(400)); await updater.automatic() } } }
            if let v = updater.release["version"] as? String, ["available","ready","downloading","preparing"].contains(updater.phase) {
                HStack { Text(tr("新版本 \(v)", "Version \(v) available")); Spacer(); if let text = updater.release["release_url"] as? String, let url = URL(string: text) { Link(tr("更新说明", "Release notes"), destination: url) } }
            }
            if updater.phase == "available" {
                HStack { Text(researchLibraryFileSize((updater.release["size"] as? NSNumber)?.int64Value ?? 0)).foregroundStyle(.secondary); Spacer(); Button(tr("下载更新", "Download update")) { Task { await updater.run("download") } }.disabled(updater.working) }
            }
            if updater.phase == "ready" {
                HStack { Text(tr("已下载并校验", "Downloaded and verified")).foregroundStyle(.secondary); Spacer(); Button(tr("安装并重启…", "Install and restart…")) { install() }.disabled(updater.working || m.busy || m.modelBusy) }
            }
            if ["downloading", "verifying", "preparing", "prepared", "ready"].contains(updater.phase) {
                HStack { Spacer(); Button(tr("查看更新进度", "View update progress")) { updater.showProgress() } }
            }
            if updater.working {
                if updater.phase == "downloading" {
                    ProgressView(tr("正在下载更新", "Downloading update"), value: (updater.state["done"] as? NSNumber)?.doubleValue ?? 0, total: max(1,(updater.state["total"] as? NSNumber)?.doubleValue ?? 1))
                    HStack { Spacer(); Button(tr("取消下载", "Cancel download")) { updater.cancel() } }
                } else { HStack { ProgressView().controlSize(.small); Text(tr("正在检查或准备更新…", "Checking or preparing update…")).font(.callout) } }
            }
            if let text = updater.error ?? (updater.state["error"] as? String), !text.isEmpty { Text(ServiceText.message(text)).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
            else if let text = updater.state["message"] as? String { Text(ServiceText.message(text)).font(.callout).foregroundStyle(.secondary) }
        } header: { Text(tr("软件更新", "Software updates")) } footer: { Text(tr("自动更新开启后，每天从 GitHub 检查并下载正式版本，安装前由你选择重启。仅替换 App，保留资料库、模型和 MCP 配置。", "Check GitHub daily and download stable releases automatically. You choose when to restart and install. Updates keep your library, models and MCP settings.")) }
    }
    func install() {
        let alert = NSAlert(); alert.messageText = tr("安装更新并重启投研纵览？", "Install the update and restart Research Library?")
        alert.informativeText = tr("会短暂停止本地服务，替换 App 后重新打开。来源文件、索引和设置保留。", "The service will stop briefly while the app updates and reopens. Your files, index and settings will stay intact."); alert.addButton(withTitle: tr("安装并重启", "Install and restart")); alert.addButton(withTitle: tr("取消", "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task {
            // Stop the service before handing off, and restore it if preparation fails.
            let wasRunning = m.running
            if wasRunning { await m.stop() }
            if await updater.run("install") { NSApp.terminate(nil) }
            else if wasRunning { await m.start() }
        }
    }
}

struct UpdateProgressWindow: View {
    @ObservedObject var updater: AppUpdater
    var title: String {
        switch updater.phase {
        case "downloading": return tr("正在下载更新", "Downloading update")
        case "verifying": return tr("正在校验下载", "Verifying download")
        case "preparing", "prepared": return tr("正在安装更新", "Installing update")
        case "ready": return tr("下载完成", "Download complete")
        case "current": return tr("更新完成", "Update complete")
        case "cancelled": return tr("下载已取消", "Download canceled")
        case "error": return tr("更新未完成", "Update incomplete")
        default: return tr("正在检查更新", "Checking for updates")
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(.title2.bold())
            if ["downloading", "ready", "verifying"].contains(updater.phase) {
                let done = (updater.state["done"] as? NSNumber)?.int64Value ?? 0
                let total = (updater.state["total"] as? NSNumber)?.int64Value ?? 0
                ProgressView(value: Double(done), total: Double(max(1, total)))
                Text("\(researchLibraryFileSize(done)) / \(researchLibraryFileSize(total))").monospacedDigit().foregroundStyle(.secondary)
            } else if ["preparing", "prepared", "checking"].contains(updater.phase) {
                ProgressView().progressViewStyle(.linear)
            }
            if let error = updater.state["error"] as? String, !error.isEmpty {
                Text(ServiceText.message(error)).foregroundStyle(.red).frame(maxHeight: 48).textSelection(.enabled)
            }
            if let message = updater.state["message"] as? String, !message.isEmpty, ServiceText.message(message) != title {
                Text(ServiceText.message(message)).font(.callout).foregroundStyle(.secondary)
            }
            if updater.phase == "downloading" {
                HStack { Spacer(); Button(tr("取消下载", "Cancel download")) { updater.cancel() } }
            }
        }.padding(24).frame(width: 412, alignment: .leading)
    }
}
