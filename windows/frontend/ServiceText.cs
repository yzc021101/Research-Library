using System.Text.Json;
using System.Text.RegularExpressions;

namespace ResearchLibrary;

// Restrict substitutions to display metadata. Never translate passages, paths or query terms.
internal static class ServiceText {
    static readonly Dictionary<string,Dictionary<string,string>> Catalog = Load();
    static Dictionary<string,Dictionary<string,string>> Load() {
        var file=Path.Combine(AppContext.BaseDirectory,"InterfaceMessages.json");
        return File.Exists(file) ? JsonSerializer.Deserialize<Dictionary<string,Dictionary<string,string>>>(File.ReadAllText(file)) ?? new() : new();
    }
    internal static string Message(string text) {
        if(!I18n.English || text.Length==0 || !Catalog.TryGetValue("messages",out var entries))return text;
        if(entries.TryGetValue(text,out var translated))return translated;
        foreach(string key in new[]{"发现新版本 ","已更新到 ","部分入库：","下载或索引构建失败，继续使用原模型。详情见资料库 data/model-jobs/"})
            if(text.StartsWith(key,StringComparison.Ordinal) && entries.TryGetValue(key,out var prefix))
                return prefix+Message(text[key.Length..]);
        return text;
    }
    internal static string Location(string text) {
        if(I18n.English && Catalog.TryGetValue("locations",out var rules))
            foreach(var pair in rules)text=Regex.Replace(text,pair.Key,pair.Value);
        return text;
    }
    internal static string Metric(string text) {
        if(!I18n.English)return text;
        return string.Join("\n",text.Split('\n').Select(line=>{
            int i=line.LastIndexOf("  (",StringComparison.Ordinal);
            if(i<0)return Message(line);
            string value=line[..i];
            if(Catalog.TryGetValue("units",out var units))
                foreach(var unit in units)
                    if(value.EndsWith(" "+unit.Key,StringComparison.Ordinal)){value=value[..^unit.Key.Length]+unit.Value;break;}
            return value.Replace(" · 财年 · "," · FY · ").Replace(" · 自然年 · "," · CY · ")+line[i..];
        }));
    }
}
