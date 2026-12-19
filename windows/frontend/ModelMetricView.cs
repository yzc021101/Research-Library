using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using System.Text.Json.Nodes;

namespace ResearchLibrary;

public sealed partial class MainWindow {
 FrameworkElement ModelMetricView(){
  var company=new TextBox{PlaceholderText=I18n.T("公司、代码或模型文件名", "Company, ticker or model file")};
  var metric=new TextBox{Text=I18n.T("营业收入", "Revenue"),PlaceholderText=I18n.T("指标，例如云收入", "Metric, e.g. cloud revenue")};
  var year=new NumberBox{Value=DateTime.Today.Year,Minimum=2000,Maximum=2099,Width=112};
  var result=new StackPanel{Spacing=6};
  var fields=new StackPanel{Spacing=8};
  bool busy=false;
  async Task Lookup(string? doc=null){
   if(busy || !double.IsFinite(year.Value) || string.IsNullOrWhiteSpace(metric.Text) || (doc==null && string.IsNullOrWhiteSpace(company.Text)))return;
   busy=true;
   fields.IsHitTestVisible=false;
   company.IsEnabled=metric.IsEnabled=year.IsEnabled=false;
   result.Children.Clear();
   result.Children.Add(Text(I18n.T("正在核对工作簿…", "Checking workbook…"),14,true));
   try{
    var response=await engine.Tool("lookup_model_metric",new{company_terms=doc==null?new[]{company.Text}:Array.Empty<string>(),metric=metric.Text,year=(int)year.Value,doc_id=doc});
    result.Children.Clear();
    result.Children.Add(Text(S(response,"message",I18n.T("服务暂时无法返回结果。", "The service can’t return results right now."))));
    foreach(var entry in response["documents"]?.AsArray()??new JsonArray()){
     if(entry is not JsonObject item)continue;
     string id=S(item,"doc_id");
     result.Children.Add(Button(S(item,"file_name"),()=>Lookup(id)));
    }
   }catch{result.Children.Clear();throw;}
   finally{busy=false;fields.IsHitTestVisible=true;company.IsEnabled=metric.IsEnabled=year.IsEnabled=true;}
  }
  var button=Button(I18n.T("查指标", "Look up"),()=>Lookup(),true);
  company.TextChanged+=(_,_)=>result.Children.Clear();
  metric.TextChanged+=(_,_)=>result.Children.Clear();
  year.ValueChanged+=(_,_)=>result.Children.Clear();
  fields.Children.Add(company);
  fields.Children.Add(Row(metric,year));
  fields.Children.Add(button);
  fields.Children.Add(result);
  return new Expander{Header=I18n.T("查 Excel 模型指标（实验性）", "Excel model lookup (experimental)"),Content=fields,HorizontalAlignment=HorizontalAlignment.Stretch,HorizontalContentAlignment=HorizontalAlignment.Stretch};
 }
}
