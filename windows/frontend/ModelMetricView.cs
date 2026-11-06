using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using System.Text.Json.Nodes;

namespace ResearchLibrary;

public sealed partial class MainWindow {
 FrameworkElement ModelMetricView(){
  var company=new TextBox{PlaceholderText="公司、代码或模型文件名"};
  var metric=new TextBox{Text="营业收入",PlaceholderText="指标，例如云收入"};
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
   result.Children.Add(Text("正在核对工作簿…",14,true));
   try{
    var response=await engine.Tool("lookup_model_metric",new{company_terms=doc==null?new[]{company.Text}:Array.Empty<string>(),metric=metric.Text,year=(int)year.Value,doc_id=doc});
    result.Children.Clear();
    result.Children.Add(Text(S(response,"message","服务暂时无法返回结果。")));
    foreach(var entry in response["documents"]?.AsArray()??new JsonArray()){
     if(entry is not JsonObject item)continue;
     string id=S(item,"doc_id");
     result.Children.Add(Button(S(item,"file_name"),()=>Lookup(id)));
    }
   }catch{result.Children.Clear();throw;}
   finally{busy=false;fields.IsHitTestVisible=true;company.IsEnabled=metric.IsEnabled=year.IsEnabled=true;}
  }
  var button=Button("查指标",()=>Lookup(),true);
  company.TextChanged+=(_,_)=>result.Children.Clear();
  metric.TextChanged+=(_,_)=>result.Children.Clear();
  year.ValueChanged+=(_,_)=>result.Children.Clear();
  fields.Children.Add(company);
  fields.Children.Add(Row(metric,year));
  fields.Children.Add(button);
  fields.Children.Add(result);
  return new Expander{Header="查 Excel 模型指标（实验性）",Content=fields,HorizontalAlignment=HorizontalAlignment.Stretch,HorizontalContentAlignment=HorizontalAlignment.Stretch};
 }
}
