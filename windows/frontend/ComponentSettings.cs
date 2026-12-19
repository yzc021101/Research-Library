using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using System.Text.Json.Nodes;
using Windows.Storage.Pickers;
using WinRT.Interop;
namespace ResearchLibrary;
public sealed partial class MainWindow {
 StackPanel? componentPanel;string componentFingerprint="";
 void ComponentSettings(){
  Heading(I18n.T("运行环境与可选组件", "Runtime and optional components"));
  Body.Children.Add(Card(Row(Stack(Text(I18n.T("Microsoft Visual C++ x64 运行库", "Microsoft Visual C++ x64 Runtime"),16),Text(RuntimeSetup.Available()?I18n.T("系统运行库已就绪", "System runtime ready"):I18n.T("需要安装微软运行库", "Microsoft runtime required"),14,true)),Button(I18n.T("下载并安装运行库", "Download and install runtime"),async()=>{await RuntimeSetup.Install();await Refresh(false);} ))));
  Body.Children.Add(Card(Row(Stack(Text(I18n.T("基础运行环境", "Core runtime"),16),Text(Engine.Available?I18n.T("已就绪 · 完整发行版自带 Python、.NET 和基础依赖", "Ready · Python, .NET and core dependencies included"):I18n.T("运行环境缺失 · 请下载完整发行版，并保留整个解压目录", "Runtime missing · Download the full release and keep the extracted folder intact"),14,true)),Button(I18n.T("下载完整安装包", "Download full installer"),()=>Windows.System.Launcher.LaunchUriAsync(new Uri(Engine.ReleaseURL)).AsTask()))));
  Body.Children.Add(Row(Text(I18n.T("官方组件来源", "Official sources"),14),Actions(Button("Python",()=>Windows.System.Launcher.LaunchUriAsync(new Uri("https://www.python.org/downloads/")).AsTask()),Button("OCR",()=>Windows.System.Launcher.LaunchUriAsync(new Uri("https://tesseract-ocr.github.io/tessdoc/Installation.html")).AsTask()),Button("LibreOffice",()=>Windows.System.Launcher.LaunchUriAsync(new Uri("https://www.libreoffice.org/download/download-libreoffice/")).AsTask()))));
  Note(I18n.T("基础运行环境随完整安装包提供，无需单独安装 Python。OCR 和旧版 Office 转换器按需下载，校验后安装到本应用资料库目录。安装或移除后重启服务。系统已有组件只复用，不会被卸载。", "The full installer includes Python. OCR and the legacy Office converter are optional downloads. The app verifies each package before installing it in your library folder. Restart the service after adding or removing a component. Existing system components stay installed."));
  Body.Children.Add(Row(Text(I18n.T("AGPL-3.0 开源软件", "Open source under AGPL-3.0"),14),Button(I18n.T("许可证与对应源码", "License and source code"),()=>Windows.System.Launcher.LaunchUriAsync(new Uri("https://github.com/yzc021101/Research-Library/tree/v0.6.15")).AsTask())));
  componentPanel=new StackPanel{Spacing=12};Body.Children.Add(componentPanel);componentFingerprint="";UpdateComponents();
 }
 static string Size(JsonNode? n)=>(n?.GetValue<long>()??0)==0 ? "0 KB" : $"{n!.GetValue<long>()/1048576d:F1} MB";
 async Task ImportComponent(JsonNode item){
  var picker=new FileOpenPicker();InitializeWithWindow.Initialize(picker,WindowNative.GetWindowHandle(this));picker.FileTypeFilter.Add(".zip");var file=await picker.PickSingleFileAsync();
  if(file!=null)await engine.Request("/components/install",new{id=S(item,"id"),path=file.Path});await Refresh(false);
 }
 void UpdateComponents(){
  if(componentPanel==null)return;
  var data=status["components"];string fingerprint=data?.ToJsonString()??"offline";if(fingerprint==componentFingerprint)return;componentFingerprint=fingerprint;componentPanel.Children.Clear();
  if(data==null){componentPanel.Children.Add(Text(I18n.T("启动服务后可检查并安装可选组件。基础环境缺失时请使用上方完整安装包入口。", "Start the service to check and install optional components. If the runtime is missing, download the full installer above."),14,true));return;}
  var job=data["job"];bool installing=new[]{"downloading","installing"}.Contains(S(job,"phase"));
  foreach(var node in data["items"]?.AsArray()??new JsonArray()){
   var item=node!;bool installed=item["installed"]?.GetValue<bool>()==true,external=item["external"]?.GetValue<bool>()==true;
   string detail=installed?I18n.T("已安装 · ", "Installed · ")+Size(item["installed_bytes"]):external?I18n.T("复用本机组件，无需重复安装", "Using the existing system installation"):I18n.T("下载 ", "Download ")+Size(item["download_bytes"])+I18n.T(" · 安装后 ", " · Installed size ")+Size(item["expanded_bytes"]);
   var buttons=new List<Button>();
   if(installed){buttons.Add(Button(I18n.T("移除…", "Remove…"),async()=>{
     var dialog=new ContentDialog{XamlRoot=Shell.XamlRoot,Title=I18n.T("移除可选组件？", "Remove this component?"),Content=I18n.T("保留已经录入的资料、文字和索引。只移除本应用管理的组件。", "This removes only components managed by the app. Imported files, text and indexes will stay intact."),PrimaryButtonText=I18n.T("移除", "Remove"),CloseButtonText=I18n.T("取消", "Cancel")};
     if(await dialog.ShowAsync()==ContentDialogResult.Primary)await engine.Request("/components/remove",new{id=S(item,"id")});await Refresh(false);
   }));}else{
    var download=Button(I18n.T("下载并安装", "Download and install"),async()=>{await engine.Request("/components/install",new{id=S(item,"id")});await Refresh(false);});
    download.IsEnabled=!external&&!string.IsNullOrWhiteSpace(S(item,"url"));buttons.Add(download);
    buttons.Add(Button(I18n.T("导入组件包…", "Import package…"),()=>ImportComponent(item)));
   }
   var description=Stack(Text(ServiceText.Message(S(item,"name")),16),Text(S(item,"description"),14,true),Text(detail,14,true));
   if(!installed&&!external&&string.IsNullOrWhiteSpace(S(item,"url")))description.Children.Add(Text(I18n.T("发布者尚未提供此组件的下载地址。", "The publisher has not provided a download link for this component."),14,true));
   if(Uri.TryCreate(S(item,"url"),UriKind.Absolute,out var source)&&source.Scheme=="https")buttons.Add(Button(I18n.T("下载来源", "Download source"),()=>Windows.System.Launcher.LaunchUriAsync(source).AsTask()));
   var actions=AdaptiveLayout.Actions(buttons);
   actions.IsHitTestVisible=!installing&&status["busy"]?.GetValue<bool>()!=true&&status["model_busy"]?.GetValue<bool>()!=true;
   actions.Opacity=actions.IsHitTestVisible?1:0.5;
   componentPanel.Children.Add(Card(Row(description,actions)));
  }
  if(installing){
   string caption=S(job,"phase")=="downloading"?I18n.T("正在下载 ", "Downloading ")+Size(job?["done"])+" / "+Size(job?["total"]):I18n.T("正在校验和安装组件…", "Verifying and installing component…");
   componentPanel.Children.Add(Row(Text(caption,14),Button(I18n.T("取消", "Cancel"),async()=>{await engine.Request("/components/cancel",new{});await Refresh(false);} )));
   componentPanel.Children.Add(new ProgressBar{Minimum=0,Maximum=Math.Max(1,job?["total"]?.GetValue<long>()??1),Value=job?["done"]?.GetValue<long>()??0,IsIndeterminate=S(job,"phase")!="downloading"});
  }
  if(job?["message"]!=null)componentPanel.Children.Add(Text(S(job,"message"),14,true));
  if(job?["error"]!=null)componentPanel.Children.Add(Text(S(job,"error"),14,true));
 }
}
