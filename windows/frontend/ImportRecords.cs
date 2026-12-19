using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using System.Text.Json.Nodes;
namespace ResearchLibrary;
public sealed partial class MainWindow {
 StackPanel? importPanel;
 string importFingerprint="";
 bool failedImportsExpanded=true,partialImportsExpanded=true,readyImportsExpanded=false,skippedImportsExpanded=false;
 async Task RetryImports(string? path=null){
  // Button already runs this action inside Guard; nesting it would discard every click.
  if(status["busy"]?.GetValue<bool>()==true)return;
  var result=await engine.Request("/imports/retry",path==null?new{}:(object)new{path});
  Notify(result["accepted"]?.GetValue<bool>()==true?I18n.T("已开始重试未完整入库文件", "Retrying incomplete imports"):I18n.T("请等待当前任务完成后重试", "Wait for the current task to finish and try again."));
  importFingerprint="";await Refresh(false);
 }
 void ImportRecords(){
  Heading(I18n.T("入库记录", "Import history"));
  importPanel=new StackPanel{Spacing=12};Body.Children.Add(importPanel);
  importFingerprint="";UpdateImportRecords();
 }
 void UpdateImportRecords(){
  if(importPanel==null)return;
  string fingerprint=(status["sources"]?.ToJsonString()??"[]")+(settings["source_folders"]?.ToJsonString()??"[]")+S(status,"busy");
  if(fingerprint==importFingerprint)return;
  importFingerprint=fingerprint;importPanel.Children.Clear();
  var records=(status["sources"]?.AsArray()??new()).Where(x=>x!=null&&IsCurrentSource(S(x,"path"))).ToArray();
  importPanel.Children.Add(ImportGroup(records.Where(x=>S(x,"state")=="failed").ToArray(),true));
  importPanel.Children.Add(ImportGroup(records.Where(x=>S(x,"state")=="partial").ToArray(),true,true));
  importPanel.Children.Add(ImportGroup(records.Where(x=>S(x,"state")=="ready").ToArray(),false));
  importPanel.Children.Add(ImportGroup(records.Where(x=>S(x,"state")=="skipped").ToArray(),false,false,true));
 }
 Expander ImportGroup(JsonNode?[] records,bool failed,bool partial=false,bool skipped=false){
  var heading=Text((I18n.English ? $"{(skipped?"Skipped · No searchable text":partial?"Partially imported":failed?"Failed":"Imported")} · {records.Length}" : $"{(skipped?"已跳过：无可检索文字":partial?"部分入库":failed?"导入失败":"已入库")} · {records.Length} 份"),16);
  heading.IsTextSelectionEnabled=false;
  var header=new StackPanel{Orientation=Orientation.Horizontal,Spacing=10};
  var icon=new FontIcon{Glyph=failed?"\uE783":"\uE73E",FontSize=18};
  if(failed&&records.Length>0){var red=new SolidColorBrush(partial?Microsoft.UI.Colors.DarkOrange:Microsoft.UI.Colors.IndianRed);icon.Foreground=red;heading.Foreground=red;}
  header.Children.Add(icon);header.Children.Add(heading);
  var body=new StackPanel{Spacing=12};
  var group=new Expander{Header=header,Content=body,HorizontalAlignment=HorizontalAlignment.Stretch,HorizontalContentAlignment=HorizontalAlignment.Stretch};
  Identify(group,skipped?"SkippedImports":partial?"PartialImports":failed?"FailedImports":"ReadyImports",(I18n.English ? $"{(skipped?"Skipped · No searchable text":partial?"Partially imported":failed?"Failed":"Imported")}, {records.Length} files" : $"{(skipped?"已跳过：无可检索文字":partial?"部分入库":failed?"导入失败":"已入库")}，{records.Length} 份"));
  bool populated=false;
  void Populate(){
   if(populated)return;populated=true;
   if(records.Length==0){body.Children.Add(Text(failed?I18n.T("没有失败的导入记录", "No failed imports"):I18n.T("暂无已入库文档", "No documents imported yet"),14,true));return;}
   if(failed){var retryAll=Button(I18n.T("重试所有未完整入库文件", "Retry all incomplete imports"),()=>RetryImports());Identify(retryAll,"RetryAllImports",I18n.T("重试所有未完整入库文件", "Retry all incomplete imports"));retryAll.IsEnabled=status["busy"]?.GetValue<bool>()!=true;body.Children.Add(Row(Text(I18n.T("重新导入失败和部分入库的文件", "Retry failed and partial imports"),14,true),retryAll));}
   foreach(var record in records.OrderBy(x=>Path.GetFileName(S(x,"path")),StringComparer.OrdinalIgnoreCase)){
    string path=S(record,"path");
    var title=Text(Path.GetFileName(path),15);ToolTipService.SetToolTip(title,path);
    var details=Stack(title);
    string error=S(record,"error");
    if(error.Length>0)details.Children.Add(Text(error,14,true));
    else details.Children.Add(Text(path,13,true));
    var actions=new StackPanel{Orientation=Orientation.Horizontal,Spacing=8};
    if(failed){var retry=Button(I18n.T("重试", "Retry"),()=>RetryImports(path));Identify(retry,"RetryImport",I18n.T("重试 ", "Retry ")+Path.GetFileName(path));retry.IsEnabled=status["busy"]?.GetValue<bool>()!=true;actions.Children.Add(retry);}
    actions.Children.Add(Button(I18n.T("打开原文件", "Open original"),()=>OpenOriginal(path)));
    body.Children.Add(Card(Row(details,actions)));
   }
  }
  group.Expanding+=(_,_)=>{if(skipped)skippedImportsExpanded=true;else if(partial)partialImportsExpanded=true;else if(failed)failedImportsExpanded=true;else readyImportsExpanded=true;Populate();};
  group.Collapsed+=(_,_)=>{if(skipped)skippedImportsExpanded=false;else if(partial)partialImportsExpanded=false;else if(failed)failedImportsExpanded=false;else readyImportsExpanded=false;};
  group.IsExpanded=skipped?skippedImportsExpanded:partial?partialImportsExpanded:failed?failedImportsExpanded:readyImportsExpanded;
  if(group.IsExpanded)Populate();
  return group;
 }
}
