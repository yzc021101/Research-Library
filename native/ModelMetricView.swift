import SwiftUI

struct ModelMetricView: View {
    @ObservedObject var m: LibraryModel
    @State private var company = ""
    @State private var metric = tr("营业收入", "Revenue")
    @State private var year = String(Calendar.current.component(.year, from: Date()))
    @State private var response = ""
    @State private var choices: [[String: String]] = []
    @State private var busy = false

    var body: some View {
        DisclosureGroup(tr("查 Excel 模型指标（实验性）", "Excel model lookup (experimental)")) {
            VStack(alignment: .leading, spacing: 8) {
                TextField(tr("公司、代码或模型文件名", "Company, ticker or model file"), text: $company)
                HStack {
                    TextField(tr("指标，例如云收入", "Metric, e.g. cloud revenue"), text: $metric)
                    TextField(tr("年度", "Year"), text: $year).frame(width: 75)
                    Button(tr("查指标", "Look up")) { Task { await run(nil) } }
                        .disabled(busy || company.isEmpty || metric.isEmpty || Int(year) == nil)
                }
                if busy { ProgressView().controlSize(.small) }
                if !response.isEmpty { Text(ServiceText.metric(response)).textSelection(.enabled) }
                ForEach(choices, id: \.self) { doc in
                    Button(doc["file_name"] ?? "") { Task { await run(doc["doc_id"]) } }
                }
            }.padding(.top, 6).disabled(busy)
            .onChange(of: [company,metric,year]) { _,_ in choices=[]; response="" }
        }
    }

    private func run(_ doc: String?) async {
        guard !busy, let number = Int(year) else { return }
        busy = true
        defer { busy = false }
        do {
            var args: [String:Any] = ["company_terms":doc == nil ? [company] : [], "metric":metric, "year":number]
            if let doc { args["doc_id"] = doc }
            let result = try await m.post("/tool", ["name":"lookup_model_metric", "arguments":args])
            response = result["message"] as? String ?? tr("服务暂时无法返回结果。", "The service can’t return results right now.")
            choices = (result["documents"] as? [[String:Any]] ?? []).compactMap {
                guard let id = $0["doc_id"] as? String, let name = $0["file_name"] as? String else { return nil }
                return ["doc_id":id, "file_name":name]
            }
        } catch { choices = []; response = error.localizedDescription }
    }
}
