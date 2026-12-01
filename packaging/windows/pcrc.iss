; PC Remote Control — Inno Setup installer (built in CI on windows-latest)
#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\pkg\win\PC Remote Control"
#endif
#ifndef IconFile
  #define IconFile "..\..\ui\assets\icon.ico"
#endif
#ifndef OutDir
  #define OutDir "..\..\out"
#endif

[Setup]
AppId={{47FD5BCB-D68F-46E9-AB01-52D5432DBD09}
AppName=PC Remote Control
AppVersion={#MyAppVersion}
AppPublisher=PC Remote Control contributors
AppPublisherURL=https://github.com/ebiyepadedimaro-afk/Pc-remote-control-mcp
AppSupportURL=https://github.com/ebiyepadedimaro-afk/Pc-remote-control-mcp/issues
DefaultDirName={autopf}\PC Remote Control
DefaultGroupName=PC Remote Control
DisableProgramGroupPage=yes
OutputDir={#OutDir}
OutputBaseFilename=PC-Remote-Control-Setup-{#MyAppVersion}
Compression=lzma2
SolidCompression=yes
ArchiveExtraction=full
WizardStyle=modern
SetupIconFile={#IconFile}
UninstallDisplayIcon={app}\PCRemoteControl.exe
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"
Name: "tunnelclients"; Description: "Download cloudflared and ngrok (remote-access tunnels)"; GroupDescription: "Remote access:"
Name: "tailscale"; Description: "Install Tailscale (VPN service; asks for administrator approval)"; GroupDescription: "Remote access:"

[Icons]
Name: "{autoprograms}\PC Remote Control"; Filename: "{app}\PCRemoteControl.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\PC Remote Control"; Filename: "{app}\PCRemoteControl.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\PCRemoteControl.exe"; Description: "Launch PC Remote Control"; Flags: nowait postinstall skipifsilent

[Registry]
Root: HKCU; Subkey: "Environment"; ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}"; Check: NeedsAddPath('{app}'); Flags: preservestringtype

[UninstallDelete]
Type: files; Name: "{app}\cloudflared.exe"
Type: files; Name: "{app}\ngrok.exe"

[Code]
var
  UserPathBeforeInstall: String;
  TunnelFailures: String;

function SetEnvironmentVariableW(lpName, lpValue: String): Boolean;
  external 'SetEnvironmentVariableW@kernel32.dll stdcall';

function InitializeSetup(): Boolean;
begin
  if not RegQueryStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', UserPathBeforeInstall) then
    UserPathBeforeInstall := '';
  Result := True;
end;

function OnDownloadProgress(const Url, FileName: String; const Progress, ProgressMax: Int64): Boolean;
var
  Pct: Integer;
begin
  if not WizardSilent() then
  begin
    if ProgressMax > 0 then
    begin
      Pct := Integer((Progress * 100) / ProgressMax);
      WizardForm.StatusLabel.Caption := Format('Downloading %s (%d%%)', [ExtractFileName(FileName), Pct]);
    end
    else
      WizardForm.StatusLabel.Caption := 'Downloading ' + ExtractFileName(FileName);
    WizardForm.Refresh;
  end;
  Result := True;
end;

function OnExtractionProgress(const ArchiveName, FileName: String; const Progress, ProgressMax: Int64): Boolean;
begin
  if not WizardSilent() then
  begin
    WizardForm.StatusLabel.Caption := 'Extracting ' + ExtractFileName(FileName);
    WizardForm.Refresh;
  end;
  Result := True;
end;

procedure NoteTunnelFailure(const What: String);
begin
  TunnelFailures := TunnelFailures + '  - ' + What + #13#10;
end;

procedure FetchCloudflared();
var
  Tmp: String;
begin
  try
    DownloadTemporaryFile(
      'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe',
      'cloudflared.exe', '', @OnDownloadProgress);
    Tmp := ExpandConstant('{tmp}\cloudflared.exe');
    if not FileCopy(Tmp, ExpandConstant('{app}\cloudflared.exe'), False) then
      NoteTunnelFailure('cloudflared.exe');
  except
    NoteTunnelFailure('cloudflared.exe (https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/downloads/)');
  end;
end;

procedure FetchNgrok();
var
  Zip: String;
begin
  try
    DownloadTemporaryFile(
      'https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-windows-amd64.zip',
      'ngrok.zip', '', @OnDownloadProgress);
    Zip := ExpandConstant('{tmp}\ngrok.zip');
    ExtractArchive(Zip, ExpandConstant('{app}'), '', False, @OnExtractionProgress);
  except
    NoteTunnelFailure('ngrok.exe (https://ngrok.com/download)');
  end;
end;

procedure InstallTailscale();
var
  Msi: String;
  ResultCode: Integer;
begin
  try
    DownloadTemporaryFile(
      'https://pkgs.tailscale.com/stable/tailscale-setup-latest-amd64.msi',
      'tailscale-setup.msi', '', @OnDownloadProgress);
    Msi := ExpandConstant('{tmp}\tailscale-setup.msi');
    if not ShellExec('runas', 'msiexec.exe', '/i "' + Msi + '" /qn /norestart',
      '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
      NoteTunnelFailure('Tailscale (administrator approval was declined)')
    else if (ResultCode <> 0) and (ResultCode <> 3010) then
      NoteTunnelFailure('Tailscale (installer code ' + IntToStr(ResultCode) + ')');
  except
    NoteTunnelFailure('Tailscale (https://tailscale.com/download/windows)');
  end;
end;

procedure InstallTunnelClients();
begin
  TunnelFailures := '';
  if IsTaskSelected('tunnelclients') then
  begin
    FetchCloudflared();
    FetchNgrok();
  end;
  // Tailscale's MSI installs a system service, so it needs elevation; a
  // silent install cannot answer the UAC prompt, so leave it to an
  // interactive run rather than hanging.
  if IsTaskSelected('tailscale') and not WizardSilent() then
    InstallTailscale();
  if (TunnelFailures <> '') and not WizardSilent() then
    MsgBox('Some remote-access clients were not installed:' + #13#10 + #13#10 +
      TunnelFailures + #13#10 +
      'You can install them later from their download pages; the rest of the app works normally.',
      mbInformation, MB_OK);
end;

function NeedsAddPath(Param: string): Boolean;
var
  OrigPath: string;
begin
  if not RegQueryStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', OrigPath) then
  begin
    Result := True;
    exit;
  end;
  Result := Pos(';' + ExpandConstant(Param) + ';', ';' + OrigPath + ';') = 0;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  AppPath: String;
  ProcPath: String;
begin
  if CurStep <> ssPostInstall then
    exit;
  // With no user PATH, "{olddata};{app}" would begin with an empty entry,
  // which Windows may treat as the current directory: write it clean.
  if Trim(UserPathBeforeInstall) = '' then
    RegWriteExpandStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', ExpandConstant('{app}'));
  // The server looks for its tunnel clients beside pcrc-server.exe first;
  // fetch them there, then hand the launch below a PATH that finds them.
  InstallTunnelClients();
  // [Run] starts the app from this installer process, whose environment
  // predates the [Registry] PATH update above. Give the app this install
  // folder (and Tailscale's, when its MSI installed) on its PATH so it finds
  // pcrc-server.exe and its clients on the first launch.
  AppPath := ExpandConstant('{app}') + ';' + ExpandConstant('{commonpf}\Tailscale');
  ProcPath := ExpandConstant('{%PATH}');
  if ProcPath <> '' then
    AppPath := AppPath + ';' + ProcPath;
  SetEnvironmentVariableW('PATH', AppPath);
end;
