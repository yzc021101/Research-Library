import SwiftUI

enum InterfaceLanguage {
    static let system = Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") == true ? "zh" : "en"
    static var choice = "auto"
    static var english: Bool { (choice == "auto" ? system : choice) == "en" }

    static func file(_ root: URL) -> URL { root.appendingPathComponent("data/ui-language.txt") }
    static func load(_ root: URL) {
        let value = try? String(contentsOf: file(root), encoding: .utf8)
        choice = ["en","zh"].contains(value ?? "") ? value! : "auto"
    }
}

func tr(_ zh: @autoclosure () -> String, _ en: @autoclosure () -> String) -> String {
    InterfaceLanguage.english ? en() : zh()
}

struct LanguagePicker: View {
    @ObservedObject var m: LibraryModel
    var body: some View {
        Picker(tr("界面语言 / Language", "Language"), selection: Binding(get: {m.language}, set: {m.setLanguage($0)})) {
            Text(tr("跟随系统", "System default")).tag("auto")
            Text("简体中文").tag("zh")
            Text("English").tag("en")
        }.id(m.language).accessibilityIdentifier("InterfaceLanguage")
    }
}

// Only localize fields supplied by the service, never document text or file names.
enum ServiceText {
    static let catalog: [String:[String:String]] = {
        guard let url = Bundle.main.url(forResource: "InterfaceMessages", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let parsed = try? JSONDecoder().decode([String:[String:String]].self, from: data)
        else { return [:] }
        return parsed
    }()
    static func message(_ text: String) -> String {
        guard InterfaceLanguage.english, !text.isEmpty, let entries = catalog["messages"] else { return text }
        if let value = entries[text] { return value }
        for key in ["发现新版本 ", "已更新到 ", "部分入库：", "下载或索引构建失败，继续使用原模型。详情见资料库 data/model-jobs/"] {
            if text.hasPrefix(key), let prefix = entries[key] { return prefix + message(String(text.dropFirst(key.count))) }
        }
        return text
    }
    static func location(_ text: String) -> String {
        guard InterfaceLanguage.english else { return text }
        return (catalog["locations"] ?? [:]).reduce(text) { value, pair in
            value.replacingOccurrences(of: pair.key, with: pair.value, options: .regularExpression)
        }
    }
    static func metric(_ text: String) -> String {
        guard InterfaceLanguage.english else { return text }
        return text.components(separatedBy: "\n").map { line in
            guard line.contains("  ("), let i = line.range(of:"  (",options:.backwards) else { return message(line) }
            var value = String(line[..<i.lowerBound])
            for (key, unit) in catalog["units"] ?? [:] where value.hasSuffix(" " + key) {
                value = String(value.dropLast(key.count)) + unit
                break
            }
            return value.replacingOccurrences(of:" · 财年 · ",with:" · FY · ").replacingOccurrences(of:" · 自然年 · ",with:" · CY · ") + line[i.lowerBound...]
        }.joined(separator:"\n")
    }
}
