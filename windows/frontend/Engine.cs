using System.Diagnostics;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
namespace ResearchLibrary;
public sealed class Engine {
 public static string Runtime => Path.Combine(AppContext.BaseDirectory,"engine","research-library-engine.exe");
 public const string ReleaseURL="https://github.com/yzc021101/Research-Library/releases";
 // Development mode is opt-in; releases always use their bundled engine.
 public static bool Packaged => string.IsNullOrEmpty(Environment.GetEnvironmentVariable("RESEARCH_LIBRARY_DEV_ROOT")) || File.Exists(Path.Combine(AppContext.BaseDirectory,"distribution.json"));
 public static bool Available => File.Exists(Packaged?Runtime:Path.Combine(Root,".venv","Scripts","python.exe"));
 public static readonly string Root = Environment.GetEnvironmentVariable("RESEARCH_LIBRARY_ROOT") ?? (Packaged ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"research_library") : Environment.GetEnvironmentVariable("RESEARCH_LIBRARY_DEV_ROOT")!);
 static Engine(){
  foreach(var name in new[]{"data","logs","tmp","cache","inbox","components"})Directory.CreateDirectory(Path.Combine(Root,name));
  var file=Path.Combine(Root,"data","settings.json");
  if(!File.Exists(file))File.WriteAllText(file,JsonSerializer.Serialize(new{source_folders=new[]{Path.Combine(Root,"inbox")},top_k=8,search_mode="hybrid",auto_scan=true,scan_interval=30,start_service_on_launch=true,keep_in_menu_bar=true,app_managed=true}));
 }
 public static ProcessStartInfo ProcessInfo(string mode){
  var info=new ProcessStartInfo(Packaged?Runtime:Path.Combine(Root,".venv","Scripts","python.exe")){WorkingDirectory=Root,UseShellExecute=false,CreateNoWindow=true};
  if(Packaged)info.ArgumentList.Add(mode);else{info.ArgumentList.Add("-B");info.ArgumentList.Add(Path.Combine(Root,"src",mode+".py"));}
  info.Environment["RESEARCH_LIBRARY_ROOT"]=Root;info.Environment["PYTHONUTF8"]="1";return info;
 }
 private readonly HttpClient http=new(){Timeout=TimeSpan.FromSeconds(180)};
 private Process? owned;
 public async Task<JsonObject> Request(string route, object? body=null,CancellationToken cancellationToken=default){
  var info=JsonNode.Parse(await File.ReadAllTextAsync(Path.Combine(Root,"data","service.json")))!;
  int port=info["port"]!.GetValue<int>(); if(port<1||port>65535)throw new IOException(I18n.T("服务端口无效", "Invalid service port"));
  using var req=new HttpRequestMessage(body==null?HttpMethod.Get:HttpMethod.Post,$"http://127.0.0.1:{port}{route}");
  req.Headers.Authorization=new AuthenticationHeaderValue("Bearer",info["token"]!.GetValue<string>());
  if(body!=null)req.Content=new StringContent(JsonSerializer.Serialize(body),Encoding.UTF8,"application/json");
  using var res=await http.SendAsync(req,cancellationToken);var data=JsonNode.Parse(await res.Content.ReadAsStringAsync(cancellationToken))!.AsObject();
  if(!res.IsSuccessStatusCode)throw new IOException(ServiceText.Message(data["error"]?.ToString()??res.StatusCode.ToString()));return data;
 }
 public async Task<bool> Running(){try{using var timeout=new CancellationTokenSource(1500);await Request("/status",cancellationToken:timeout.Token);return true;}catch{return false;}}
 public async Task Start(){
  if(await Running())return;
  if(!Available)throw new IOException(I18n.T("运行环境缺失。请到设置 → 运行环境与可选组件下载完整安装包；解压时保留整个文件夹，无需单独安装 Python。", "Runtime missing. Download the full installer under Settings → Runtime and optional components. Keep the entire extracted folder. Python is included."));
  var info=ProcessInfo("backend");info.RedirectStandardError=true;info.RedirectStandardOutput=true;
  info.Environment["PYTHONUTF8"]="1";info.Environment["PYTHONDONTWRITEBYTECODE"]="1";
  owned=Process.Start(info)??throw new IOException(I18n.T("未能启动资料库服务", "Couldn’t start the library service"));
  _=Log(owned.StandardError,"backend-stderr.log");_=Log(owned.StandardOutput,"backend-stdout.log");
  for(int i=0;i<50;i++){if(await Running())return;if(owned.HasExited)throw new IOException(I18n.T("服务未能启动，请查看 app\\logs 中的日志。", "The service couldn’t start. Check app\\logs."));await Task.Delay(200);}
  throw new TimeoutException(I18n.T("服务启动超时，请重试。", "The service took too long to start. Try again."));
 }
 private static async Task Log(StreamReader reader,string name){
  // Drain long-running backend logs incrementally instead of retaining them until exit.
  using var writer=new StreamWriter(new FileStream(Path.Combine(Root,"logs",name),FileMode.Append,FileAccess.Write,FileShare.ReadWrite)){AutoFlush=true};
  var buffer=new char[4096];int count;
  while((count=await reader.ReadAsync(buffer.AsMemory()))>0)await writer.WriteAsync(buffer.AsMemory(0,count));
 }
 public async Task Stop(){
  await Request("/shutdown",new{});
  for(int i=0;i<40;i++){if(!await Running())return;await Task.Delay(200);}
  throw new TimeoutException(I18n.T("服务仍在结束任务，请稍后检查状态。", "The service is finishing a task. Check back shortly."));
 }
 public async Task<JsonObject> SaveSettings(object value){
  if(await Running())return await Request("/settings",value);
  var info=ProcessInfo("settings_cli");info.RedirectStandardInput=true;info.RedirectStandardOutput=true;info.RedirectStandardError=true;
  using var process=Process.Start(info)??throw new IOException(I18n.T("无法保存设置。", "Couldn’t save settings."));
  var output=process.StandardOutput.ReadToEndAsync();var error=process.StandardError.ReadToEndAsync();
  await process.StandardInput.WriteAsync(JsonSerializer.Serialize(value));process.StandardInput.Close();await process.WaitForExitAsync();
  if(process.ExitCode!=0)throw new IOException(await error);
  return JsonNode.Parse(await output)!.AsObject();
 }
 public async Task CloseOwned(){if(owned!=null&&!owned.HasExited){try{await Stop();await owned.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(8));}catch{if(!owned.HasExited)owned.Kill(true);}}}
 public Task<JsonObject> Tool(string name,object? arguments=null)=>Request("/tool",new{name,arguments=arguments??new{}});
 public static JsonObject DiskSettings()=>JsonNode.Parse(File.ReadAllText(Path.Combine(Root,"data","settings.json")).TrimStart('\uFEFF'))!.AsObject();
}
public static class MCPConfiguration {
 public const string Name="research_library";
 public static string Python=>Path.Combine(Engine.Root,".venv","Scripts","python.exe");
 public static string Server=>Path.Combine(Engine.Root,"src","server.py");
 public static string Create(string client){
  if(Engine.Packaged){
   string command=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),"cmd.exe");
   string launcher=Path.Combine(Engine.Root,"run-mcp.cmd");
   if(client=="Codex")return $"[mcp_servers.{Name}]\ncommand = '{command}'\nargs = ['/d', '/c', '{launcher}']\nstartup_timeout_sec = 180\ntool_timeout_sec = 180\n\n[mcp_servers.{Name}.env]\nRESEARCH_LIBRARY_ROOT = '{Engine.Root}'\nRESEARCH_LIBRARY_ENGINE = '{Engine.Runtime}'\n";
   if(client=="Claude Code")return $"claude mcp add --transport stdio --scope user --env RESEARCH_LIBRARY_ROOT=\"{Engine.Root}\" --env RESEARCH_LIBRARY_ENGINE=\"{Engine.Runtime}\" {Name} -- \"{command}\" /d /c \"{launcher}\"";
   var packagedServer=new JsonObject{["command"]=command,["args"]=new JsonArray("/d","/c",launcher),["env"]=new JsonObject{["RESEARCH_LIBRARY_ROOT"]=Engine.Root,["RESEARCH_LIBRARY_ENGINE"]=Engine.Runtime}};
   if(client=="VS Code")packagedServer["type"]="stdio";
   return new JsonObject{[client=="VS Code"?"servers":"mcpServers"]=new JsonObject{[Name]=packagedServer}}.ToJsonString(new JsonSerializerOptions{WriteIndented=true});
  }
  if(client=="Codex")return $"[mcp_servers.{Name}]\ncommand = '{Python}'\nargs = ['-B', '{Server}']\nstartup_timeout_sec = 180\ntool_timeout_sec = 180\n\n[mcp_servers.{Name}.env]\nPYTHONUTF8 = '1'\n";
  if(client=="Claude Code")return $"claude mcp add --transport stdio --scope user {Name} -- \"{Python}\" -B \"{Server}\"";
  var server=new JsonObject{["command"]=Python,["args"]=new JsonArray("-B",Server),["env"]=new JsonObject{["PYTHONUTF8"]="1"}};
  if(client=="VS Code")server["type"]="stdio";
  return new JsonObject{[client=="VS Code"?"servers":"mcpServers"]=new JsonObject{[Name]=server}}.ToJsonString(new JsonSerializerOptions{WriteIndented=true});
 }
 public static string Destination(string client)=>client switch{"Codex"=>@"%USERPROFILE%\.codex\config.toml","WorkBuddy"=>@"%USERPROFILE%\.workbuddy\mcp.json","Cursor"=>@"%USERPROFILE%\.cursor\mcp.json","VS Code"=>I18n.T(@"项目目录\.vscode\mcp.json", @"Project folder\.vscode\mcp.json"),"Claude Code"=>I18n.T("在 PowerShell 中执行，写入用户级配置", "Run in PowerShell to configure your user account"),_=>I18n.T("客户端的本地 MCP 配置", "Local MCP settings in your client")};
 public static string Steps(string client)=>client switch{
  "Codex"=>I18n.T("1. 将下方服务条目合并到 config.toml，保留已有配置。\n2. 重新加载 MCP，必要时重启客户端。\n3. 调用 library_status 检查资料库。", "1. Add the server below to config.toml and keep your other settings.\n2. Reload MCP or restart the client if needed.\n3. Call library_status to check your library."),
  "WorkBuddy"=>I18n.T("1. 在连接器的 MCP 配置入口打开配置文件（不同版本入口名称可能不同）。\n2. 将下方 research_library 条目合并到 mcpServers，保存并保留其他服务。\n3. 在 MCP 列表启用并按提示信任该服务，再调用 library_status。", "1. Open the MCP configuration file from Connectors. The menu name varies by version.\n2. Add research_library to mcpServers, keep the other entries and save.\n3. Enable and trust the server in the MCP list, then call library_status."),
  "Claude Code"=>I18n.T("1. 确认已安装 Claude Code，打开 Windows PowerShell。\n2. 运行下方命令添加用户级服务；已有同名条目时先检查，避免重复配置。\n3. 用 claude mcp get research_library 检查条目，在 Claude Code 中用 /mcp 查看状态。", "1. Make sure Claude Code is installed and open Windows PowerShell.\n2. Check for an existing entry before running the command below to add the server for your account.\n3. Run claude mcp get research_library to check the entry and /mcp in Claude Code to check the connection."),
  "Cursor"=>I18n.T("1. 打开 Cursor 的 MCP 设置或下方全局配置文件。\n2. 将服务条目合并到 mcpServers，保留已有条目。\n3. 启用服务器，按客户端提示允许工具使用，再调用 library_status。", "1. Open MCP settings in Cursor or edit the global configuration file below.\n2. Add the server to mcpServers and keep your existing entries.\n3. Enable the server, approve tool access and call library_status."),
  "VS Code"=>I18n.T("1. 打开项目中的 .vscode/mcp.json。\n2. 将服务条目合并到 servers 并保存。\n3. 使用 MCP: List Servers 启动服务，按提示确认信任，再调用 library_status。", "1. Open .vscode/mcp.json in your project.\n2. Add the server to servers and save.\n3. Run MCP: List Servers, start the server, confirm trust and call library_status."),
  _=>I18n.T("1. 确认客户端支持本地 STDIO。\n2. 合并下方 JSON；表单模式需分别填写 command、args 和 env，不能只填启动路径。\n3. 重新加载并调用 library_status。仅支持远程 URL 的客户端无法直接使用此配置。", "1. Check that the client supports local STDIO.\n2. Merge the JSON below. If you use a form, enter command, args and env separately. The launch path alone is insufficient.\n3. Reload and call library_status. Clients that only support remote URLs cannot use this configuration.")};
 public static string Verify=>I18n.T("请调用 research_library 的 library_status，报告文档数量和来源文件夹，再用 search_passages 检索指定资料并用 read_unit 返回原文及准确位置（PDF 页码、幻灯片、正文块、工作表单元格或行号）。含 OCR 时请取回图片核验。工具不可用时请明确说明。", "Call library_status on research_library and report the document count and source folders. Use search_passages to find the requested material and read_unit to return the source text with its exact location (PDF page, slide, text block, spreadsheet cells or line numbers). For OCR, retrieve the image to verify the text. Tell me if the tools are unavailable.");
}
