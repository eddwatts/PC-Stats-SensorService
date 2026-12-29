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
SetupLogging=yes
UninstallLogging=yes

#ifdef IncludePawnIO
[Tasks]
Name: "pawnio"; Description: "Install optional official signed PawnIO 2.2.0 CPU-temperature driver"; GroupDescription: "Optional driver:"; Flags: unchecked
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
  PawnRestart: Boolean;
  LegacyApproved: Boolean;
  ManagerDetail: String;

procedure ManagerLog(const S: String; const Error, FirstLine: Boolean);
begin
  Log(S);
  if Pos('PCSTATS_ERROR: ', S) = 1 then
    ManagerDetail := Copy(S, Length('PCSTATS_ERROR: ') + 1, 1500);
end;

function Manager(const Script, Params: String; var ExitCode: Integer): Boolean;
var
  ShellPath, Arguments: String;
begin
  ManagerDetail := '';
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

function ServiceParams(): String;
begin
  Result := ' -TargetVersion {#AppVersion}';
  if LegacyApproved then Result := Result + ' -AllowLegacyMigration';
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var Code: Integer;
begin
  Result := '';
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
  ExtractTemporaryFile('Manage-Install.ps1');
  if not Manager(ExpandConstant('{tmp}\Manage-Install.ps1'), '-Mode Preflight' + ServiceParams(), Code) or (Code <> 0) then
    Result := 'Sensor service installation preflight refused. ' + ManagerDetail;
end;

function PawnMode(): String;
var FileName: String; Code: Integer;
begin
  Result := 'auto';
  if HasParam('/CPUMODE=NATIVE') then
  begin
    Result := 'native';
    exit;
  end;
#ifdef IncludePawnIO
  if not WizardIsTaskSelected('pawnio') then exit;
  if FileExists(ExpandConstant('{autopf}\PawnIO\PawnIOLib.dll')) or
    RegKeyExists(HKLM, 'SYSTEM\CurrentControlSet\Services\PawnIO') then exit;
  ExtractTemporaryFile('PawnIO_setup.exe');
  FileName := ExpandConstant('{tmp}\PawnIO_setup.exe');
  if CompareText(GetSHA256OfFile(FileName), '{#PawnHash}') <> 0 then
  begin
    SuppressibleMsgBox('PawnIO installer failed SHA256 verification. Driver installation skipped.', mbError, MB_OK, IDOK);
    exit;
  end;
  if not Exec(FileName, '-install -silent', ExpandConstant('{tmp}'), SW_HIDE, ewWaitUntilTerminated, Code) then exit;
  if Code = 3010 then PawnRestart := True;
  if (Code <> 0) and (Code <> 3010) then
    SuppressibleMsgBox('Optional PawnIO installation not confirmed. Core sensor service will continue.', mbInformation, MB_OK, IDOK);
#endif
end;

procedure CurStepChanged(CurStep: TSetupStep);
var Code: Integer; CpuMode: String;
begin
  if CurStep = ssPostInstall then
  begin
    CpuMode := PawnMode();
    WizardForm.StatusLabel.Caption := 'Installing the shared PC Stats sensor service...';
    if not Manager(ExpandConstant('{app}\setup\Manage-Install.ps1'), '-Mode Install -CpuMode ' + CpuMode + ServiceParams(), Code) or (Code <> 0) then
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
