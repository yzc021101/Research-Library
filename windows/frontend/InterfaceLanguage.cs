using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using System.Globalization;

namespace ResearchLibrary;

internal static class I18n {
    static string FileName => Path.Combine(Engine.Root,"data","ui-language.txt");
    static string Load() {
        try { return File.ReadAllText(FileName) switch {"en"=>"en","zh"=>"zh",_=>"auto"}; }
        catch (IOException) { return "auto"; }
        catch (UnauthorizedAccessException) { return "auto"; }
    }
    internal static string Choice { get; private set; } = Load();
    internal static bool English => Choice=="auto" ? CultureInfo.CurrentUICulture.TwoLetterISOLanguageName!="zh" : Choice=="en";
    internal static string T(string zh,string en) => English ? en : zh;
    internal static void Save(string code) {
        Directory.CreateDirectory(Path.GetDirectoryName(FileName)!);
        File.WriteAllText(FileName+".tmp",code);
        File.Move(FileName+".tmp",FileName,true);
        Choice=code;
    }
}

public sealed partial class MainWindow {
    void LocalizeShell() {
        Shell.Language=I18n.English?"en-US":"zh-CN";
        Title=AppTitleBar.Title=I18n.T("投研纵览","Research Library");
        foreach(var item in Navigation.MenuItems.OfType<NavigationViewItem>())
            item.Content=PageName(item.Tag.ToString()!);
        LibrarySettings.Content=PageName("settings");
        Identify(LibrarySettings,"SettingsItem",PageName("settings"));
        PageTitle.Text=PageName(page);
        SyncButton.Content=I18n.T("同步资料","Sync");
        CancelSyncButton.Content=I18n.T("取消同步","Cancel sync");
        if(client is "其他客户端" or "Other clients") client=I18n.T("其他客户端","Other clients");
        ServiceButton.Content=status.Count>0?I18n.T("停止服务","Stop service"):I18n.T("启动服务","Start service");
        ServiceLabel.Text=I18n.T("正在连接资料库","Connecting to library");
        CountLabel.Text=I18n.T("本机存储 · 原文可追溯","Local storage · Source citations");
    }

    FrameworkElement LanguageRow(Action? refreshGuide=null, Func<bool>? blocked=null) {
        var codes=new[]{"auto","zh","en"};
        var selector=new ComboBox {
            Width=180, ItemsSource=new[]{I18n.T("跟随系统","System default"),"简体中文","English"},
            SelectedIndex=Array.IndexOf(codes,I18n.Choice)
        };
        Identify(selector,"InterfaceLanguage","界面语言 / Language");
        selector.SelectionChanged+=async(_,_)=>{
            int index=selector.SelectedIndex;
            if(index<0 || codes[index]==I18n.Choice)return;
            if(blocked?.Invoke()==true){selector.SelectedIndex=Array.IndexOf(codes,I18n.Choice);return;}
            try { I18n.Save(codes[index]); }
            catch(Exception e) {
                selector.SelectedIndex=Array.IndexOf(codes,I18n.Choice);
                Notify(I18n.T("设置未保存","Settings not saved"),e.Message,InfoBarSeverity.Error);
                return;
            }
            Notice.IsOpen=false;
            LocalizeShell();
            try {
                refreshGuide?.Invoke();
                await Refresh(false);
                await Render();
            } catch(Exception ex) {
                Notify(I18n.T("操作未完成","Action incomplete"),ex.Message,InfoBarSeverity.Error);
            }
        };
        return Row(Text(I18n.T("界面语言 / Language","Language"),16),selector);
    }
}
