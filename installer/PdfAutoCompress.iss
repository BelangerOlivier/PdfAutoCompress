; Inno Setup script for PDF Auto-Compress (per-user, no admin).
;
; Build (version injected by CI):
;   ISCC /DMyAppVersion=1.2.3 installer\PdfAutoCompress.iss
;
; Expects the published tray output folder at ..\dist\tray\ (self-contained, not single-file;
; see .github\workflows\release.yml). Produces ..\dist\installer\PdfAutoCompressSetup.exe.

#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

#define MyAppName "PDF Auto-Compress"
#define MyAppExeName "PdfAutoCompress.Tray.exe"
#define MyAppPublisher "Olivier Belanger"
#define MyAppUrl "https://github.com/BelangerOlivier/PdfAutoCompress"

; If gs isn't found on the machine, the installer downloads it (pinned version)
#define GsVersion "10080"
#define GsUrl "https://github.com/ArtifexSoftware/ghostpdl-downloads/releases/download/gs" + GsVersion + "/gs" + GsVersion + "w64.exe"
#define GsSha256 "52a91b8bf09298788d7a57b9206127026c23eacd75405f0a131e26dc381dce50"
#define GsDownloadPageUrl "https://ghostscript.com/releases/gsdnld.html"

[Setup]
; AppId uniquely identifies this app across versions — never change it.
AppId={{D0573C90-B565-4B63-B046-32479F18C797}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppUrl}
AppSupportURL={#MyAppUrl}

; Per-user install, no elevation — matches the app's asInvoker manifest and %LOCALAPPDATA%/HKCU model.
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\PdfAutoCompress
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes

; Close the running app before upgrading and restart it afterwards — this is what removes the
; old "kill the process first" pain. The mutex name matches Program.cs's single-instance mutex.
AppMutex=PdfAutoCompress.SingleInstance
CloseApplications=force
RestartApplications=no

SetupIconFile=..\src\PdfAutoCompress.Tray\app.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
WizardStyle=modern
OutputDir=..\dist\installer
OutputBaseFilename=PdfAutoCompressSetup
Compression=lzma2/ultra64
SolidCompression=yes

[Tasks]
Name: "startup"; Description: "Launch automatically when I sign in to Windows"; GroupDescription: "Startup:"

[Files]
Source: "..\dist\tray\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; \
    Excludes: "*.pdb,createdump.exe,mscordbi.dll,mscordaccore*.dll,msquic.dll"

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"

[Registry]
; Autostart via the same HKCU Run value StartupManager uses, so the two stay consistent.
; Removed on uninstall (uninsdeletevalue); only written when the Startup task is selected.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; \
    ValueName: "PdfAutoCompress"; ValueData: """{app}\{#MyAppExeName}"" --startup"; \
    Flags: uninsdeletevalue; Tasks: startup

[Run]
; Launch the app right after an interactive install (skipped for /SILENT release-time builds).
Filename: "{app}\{#MyAppExeName}"; Description: "Start {#MyAppName}"; \
    Flags: nowait postinstall skipifsilent

; Relaunch after a SILENT in-app auto-update. The running app invokes the installer with
; "/SILENT /RELAUNCH=1"; the postinstall entry above is skipped when silent, so this one
; (gated on the flag) brings the app back. Normal /SILENT release builds don't pass it.
Filename: "{app}\{#MyAppExeName}"; Flags: nowait; Check: WantRelaunch

; NOTE: user settings in %APPDATA%\PdfAutoCompress are intentionally left in place on uninstall.

[Code]
var
  GsDownloadPage: TDownloadWizardPage;
  GsNeeded: Boolean;
  GsDownloaded: Boolean;

function WantRelaunch(): Boolean;
begin
  Result := ExpandConstant('{param:RELAUNCH|0}') = '1';
end;

function HasGhostscriptUnder(const Root: String): Boolean;
var
  FindRec: TFindRec;
  BinDir: String;
begin
  Result := False;
  if (Root = '') or not DirExists(Root) then Exit;

  if FindFirst(Root + '\*', FindRec) then
  try
    repeat
      if ((FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0)
         and (FindRec.Name <> '.') and (FindRec.Name <> '..') then
      begin
        BinDir := Root + '\' + FindRec.Name + '\bin\';
        if FileExists(BinDir + 'gswin64c.exe') or FileExists(BinDir + 'gswin32c.exe') then
        begin
          Result := True;
          Exit;
        end;
      end;
    until not FindNext(FindRec);
  finally
    FindClose(FindRec);
  end;
end;

function IsGhostscriptInstalled(): Boolean;
var
  Path: String;
begin
  Result := HasGhostscriptUnder(GetEnv('ProgramW6432') + '\gs')
         or HasGhostscriptUnder(ExpandConstant('{commonpf32}') + '\gs');
  if Result then Exit;

  { Fallback to PATH }
  Path := GetEnv('PATH');
  Result := (FileSearch('gswin64c.exe', Path) <> '') or (FileSearch('gswin32c.exe', Path) <> '');
end;

procedure WarnGhostscriptMissing();
begin
  SuppressibleMsgBox(
    'Ghostscript could not be installed automatically. ' + #13#10 +
    'PDF Auto-Compress needs it to compress files, so please install it from:' + #13#10 +
    '{#GsDownloadPageUrl}' + #13#10#13#10 +
    'You can also set its location in the app settings.',
    mbInformation, MB_OK, IDOK);
end;

procedure InitializeWizard();
begin
  { Skip when silent so the in-app auto-update (/SILENT) never downloads or shows a UAC prompt }
  GsNeeded := (not WizardSilent) and (not IsGhostscriptInstalled());
  GsDownloaded := False;
  GsDownloadPage := CreateDownloadPage(
    SetupMessage(msgWizardPreparing), SetupMessage(msgPreparingDesc), nil);
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo,
  MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := MemoDirInfo;
  if MemoTasksInfo <> '' then
    Result := Result + NewLine + NewLine + MemoTasksInfo;
  if GsNeeded then
    Result := Result + NewLine + NewLine + 'Ghostscript:' + NewLine + Space +
      'Not found. It will be downloaded and installed (requires administrator permission).';
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;

  if (CurPageID = wpReady) and GsNeeded then
  begin
    GsDownloadPage.Clear;
    GsDownloadPage.Add('{#GsUrl}', 'gs-setup.exe', '{#GsSha256}');
    GsDownloadPage.Show;
    try
      try
        GsDownloadPage.Download;
        GsDownloaded := True;
      except
        { Carry on without Ghostscript }
        Log('Ghostscript download failed: ' + GetExceptionMessage);
        WarnGhostscriptMissing();
      end;
    finally
      GsDownloadPage.Hide;
    end;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
begin
  if (CurStep = ssPostInstall) and GsNeeded and GsDownloaded then
  begin
    { Elevate process for gs }
    if not ShellExec('runas', ExpandConstant('{tmp}\gs-setup.exe'), '/S', '',
                     SW_SHOWNORMAL, ewWaitUntilTerminated, ResultCode) then
    begin
      Log('Ghostscript setup was not launched: ' + SysErrorMessage(ResultCode));
      WarnGhostscriptMissing();
    end
    else if (ResultCode <> 0) or not IsGhostscriptInstalled() then
    begin
      Log('Ghostscript setup finished with exit code ' + IntToStr(ResultCode));
      WarnGhostscriptMissing();
    end;
  end;
end;
