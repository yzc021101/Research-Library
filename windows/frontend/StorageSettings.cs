using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using System.Text.Json.Nodes;
namespace ResearchLibrary;
public sealed partial class MainWindow {
 void StorageSettings(){
  Heading(I18n.T("引用与缓存", "Citations and cache"));
  var snapshots=new ToggleSwitch{MinWidth=0,IsOn=settings["keep_snapshots"]?.GetValue<bool>()??false,OnContent=I18n.T("开", "On"),OffContent=I18n.T("关", "Off")};
  var retention=new ComboBox{ItemsSource=new[]{7,30,90,365},SelectedItem=settings["cache_retention_days"]?.GetValue<int>()??30,Width=180};
  Identify(snapshots,"KeepSnapshots",I18n.T("保留原文快照", "Keep source snapshots"));Identify(retention,"CacheRetention",I18n.T("缓存保留天数", "Cache retention (days)"));
  snapshots.Toggled+=async(_,_)=>await SaveControl(snapshots,new{keep_snapshots=snapshots.IsOn});
  retention.SelectionChanged+=async(_,_)=>await SaveControl(retention,new{cache_retention_days=(int)retention.SelectedItem});
  Body.Children.Add(Card(Stack(Row(Text(I18n.T("保留原文快照", "Keep source snapshots"),16),snapshots),Row(Text(I18n.T("缓存保留天数", "Cache retention (days)"),16),retention))));
  Note(I18n.T("默认关联原文件，显示真实文件名。开启快照后，同步时另存原文用于版本核对。服务每天清理过期缓存和旧索引；开启时保留当前版本快照。", "Citations link to the original files by name. Enable snapshots to save copies during sync for version checks. The service clears expired caches and old indexes daily and keeps current snapshots while enabled."));
  var stats=new StackPanel{Spacing=10};var message=Text(I18n.T("点击刷新查看空间占用。", "Refresh to see storage usage."),14,true);
  async Task ShowStats(){var data=await engine.Request("/storage/status",new{});Fill(data);}
  void Fill(JsonObject data){stats.Children.Clear();foreach(var (key,name) in new[]{("snapshots",I18n.T("原文快照", "Source snapshots")),("index",I18n.T("检索索引", "Search index")),("previews",I18n.T("图片与预览缓存", "Image and preview cache")),("conversions",I18n.T("格式转换缓存", "Conversion cache")),("models",I18n.T("向量模型", "Embedding model")),("components",I18n.T("可选组件", "Optional components"))})stats.Children.Add(Row(Text(name,16),Text(Size(data["categories"]?[key]?["bytes"]),16,true)));}
  async Task Clean(string mode){
   if(mode=="snapshots"&&snapshots.IsOn)throw new Exception(I18n.T("请先关闭保留原文快照，再移除全部副本。", "Turn off source snapshots before removing all copies."));
   var dialog=new ContentDialog{XamlRoot=Shell.XamlRoot,Title=mode=="snapshots"?I18n.T("移除所有原文副本？", "Remove all source copies?"):I18n.T("清理资料库缓存？", "Clear library cache?"),Content=I18n.T("保留来源文件和当前检索文字。已清理的快照链接将失效；图片与转换缓存需要时可重新生成。", "Source files and indexed text stay intact. Links to deleted snapshots will stop working. Images and converted files can be cached again as needed."),PrimaryButtonText=I18n.T("清理", "Clear"),CloseButtonText=I18n.T("取消", "Cancel")};
   if(await dialog.ShowAsync()!=ContentDialogResult.Primary)return;
   var data=await engine.Request("/storage/cleanup",new{mode});Fill(data["storage"]!.AsObject());message.Text=(I18n.English ? $"Removed {S(data,"removed_files")} cached files and freed {Size(data["released_bytes"])}." : $"已移除 {S(data,"removed_files")} 个缓存文件，释放 {Size(data["released_bytes"])}。");
   if(data["errors"]?.AsArray().Count>0)message.Text+=I18n.T(" 部分内容未清理：", " Couldn’t clear all items: ")+data["errors"]!.ToJsonString();
  }
  Heading(I18n.T("空间管理", "Storage management"));Body.Children.Add(Card(Stack(stats,Row(Text(I18n.T("统计空间占用", "Calculate storage usage"),16),Button(I18n.T("刷新", "Refresh"),ShowStats)),Row(Text(I18n.T("过期快照、缓存与旧索引", "Expired snapshots, caches and old indexes"),16),Button(I18n.T("清理过期内容…", "Clear expired data…"),()=>Clean("expired"))),Row(Text(I18n.T("图片、预览和转换缓存", "Image, preview and conversion caches"),16),Button(I18n.T("清理缓存…", "Clear cache…"),()=>Clean("generated"))),Row(Text(I18n.T("全部原文快照", "All source snapshots"),16),Button(I18n.T("移除副本…", "Remove copies…"),()=>Clean("snapshots"))),message)));
  Note(I18n.T("清理不会修改来源文件或移除模型。图片缓存可在下次同步或预览时重建。关闭快照后可移除已有副本；此前指向副本的链接会失效。", "Cleanup keeps your files and models intact. Image caches rebuild on sync or preview. After disabling snapshots you can remove existing copies. Links to those copies will stop working."));
 }
}
