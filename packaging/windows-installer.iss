#define AppVersion "0.6.15"
[Setup]
AppId={{4632A797-83A8-460E-A78D-5370CBA5C2F7}
AppName={cm:ProductName}
AppVersion={#AppVersion}
AppPublisher=research_library contributors
AppPublisherURL=https://github.com/yzc021101/Research-Library
DefaultDirName={localappdata}\Programs\research_library
DefaultGroupName={cm:ProductName}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.22000
WizardStyle=modern
DisableProgramGroupPage=yes
DisableDirPage=no
LicenseFile=..\LICENSE
OutputDir=..\dist
OutputBaseFilename=research_library-windows-x64-setup
SetupIconFile=..\windows\frontend\Assets\AppIcon.ico
UninstallDisplayIcon={app}\app\ResearchLibrary.Windows.exe
Compression=lzma2/normal
SolidCompression=yes
LZMANumBlockThreads=2
CloseApplications=yes
RestartApplications=no
[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "ChineseSimplified.isl"
[CustomMessages]
english.ProductName=Research Library
chinesesimplified.ProductName=投研纵览
english.AddStart=Create a Start menu shortcut
chinesesimplified.AddStart=创建开始菜单快捷方式
english.AddDesktop=Create a desktop shortcut
chinesesimplified.AddDesktop=创建桌面快捷方式
english.ShortcutGroup=Shortcuts
chinesesimplified.ShortcutGroup=快捷方式
english.LaunchApp=Open Research Library
chinesesimplified.LaunchApp=打开投研纵览
english.CloseClients=Research Library or its MCP server is still in use. Close connected AI clients and try uninstalling again.
chinesesimplified.CloseClients=投研纵览或其 MCP 仍在使用。请关闭调用它的 AI 客户端后重新卸载。
[Tasks]
Name: "startmenu"; Description: "{cm:AddStart}"; GroupDescription: "{cm:ShortcutGroup}"
Name: "desktopicon"; Description: "{cm:AddDesktop}"; GroupDescription: "{cm:ShortcutGroup}"; Flags: unchecked
[Files]
Source: "..\build\release\research_library\*"; DestDir: "{app}\app"; Flags: ignoreversion recursesubdirs createallsubdirs
[Icons]
Name: "{userprograms}\{cm:ProductName}"; Filename: "{app}\app\ResearchLibrary.Windows.exe"; WorkingDir: "{app}\app"; Tasks: startmenu
Name: "{userdesktop}\{cm:ProductName}"; Filename: "{app}\app\ResearchLibrary.Windows.exe"; WorkingDir: "{app}\app"; Tasks: desktopicon
[Run]
Filename: "{app}\app\ResearchLibrary.Windows.exe"; Description: "{cm:LaunchApp}"; Flags: nowait postinstall skipifsilent

[Code]
var
  ManagedFiles: TArrayOfString;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Command, Expected, Relative, Target, Folder, AppFolder: String;
  ResultCode, I: Integer;
begin
  AppFolder := ExpandConstant('{app}\app');
  if CurUninstallStep = usUninstall then begin
    if FileExists(AppFolder + '\ResearchLibrary.Windows.exe') then begin
      if not Exec(AppFolder + '\ResearchLibrary.Windows.exe', '--prepare-uninstall', AppFolder,
        SW_HIDE, ewWaitUntilTerminated, ResultCode) or (ResultCode <> 0) then
        RaiseException(CustomMessage('CloseClients'));
    end;
    LoadStringsFromFile(AppFolder + '\installed-files.txt', ManagedFiles);
    Expected := '"' + AppFolder + '\ResearchLibrary.Windows.exe" --background';
    if RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'research_library', Command) then
      if CompareText(Command, Expected) = 0 then
        RegDeleteValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'research_library');
  end;
  if CurUninstallStep = usPostUninstall then begin
    { Auto-updates can add payload files not present in the original Inno log.
      Delete only the current package manifest, never wildcard user directories. }
    for I := 0 to GetArrayLength(ManagedFiles)-1 do begin
      Relative := ManagedFiles[I];
      StringChangeEx(Relative, '/', '\', True);
      if (Relative <> '') and (Pos('..', Relative) = 0) and (Pos(':', Relative) = 0)
         and (Copy(Relative,1,1) <> '\') and (Copy(Relative,1,1) <> '/') then begin
        Target := AppFolder + '\' + Relative;
        DeleteFile(Target);
        Folder := ExtractFileDir(Target);
        while (Length(Folder) > Length(AppFolder)) and RemoveDir(Folder) do
          Folder := ExtractFileDir(Folder);
      end;
    end;
    RemoveDir(AppFolder);
    { The separate library, models, original files and other startup entries stay intact. }
  end;
end;
