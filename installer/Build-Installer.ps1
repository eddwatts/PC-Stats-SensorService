[CmdletBinding()]
param(
    [string]$InnoCompiler,
    [switch]$IncludePawnIO, # compatibility: now the default
    [switch]$NoPawnIO,
    [string]$PawnIOInstaller
)
$ErrorActionPreference='Stop'
$installer=$PSScriptRoot
$root=Split-Path $installer -Parent
$service=Join-Path $root 'sensor-service'
$stage=Join-Path $installer 'payload'
$version=$null
if (-not [Environment]::Is64BitProcess -or -not [Environment]::Is64BitOperatingSystem) { throw 'Use Windows x64 PowerShell.' }
if ($NoPawnIO -and ($IncludePawnIO -or $PawnIOInstaller)) { throw '-NoPawnIO conflicts with -IncludePawnIO or -PawnIOInstaller.' }
$bundlePawnIO = -not $NoPawnIO
Write-Host ("Bundle official PawnIO installer: " + $bundlePawnIO)
if (-not $InnoCompiler) {
    $command=Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if($command){$InnoCompiler=$command.Source}
    foreach($major in @(7,6)) {
        if($InnoCompiler){break}
        foreach($p in @($env:ProgramFiles,${env:ProgramFiles(x86)})) {
            if(-not $p){continue}
            $candidate=Join-Path $p "Inno Setup $major\ISCC.exe"
            if(Test-Path -LiteralPath $candidate -PathType Leaf){$InnoCompiler=$candidate;break}
        }
    }
}
if (-not $InnoCompiler -or -not (Test-Path -LiteralPath $InnoCompiler -PathType Leaf)) {throw 'Install Inno Setup 6.3+ or 7, or provide -InnoCompiler.'}
$manifest=Get-Content -LiteralPath (Join-Path $service 'Cargo.toml') -Raw
$manifestVersion=[regex]::Match($manifest, '(?m)^version\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+)"\s*$')
if (-not $manifestVersion.Success) { throw 'Unable to determine the numeric Rust service version.' }
$version=$manifestVersion.Groups[1].Value
# Retire old release outputs before any build or vendor download can fail.
$output=Join-Path $installer "output\PC-Stats-SensorService-Setup-$version-win-x64.exe"
if(Test-Path -LiteralPath $output){Move-Item -LiteralPath $output -Destination "$output.previous" -Force}
if(Test-Path -LiteralPath "$output.sha256"){Move-Item -LiteralPath "$output.sha256" -Destination "$output.sha256.previous" -Force}
$expected=@{
  'AMDFamily17.bin'='DAE74615761B78BDF064DFB3E136252DDCC6FC727D88F14738D0E5800D427A91';
  'IntelMSR.bin'='D6ED85D65AB17A22F813EF98207D6D537155EE2DED5976A21CB48413C9B92E5F'
}
foreach($n in $expected.Keys){
    $file=Join-Path $service "modules\$n"
    if(-not (Test-Path -LiteralPath $file -PathType Leaf) -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $expected[$n]){throw "Missing or bad official PawnIO module $n"}
}
# Validate Windows PowerShell syntax before building or emitting setup.
$tokens=$null; $parseErrors=$null
[void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $installer 'Manage-Install.ps1'),[ref]$tokens,[ref]$parseErrors)
if($parseErrors){throw ("Installer lifecycle script syntax error: "+($parseErrors -join "; "))}
# Build and run native Windows tests BEFORE creating an installer payload.
& (Join-Path $service 'Build.ps1')
if($LASTEXITCODE -ne 0){throw 'Rust service build failed'}
$exe=Join-Path $service 'PCStatsSensorService.exe'
if(-not (Test-Path -LiteralPath $exe -PathType Leaf) -or (Get-Item -LiteralPath $exe).Length -le 0){throw 'Compiled service executable missing/empty'}
if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force}
foreach($f in @('SensorService','SensorService\modules','ThirdParty')){New-Item -ItemType Directory -Path (Join-Path $stage $f) -Force|Out-Null}
Copy-Item -LiteralPath $exe -Destination (Join-Path $stage 'SensorService\PCStatsSensorService.exe')
Copy-Item -LiteralPath (Join-Path $service 'service.conf') -Destination (Join-Path $stage 'SensorService\service.conf')
foreach($n in $expected.Keys){
    Copy-Item -LiteralPath (Join-Path $service "modules\$n") -Destination (Join-Path $stage "SensorService\modules\$n")
    if((Get-FileHash -LiteralPath (Join-Path $stage "SensorService\modules\$n") -Algorithm SHA256).Hash -ne $expected[$n]){throw 'Staged module verification failed'}
}
if($bundlePawnIO){
    & (Join-Path $installer 'Fetch-PawnIO-Installer.ps1') -Destination (Join-Path $stage 'ThirdParty\PawnIO_setup.exe') -LocalInstaller $PawnIOInstaller
    if($LASTEXITCODE -ne 0){throw 'PawnIO download/check failed'}
}
& $InnoCompiler "/DAppVersion=$version" (Join-Path $installer 'PCStatsSensorService.iss')
if($LASTEXITCODE -ne 0){throw "Inno Setup failed with code $LASTEXITCODE"}
if(-not (Test-Path -LiteralPath $output -PathType Leaf)){throw 'The Inno Setup output file was not created.'}
Get-Item -LiteralPath $output | Select-Object FullName,Length
$digest=(Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -LiteralPath "$output.sha256" -Value ("$digest  "+[IO.Path]::GetFileName($output)) -Encoding ASCII
Get-FileHash -LiteralPath $output -Algorithm SHA256
Write-Host 'Service-only installer built. Test normal installation, upgrade and uninstall on Windows before publishing.'
