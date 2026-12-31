#ifndef AppVersion
  #error "Use Build-Installer.ps1 to set AppVersion from Cargo.toml"
#endif
#define PawnHash "1F519A22E47187F70A1379A48CA604981C4FCF694F4E65B734AAA74A9FBA3032"
#if FileExists(AddBackslash(SourcePath) + "payload\ThirdParty\PawnIO_setup.exe")
#define IncludePawnIO 1
#endif

[Setup]
AppId={{A7D0360D-4B1B-4E43-B46E-D44B6A34C1D1}
AppName=PC Stats Sensor Service
AppVersion={#AppVersion}
AppPublisher=Edward Watts
DefaultDirName={autopf}\PC Stats Sensor Service
DisableDirPage=yes
DefaultGroupName=PC Stats Sensor Service
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
MinVersion=10.0.17763
SetupIconFile=SensorService.ico
UninstallDisplayIcon={app}\setup\SensorService.ico
OutputDir=output
OutputBaseFilename=PC-Stats-SensorService-Setup-{#AppVersion}-win-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=no
RestartApplications=no
UsePreviousAppDir=no
SetupMutex=Global\PCStatsSensorServiceInstaller_v1
DisableWelcomePage=no
SetupLogging=yes
UninstallLogging=yes

#ifdef IncludePawnIO
[Tasks]
Name: "pawnio"; Description: "Install optional official signed PawnIO 2.2.0 CPU-temperature driver"; GroupDescription: "Optional driver:"; Flags: unchecked checkedonce; Check: OfferPawnIO
#endif

[Files]
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "Manage-Install.ps1"; Flags: dontcopy
Source: "Manage-Install.ps1"; DestDir: "{app}\setup"; Flags: ignoreversion
Source: "SensorService.ico"; DestDir: "{app}\setup"; Flags: ignoreversion
Source: "README.md"; DestDir: "{app}\setup"; Flags: ignoreversion
Source: "MIGRATION.md"; DestDir: "{app}\setup"; Flags: ignoreversion
Source: "THIRD_PARTY.md"; DestDir: "{app}\setup"; Flags: ignoreversion
Source: "LGPL-2.1.txt"; DestDir: "{app}\setup"; Flags: ignoreversion
Source: "payload\SensorService\PCStatsSensorService.exe"; DestDir: "{app}\setup\SensorService"; Flags: ignoreversion
Source: "payload\SensorService\service.conf"; DestDir: "{app}\setup\SensorService"; Flags: ignoreversion
Source: "payload\SensorService\modules\AMDFamily17.bin"; DestDir: "{app}\setup\SensorService\modules"; Flags: ignoreversion
Source: "payload\SensorService\modules\IntelMSR.bin"; DestDir: "{app}\setup\SensorService\modules"; Flags: ignoreversion
#ifdef IncludePawnIO
Source: "payload\ThirdParty\PawnIO_setup.exe"; Flags: dontcopy
#endif

[Icons]
Name: "{group}\Installation guide"; Filename: "{app}\setup\README.md"

[Code]
var
  PawnRestart, PawnEnable: Boolean;
  LegacyApproved: Boolean;
  ManagerDetail: String;
  NamePage: TInputQueryWizardPage;
  NameQueryOk, NameRequested, NameNewer: Boolean;
  SavedDisplayName, InitialDisplayName, SelectedDisplayName: String;


procedure ManagerLog(const S: String; const Error, FirstLine: Boolean);
begin
  Log(S);
  if Pos('PCSTATS_DISPLAY_NAME:', S) = 1 then
    SavedDisplayName := Trim(Copy(S, Length('PCSTATS_DISPLAY_NAME:') + 1, 100));

  if Pos('PCSTATS_ERROR: ', S) = 1 then
    ManagerDetail := Copy(S, Length('PCSTATS_ERROR: ') + 1, 1500);
end;

function Manager(const Script, Params: String; var ExitCode: Integer): Boolean;
var
  ShellPath, Arguments: String;
begin
  ManagerDetail := '';
  SavedDisplayName := '';
  ExitCode := -1;
  ShellPath := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
  Arguments := '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + Script + '" ' + Params;
  try
#if Ver >= EncodeVer(7,0,0,0)
    Result := ExecAndLogOutputWithNativeSysDir(ShellPath, Arguments,
      ExpandConstant('{sys}'), SW_SHOWNORMAL, ewWaitUntilTerminated, ExitCode, @ManagerLog);
#else
    Result := ExecAndLogOutput(ShellPath, Arguments,
      ExpandConstant('{sys}'), SW_SHOWNORMAL, ewWaitUntilTerminated, ExitCode, @ManagerLog);
#endif
  except
    Result := False;
    ManagerDetail := 'PowerShell helper could not start: ' + GetExceptionMessage;
  end;
  if not Result then
    ManagerDetail := 'PowerShell launch failure. ' + ManagerDetail
  else if ExitCode <> 0 then
    if ManagerDetail = '' then ManagerDetail := 'PowerShell helper exited with code ' + IntToStr(ExitCode);
end;

function HasParam(const Wanted: String): Boolean;
var I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), Wanted) = 0 then
    begin
      Result := True;
      exit;
    end;
end;


{ Protect existing shared PawnIO installations, including incomplete ones.
  The task is only offered interactively when both indicators are absent.
  Recheck at execution time in case another setup installed it meanwhile. }
function PawnIOPresent(): Boolean;
begin
  Result := RegKeyExists(HKLM64, 'SYSTEM\CurrentControlSet\Services\PawnIO') or
    FileExists(ExpandConstant('{autopf}\PawnIO\PawnIOLib.dll'));
end;

function OfferPawnIO(): Boolean;
begin
  Result := not WizardSilent and not PawnIOPresent();
end;

function PawnIOChosen(): Boolean;
begin
  Result := False;
#ifdef IncludePawnIO
  Result := OfferPawnIO() and WizardIsTaskSelected('pawnio');
#endif
end;

function NormalizeDisplayName(const Value: String; var Name: String): Boolean;
var I: Integer; C: Char; AlphaNum: Boolean;
begin
  Result := False;
  Name := Trim(Value);
  if Length(Name) > 36 then exit;
  for I := 1 to Length(Name) do
  begin
    C := Name[I];
    if C = ' ' then C := '-';
    AlphaNum := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or
      ((C >= '0') and (C <= '9'));
    if (I = 1) and not AlphaNum then exit;
    if not AlphaNum and (C <> '-') and (C <> '_') then exit;
    Name[I] := C;
  end;
  Result := True;
end;

procedure CreateNamePage();
begin
  NamePage := CreateInputQueryPage(wpWelcome, 'PC display name',
    'Choose how this computer appears on your status displays',
    'Use the default Windows computer name or enter a friendly name. Spaces become hyphens. Leave blank to use the Windows computer name automatically.');
  NamePage.Add('Display name:', False);
  if not NormalizeDisplayName(GetEnv('COMPUTERNAME'), InitialDisplayName) then
    InitialDisplayName := 'PC';
  if InitialDisplayName = '' then InitialDisplayName := 'PC';
  NamePage.Values[0] := InitialDisplayName;
end;

function ReadNamePage(): Boolean;
begin
  Result := NormalizeDisplayName(NamePage.Values[0], SelectedDisplayName);
  if Result then
  begin
    NamePage.Values[0] := SelectedDisplayName;
    NameRequested := SelectedDisplayName <> InitialDisplayName;
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID = NamePage.ID then
  begin
    Result := ReadNamePage();
    if not Result then
      MsgBox('Enter up to 36 letters, numbers, spaces, hyphens or underscores, starting with a letter or number. Blank uses the Windows name.', mbError, MB_OK);
  end;
end;

procedure InitializeWizard();
var Code, I: Integer; Arg, Prefix, Parsed: String; ExplicitName: Boolean;
begin
  CreateNamePage();
  NameQueryOk := True;
  ExplicitName := False;
  Prefix := '/DISPLAYNAME=';
  { Nested EmojiPad installs pass a validated explicit override. }
  for I := 1 to ParamCount do
  begin
    Arg := ParamStr(I);
    if CompareText(Copy(Arg, 1, Length(Prefix)), Prefix) = 0 then
    begin
      if ExplicitName then RaiseException('Multiple display name arguments.');
      if not NormalizeDisplayName(Copy(Arg, Length(Prefix)+1, 200), Parsed) or (Parsed = '') then
        RaiseException('Invalid /DISPLAYNAME argument.');
      ExplicitName := True;
      SelectedDisplayName := Parsed;
    end
    else if CompareText(Arg, '/USEWINDOWSNAME') = 0 then
    begin
      if ExplicitName then RaiseException('Multiple display name arguments.');
      ExplicitName := True;
      SelectedDisplayName := '';
    end;
  end;
  if WizardSilent then
  begin
    NameRequested := ExplicitName;
    exit;
  end;
  if ExplicitName then RaiseException('Display name command-line overrides require silent setup.');
  ExtractTemporaryFile('Manage-Install.ps1');
  NameQueryOk := Manager(ExpandConstant('{tmp}\Manage-Install.ps1'),
    '-Mode QueryDisplayName -TargetVersion {#AppVersion}', Code) and (Code = 0);
  if NameQueryOk and (SavedDisplayName <> '') then
  begin
    InitialDisplayName := SavedDisplayName;
    NamePage.Values[0] := InitialDisplayName;
  end;
end;

function NameParams(): String;
begin
  Result := '';
  if NameRequested then
    if SelectedDisplayName = '' then Result := ' -UseWindowsName'
    else Result := ' -DisplayName "' + SelectedDisplayName + '"';
end;

function ServiceParams(): String;
begin
  Result := ' -TargetVersion {#AppVersion}';
  if LegacyApproved then Result := Result + ' -AllowLegacyMigration';
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var Code: Integer;
begin
  Result := '';
  if HasParam('/ENABLEPAWNIO') and (not WizardSilent or HasParam('/CPUMODE=NATIVE')) then
  begin
    Result := 'Invalid PawnIO setup arguments.';
    exit;
  end;
  if not NameQueryOk then
  begin
    Result := 'Could not safely read the existing PC display name. Review the setup log.';
    exit;
  end;
  if not WizardSilent then
    if not ReadNamePage() then
    begin
      Result := 'Invalid PC display name.';
      exit;
    end;
  if CompareText(ExpandConstant('{app}'), ExpandConstant('{autopf}\PC Stats Sensor Service')) <> 0 then
  begin
    Result := 'A custom install path is not supported. Use the protected Program Files directory.';
    exit;
  end;
  if RegKeyExists(HKLM, 'SYSTEM\CurrentControlSet\Services\EmojiPadSensorService') and not LegacyApproved then
  begin
    if HasParam('/MIGRATELEGACY') then LegacyApproved := True
    else if not WizardSilent then
      LegacyApproved := SuppressibleMsgBox('Replace the recognised legacy EmojiPad sensor service with the shared PC Stats Sensor Service? The legacy provider will be stopped and disabled before the new one starts. Configuration and device registrations are retained; failure triggers rollback. Close other installers and make sure the PC controller is safe during telemetry interruption.', mbConfirmation, MB_YESNO, IDNO) = IDYES;
    if not LegacyApproved then
    begin
      Result := 'Legacy migration not approved. No service changes made.';
      exit;
    end;
  end;
  if not FileExists(ExpandConstant('{tmp}\Manage-Install.ps1')) then ExtractTemporaryFile('Manage-Install.ps1');
  if not Manager(ExpandConstant('{tmp}\Manage-Install.ps1'), '-Mode Preflight' + ServiceParams(), Code) or (Code <> 0) then
    Result := 'Sensor service installation preflight refused. ' + ManagerDetail;
end;

function PawnMode(): String;
var FileName: String; Code: Integer;
begin
  Result := 'native';
  PawnEnable := False;
  { Nested EmojiPad has already handled its driver's verified installation.
    Do not offer or run it again. Native is an explicit driver-free request. }
  if HasParam('/CPUMODE=NATIVE') then exit;
  if HasParam('/ENABLEPAWNIO') then
  begin
    if not WizardSilent then RaiseException('/ENABLEPAWNIO is reserved for silent setup.');
    PawnEnable := True;
    Result := 'auto';
    exit;
  end;
  { An existing driver is reused; never reinstall or downgrade it. }
  if PawnIOPresent() then
  begin
    Result := 'auto';
    Log('Existing PawnIO registration or DLL detected; no driver installation.');
    exit;
  end;
#ifdef IncludePawnIO
  if not PawnIOChosen() then
  begin
    Log('Optional PawnIO installation not selected.');
    exit;
  end;
  try
    ExtractTemporaryFile('PawnIO_setup.exe');
    FileName := ExpandConstant('{tmp}\PawnIO_setup.exe');
    if CompareText(GetSHA256OfFile(FileName), '{#PawnHash}') <> 0 then
    begin
      SuppressibleMsgBox('PawnIO installer failed SHA256 verification. Driver installation skipped.', mbError, MB_OK, IDOK);
      exit;
    end;
  except
    Log('Optional PawnIO staging/verification failed: ' + GetExceptionMessage);
    SuppressibleMsgBox('Optional PawnIO installer unavailable. Core telemetry will continue.', mbInformation, MB_OK, IDOK);
    exit;
  end;
  { Recheck after extraction and validation, immediately before launching. }
  if PawnIOPresent() then
  begin
    Result := 'auto';
    Log('PawnIO appeared during setup; existing driver retained.');
    exit;
  end;
  WizardForm.StatusLabel.Caption := 'Installing optional official PawnIO driver...';
  if not Exec(FileName, '-install -silent', ExpandConstant('{tmp}'), SW_HIDE, ewWaitUntilTerminated, Code) then
  begin
    SuppressibleMsgBox('PawnIO could not start. Core telemetry will continue.', mbInformation, MB_OK, IDOK);
    exit;
  end;
  if Code = 3010 then PawnRestart := True;
  if PawnRestart or ((Code = 0) and FileExists(ExpandConstant('{autopf}\PawnIO\PawnIOLib.dll'))) then
  begin
    PawnEnable := True;
    Result := 'auto';
    Log('Optional PawnIO install confirmed (or reboot required).');
    exit;
  end;
  Log('PawnIO optional installation not confirmed; exit code ' + IntToStr(Code));
  SuppressibleMsgBox('PawnIO installation was not confirmed. Core telemetry will continue; CPU temperature may be unavailable.', mbInformation, MB_OK, IDOK);
#endif
end;

procedure CurStepChanged(CurStep: TSetupStep);
var Code: Integer; CpuMode, PawnArgs: String;
begin
  if CurStep = ssPostInstall then
  begin
    CpuMode := PawnMode();
    PawnArgs := '';
    if PawnEnable then PawnArgs := ' -EnablePawnIO';
    WizardForm.StatusLabel.Caption := 'Installing the shared PC Stats sensor service...';
    if not Manager(ExpandConstant('{app}\setup\Manage-Install.ps1'), '-Mode Install -CpuMode ' + CpuMode + ServiceParams() + NameParams() + PawnArgs, Code) or (Code <> 0) then
      RaiseException('Sensor service setup failed. Previous registration was preserved or restored where possible. ' + ManagerDetail);
  end;
end;

function NeedRestart(): Boolean;
begin Result := PawnRestart; end;

function InitializeUninstall(): Boolean;
var Code: Integer;
begin
  Result := Manager(ExpandConstant('{app}\setup\Manage-Install.ps1'), '-Mode UninstallPreflight -TargetVersion {#AppVersion}', Code);
  if Result then Result := Code = 0;
  if not Result then SuppressibleMsgBox('Uninstall preflight refused. ' + ManagerDetail, mbError, MB_OK, IDOK);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var Code: Integer;
begin
  if CurUninstallStep = usUninstall then
  begin
    if not Manager(ExpandConstant('{app}\setup\Manage-Install.ps1'), '-Mode Uninstall -TargetVersion {#AppVersion}', Code) or (Code <> 0) then
      RaiseException('Service removal refused. No unrelated service is removed. ' + ManagerDetail);
  end;
end;
