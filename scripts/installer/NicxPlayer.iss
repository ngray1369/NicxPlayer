; NicxPlayer Setup. Build it with Package-NicxPlayer-Installer.cmd, which stages
; and checks the files first; compiling this file directly is not supported.
#ifndef StageDir
  #error Build this installer with Package-NicxPlayer-Installer.cmd.
#endif

#define AppName "NicxPlayer"
#define AppExe "veyra_qml_ui.exe"
#define InstallMarker "nicxplayer-installation.txt"

[Setup]
AppId=NicxPlayer.Win64
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=nicx
; Per-user install: NicxPlayer keeps its settings, logs and the Map Genie
; sign-in beside the program, so the folder must be writable without admin.
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
DisableProgramGroupPage=yes
AllowRootDirectory=no
UsePreviousAppDir=yes
CloseApplications=yes
RestartApplications=no
UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\{#AppExe}
SetupIconFile={#AppIcon}
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
LZMANumBlockThreads=4
OutputDir={#OutputDir}
OutputBaseFilename=NicxPlayer-{#AppVersion}-win64-setup
VersionInfoVersion={#AppVersion}.0
VersionInfoProductName={#AppName}
VersionInfoDescription={#AppName} Setup
VersionInfoCompany=nicx

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
en.InstallingWebView2=Installing Microsoft Edge WebView2 (needed for the Map Genie map and sign-in)...
en.WebView2Failed=Microsoft Edge WebView2 could not be installed. NicxPlayer will still run, but the map will open in your web browser instead of inside the app. You can install WebView2 later from https://developer.microsoft.com/microsoft-edge/webview2/
en.RemoveData=Also delete your NicxPlayer settings, logs, downloaded components and Map Genie sign-in?%n%nYour PlayStation sign-in is kept in Windows Credential Manager and is not affected.
en.UnsafeFolder=Choose a folder that is not the root of a drive.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#StageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#WebView2Bootstrapper}"; DestDir: "{tmp}"; DestName: "MicrosoftEdgeWebview2Setup.exe"; Flags: deleteafterinstall; Check: NeedsWebView2

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; IconFilename: "{app}\{#AppExe}"
Name: "{group}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{userdesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{tmp}\MicrosoftEdgeWebview2Setup.exe"; Parameters: "/silent /install"; StatusMsg: "{cm:InstallingWebView2}"; Flags: waituntilterminated; Check: NeedsWebView2; AfterInstall: CheckWebView2
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent
; In-app update: NicxPlayer runs this Setup with /VERYSILENT /RELAUNCH=1 and closes;
; reopen it when the files are in place.
Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Flags: nowait; Check: RelaunchAfterUpdate

[Code]
const
  WebView2Client = 'Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}';

function WebView2Version(RootKey: Integer): String;
begin
  if not RegQueryStringValue(RootKey, WebView2Client, 'pv', Result) then
    Result := '';
  if Result = '0.0.0.0' then
    Result := '';
end;

{ The Evergreen WebView2 Runtime registers per machine (32-bit view) or per user. }
function NeedsWebView2: Boolean;
begin
  Result := (WebView2Version(HKLM32) = '') and (WebView2Version(HKCU) = '');
end;

function RelaunchAfterUpdate: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:RELAUNCH|0}') = '1');
end;

procedure CheckWebView2;
begin
  if NeedsWebView2 then
    SuppressibleMsgBox(CustomMessage('WebView2Failed'), mbInformation, MB_OK, IDOK);
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = wpSelectDir) and
     (Length(RemoveBackslashUnlessRoot(WizardDirValue)) <= 3) then begin
    SuppressibleMsgBox(CustomMessage('UnsafeFolder'), mbError, MB_OK, IDOK);
    Result := False;
  end;
end;

var
  OwnedFolder: Boolean;

{ Checked before any file is removed: the marker is one of the installed files. }
function InitializeUninstall: Boolean;
var
  Root: String;
  Data: AnsiString;
begin
  Root := RemoveBackslashUnlessRoot(ExpandConstant('{app}'));
  OwnedFolder := (Length(Root) > 3) and
    LoadStringFromFile(AddBackslash(Root) + '{#InstallMarker}', Data) and
    (Trim(String(Data)) = 'NicxPlayer.Win64');
  Result := True;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Root: String;
begin
  if (CurUninstallStep <> usPostUninstall) or not OwnedFolder or UninstallSilent then
    Exit;
  Root := RemoveBackslashUnlessRoot(ExpandConstant('{app}'));
  if not DirExists(Root) then
    Exit;
  if SuppressibleMsgBox(CustomMessage('RemoveData'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDNO) = IDYES then
    DelTree(Root, True, True, True);
end;
