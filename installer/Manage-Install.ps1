# Shared service lifecycle. Only elevated trusted setup may invoke this script.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][ValidateSet('Preflight','Install','QueryDisplayName','UninstallPreflight','Uninstall')][string]$Mode,
    [ValidateSet('auto','native')][string]$CpuMode='auto',
    [switch]$EnablePawnIO,
    [string]$TargetVersion='0.3.15',
    [switch]$AllowLegacyMigration,
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,35}\z')][string]$DisplayName,
    [switch]$UseWindowsName
)
$ErrorActionPreference='Stop'
try {
    if($PSBoundParameters.ContainsKey('DisplayName') -and $UseWindowsName){throw 'Choose either DisplayName or UseWindowsName.'}
    if($EnablePawnIO -and ($Mode -ne 'Install' -or $CpuMode -ne 'auto')){throw 'EnablePawnIO requires Install and automatic CPU mode.'}
    $renameRequested=$PSBoundParameters.ContainsKey('DisplayName') -or $UseWindowsName
    $desiredName=if($UseWindowsName){''}else{$DisplayName}
    $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if(-not [Environment]::Is64BitProcess -or -not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw '64-bit administrator required.'}
    $name='PCStatsSensorService'; $legacyName='EmojiPadSensorService'
    $root=Join-Path $env:ProgramFiles 'PC Stats Sensor Service'
    $slots=Join-Path $root 'ServiceSlots'
    $a=Join-Path $slots 'A'; $b=Join-Path $slots 'B'
    $exeName='PCStatsSensorService.exe'
    function CommandLine([string]$dir,[string]$exe=$exeName){'"'+(Join-Path $dir $exe)+'" --service'}
    $owned=@((CommandLine $a),(CommandLine $b))
    $legacyDirs=@($a,$b,(Join-Path $env:ProgramFiles 'EmojiPad Rust\ServiceSlots\A'),(Join-Path $env:ProgramFiles 'EmojiPad Rust\ServiceSlots\B'),(Join-Path $env:ProgramFiles 'EmojiPadRustSensorService'))
    $legacyPaths=@(foreach($dir in $legacyDirs){foreach($exe in @('EmojiPadSensorService.exe','EmojiPadRustSensorService.exe')){CommandLine $dir $exe}})
    function Service([string]$n=$name){Get-CimInstance -ClassName Win32_Service -Filter "Name='$n'"}
    function Ordinary([string]$path){
        $full=[IO.Path]::GetFullPath($path)
        $pf=[IO.Path]::GetFullPath($env:ProgramFiles).TrimEnd('\')
        if($full -ne $pf -and -not $full.StartsWith("$pf\",[StringComparison]::OrdinalIgnoreCase)){throw "Refusing path outside Program Files: $path"}
        # Validate every existing ancestor, not only the final file.
        $p=$full
        while($p){
            if(Test-Path -LiteralPath $p){
                $item=Get-Item -LiteralPath $p -Force
                if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Refusing reparse point: $p"}
            }
            if($p -eq $pf){break}
            $p=Split-Path -Parent $p
        }
    }
    function Read-DisplayName([string]$path){
        Ordinary $path
        if(-not (Test-Path -LiteralPath $path -PathType Leaf)){return [pscustomobject]@{Present=$false;Value=''}}
        if((Get-Item -LiteralPath $path).Length -gt 16384){throw 'Configuration too large.'}
        $raw=[IO.File]::ReadAllText($path)
        $names=[regex]::Matches($raw,'(?m)^[ \t]*display_name[ \t]*=[ \t]*([^\r\n]*)')
        $value=if($names.Count){$names[$names.Count-1].Groups[1].Value.Trim()}else{''}
        if($value -and $value -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,35}\z'){throw 'Invalid saved display_name; correct service.conf first.'}
        [pscustomobject]@{Present=($names.Count -gt 0);Value=$value}
    }
    function Write-DisplayName([string]$path,[string]$value){
        Ordinary $path
        $raw=[IO.File]::ReadAllText($path)
        $pattern='(?m)^[ \t]*display_name[ \t]*=[^\r\n]*'
        if([regex]::IsMatch($raw,$pattern)){$updated=[regex]::Replace($raw,$pattern,('display_name='+$value))}
        else{$updated=$raw.TrimEnd([char[]]@([char]13,[char]10))+[Environment]::NewLine+"display_name=$value"+[Environment]::NewLine}
        if([Text.Encoding]::UTF8.GetByteCount($updated) -gt 16384){throw 'Updated config too large.'}
        [IO.File]::WriteAllText($path,$updated,[Text.UTF8Encoding]::new($false))
        $check=Read-DisplayName $path
        if(-not $check.Present -or $check.Value -cne $value){throw 'Friendly name write verification failed.'}
    }
    function Check-Tree([string]$dir){
        Ordinary $dir
        if(Test-Path -LiteralPath $dir){foreach($item in (Get-ChildItem -LiteralPath $dir -Force)){
            Ordinary $item.FullName
            if($item.PSIsContainer){Check-Tree $item.FullName}
        }}
    }
    function Exe-Path($svc){
        if($svc.PathName -notmatch '^"([^"]+)" --service$'){throw 'Unexpected service command line.'}
        $p=$Matches[1]; Ordinary $p
        if(-not (Test-Path -LiteralPath $p -PathType Leaf)){throw "Service executable missing: $p"}
        $p
    }
    function Numeric-Version([string]$v){
        if($v -notmatch '^([0-9]+)\.([0-9]+)\.([0-9]+)(?:\.0)?$'){throw "Unrecognised service version: $v"}
        [version]("$($Matches[1]).$($Matches[2]).$($Matches[3]).0")
    }
    $target=Numeric-Version $TargetVersion
    function Check-Existing($svc,[bool]$isLegacy){
        if(-not $svc){return}
        $allowed=if($isLegacy){$legacyPaths}else{$owned}
        if($svc.PathName -notin $allowed){throw "Unrecognised service registration. No changes made: $($svc.PathName)"}
        if($svc.StartName -notin @('LocalSystem','NT AUTHORITY\SYSTEM')){throw 'Custom service account: manual migration required.'}
        if($svc.State -notin @('Running','Stopped') -or ($svc.StartMode -notin @('Auto','Manual','Disabled')) -or ($svc.State -eq 'Running' -and $svc.StartMode -eq 'Disabled')){throw 'Service is busy or has an unsupported startup mode.'}
        if(@((Get-Service -Name $svc.Name).DependentServices | Where-Object {$_}).Count){throw 'Service has dependent services: manual migration required.'}
        $p=Exe-Path $svc
        if(-not $isLegacy){
            $installed=Numeric-Version ((Get-Item -LiteralPath $p).VersionInfo.FileVersion)
            if($installed -gt $target){throw "A newer PCStatsSensorService ($installed) is installed; downgrade refused."}
        }else{
            # Older known Rust releases did not all embed a version resource.
            $v=(Get-Item -LiteralPath $p).VersionInfo.FileVersion
            if($v -and (Numeric-Version $v) -gt $target){throw 'Legacy executable is newer than this installer; downgrade refused.'}
        }
    }
    function Check-Processes($old,$legacy){
        if(Get-Process -Name EmojiPadVerifiedFlash,EmojiPadTray,EmojiPadStudio,EmojiPadRustTrayPreview,EmojiPadRustStudio -ErrorAction SilentlyContinue){throw 'Close EmojiPad, Studio and any firmware helper after completing firmware maintenance.'}
        $allowed=@()
        if($old -and $old.ProcessId){$allowed+= [uint32]$old.ProcessId}
        if($legacy -and $legacy.ProcessId){$allowed+= [uint32]$legacy.ProcessId}
        $console=@(Get-Process -Name EmojiPadRustSensorService,EmojiPadSensorService,PCStatsSensorService -ErrorAction SilentlyContinue | Where-Object {$_.Id -notin $allowed})
        if($console.Count){throw 'Close all standalone sensor console tests first.'}
    }
    function Assert-Same($before,$after){
        if([bool]$before -ne [bool]$after){throw 'Service registration changed during staging.'}
        if($before){foreach($field in @('Name','PathName','StartName','StartMode','State','ProcessId')){
            if($before.$field -ne $after.$field){throw "Service $field changed during staging."}
        }}
    }
    function Stop-Checked([string]$n){
        $s=Get-Service -Name $n -ErrorAction SilentlyContinue
        if($s -and $s.Status -ne 'Stopped'){Stop-Service -Name $n -ErrorAction Stop;$s.WaitForStatus('Stopped',[TimeSpan]::FromSeconds(30))}
        $c=Service $n
        if($c -and $c.State -ne 'Stopped'){throw "Cannot confirm $n stopped."}
    }
    function Set-Mode([string]$n,[string]$m){
        if($m -in @('Auto','DelayedAuto')){
            # Use SCM's explicit auto/delayed-auto modes, including on Windows
            # PowerShell 5.1 where Set-Service cannot request delayed-auto.
            $start=if($m -eq 'Auto'){'auto'}else{'delayed-auto'}
            $sc=Join-Path ([Environment]::SystemDirectory) 'sc.exe'
            & $sc config $n 'start=' $start | Out-Null
            if($LASTEXITCODE -ne 0){throw "Could not set $n startup mode to $start (sc.exe exit $LASTEXITCODE)."}
        }else{
            Set-Service -Name $n -StartupType $m -ErrorAction Stop
        }
    }
    function Start-Checked([string]$n,[string]$path){
        Start-Service -Name $n -ErrorAction Stop
        (Get-Service -Name $n).WaitForStatus('Running',[TimeSpan]::FromSeconds(25))
        Start-Sleep -Seconds 4
        $c=Service $n
        if(-not $c -or $c.State -ne 'Running' -or -not $c.ProcessId -or $c.PathName -ne $path){throw "$n failed startup verification."}
    }
    function Change-Path([string]$path){
        $r=Invoke-CimMethod -InputObject (Service) -MethodName Change -Arguments @{PathName=$path}
        if($r.ReturnValue -ne 0 -or (Service).PathName -ne $path){throw "Service path change failed: $($r.ReturnValue)"}
    }
    function Delayed([string]$n){
        # The registry key must exist, but DelayedAutoStart is optional.
        # Reading the value through RegistryKey avoids the terminating
        # missing-property error raised by Get-ItemPropertyValue.
        $reg="HKLM:\SYSTEM\CurrentControlSet\Services\$n"
        $key=Get-Item -LiteralPath $reg -ErrorAction Stop
        try{
            if($key.GetValueNames() -notcontains 'DelayedAutoStart'){return $null}
            if($key.GetValueKind('DelayedAutoStart') -ne [Microsoft.Win32.RegistryValueKind]::DWord){
                throw "Unexpected DelayedAutoStart value type for $n."
            }
            $key.GetValue('DelayedAutoStart')
        }finally{$key.Dispose()}
    }
    function Assert-ImmediateAutomatic([string]$n){
        $current=Service $n
        if(-not $current -or $current.StartMode -ne 'Auto' -or $current.State -ne 'Running' -or -not $current.ProcessId){
            throw "$n is not running with Automatic startup."
        }
        $delay=Delayed $n
        if($null -ne $delay -and $delay -ne 0){throw "$n still has delayed startup enabled."}
    }
    function Restore-Mode($svc,$delay){
        # Restore the SCM mode first, then the exact previous registry value
        # (including absence). A rollback must not convert a delayed service.
        $mode=if($svc.StartMode -eq 'Auto' -and $null -ne $delay -and $delay -ne 0){'DelayedAuto'}else{$svc.StartMode}
        Set-Mode $svc.Name $mode
        $reg="HKLM:\SYSTEM\CurrentControlSet\Services\$($svc.Name)"
        if($null -ne $delay){
            New-ItemProperty -LiteralPath $reg -Name DelayedAutoStart -PropertyType DWord -Value $delay -Force -ErrorAction Stop | Out-Null
        }elseif($null -ne (Delayed $svc.Name)){
            Remove-ItemProperty -LiteralPath $reg -Name DelayedAutoStart -ErrorAction Stop
        }
        if((Delayed $svc.Name) -ne $delay -or (Service $svc.Name).StartMode -ne $svc.StartMode){
            throw "Startup mode rollback verification failed for $($svc.Name)."
        }
    }
    function Delete-Stopped([string]$n,[string]$path){
        $s=Service $n
        if(-not $s){return}
        if($s.PathName -ne $path -or $s.State -ne 'Stopped'){throw "Refusing deletion of altered or running $n."}
        $r=Invoke-CimMethod -InputObject $s -MethodName Delete
        if($r.ReturnValue -ne 0){throw "Service deletion failed: $($r.ReturnValue)"}
        for($attempt=0;$attempt -lt 20;$attempt++){
            if(-not (Service $n)){return}
            Start-Sleep -Milliseconds 250
        }
        throw "Service $n deletion is pending; keep it disabled and review the migration receipt."
    }
    function Same-File([string]$one,[string]$two){
        Ordinary $one; Ordinary $two
        (Test-Path -LiteralPath $one -PathType Leaf) -and (Test-Path -LiteralPath $two -PathType Leaf) -and ((Get-FileHash -LiteralPath $one -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $two -Algorithm SHA256).Hash)
    }

    Check-Tree $root
    $old=Service
    $legacy=Service $legacyName
    if($Mode -in @('UninstallPreflight','Uninstall')){
        # A standalone uninstall must never remove the legacy service or files.
        if($old -and $old.PathName -notin $owned){throw 'Refusing uninstall of non-owned PCStatsSensorService.'}
        if($old){Check-Existing $old $false}
        Check-Processes $old $legacy
        if($Mode -eq 'Uninstall' -and $old){Set-Mode $name 'Disabled';Stop-Checked $name; Delete-Stopped $name $old.PathName}
        Write-Output 'Uninstall check complete; rollback files, configuration and logs retained.'
        exit 0
    }
    if($old -and $legacy){throw 'Both service registrations exist. Refusing automatic changes. Check the migration receipt and resolve the old disabled registration deliberately.'}
    # A newer canonical service is kept by older EmojiPad installers; do not edit it.
    if($Mode -eq 'QueryDisplayName' -and $old -and $old.PathName -in $owned){
        if((Numeric-Version ((Get-Item -LiteralPath (Exe-Path $old)).VersionInfo.FileVersion)) -gt $target){exit 10}
    }
    Check-Existing $old $false
    Check-Existing $legacy $true
    if($Mode -eq 'QueryDisplayName'){
        $queryDir=if($old){Split-Path -Parent (Exe-Path $old)}elseif($legacy){Split-Path -Parent (Exe-Path $legacy)}else{$null}
        $saved=if($queryDir){(Read-DisplayName (Join-Path $queryDir 'service.conf')).Value}else{''}
        Write-Output ('PCSTATS_DISPLAY_NAME: '+$saved)
        exit 0
    }
    Check-Processes $old $legacy
    if($legacy -and -not $AllowLegacyMigration){throw 'Legacy EmojiPadSensorService detected. Explicit migration approval required; no changes made.'}
    if($Mode -eq 'Preflight'){Write-Output 'Installation preflight passed.';exit 0}

    # Stage into a slot which is not used by EITHER service. Never overwrite
    # the active legacy executable or its configuration, even in these same slots.
    $prior=if($old){Split-Path -Parent (Exe-Path $old)}elseif($legacy){Split-Path -Parent (Exe-Path $legacy)}else{$null}
    $dest=if($prior -eq $a){$b}else{$a}
    $new=CommandLine $dest
    $payload=Join-Path $root 'setup\SensorService'
    Check-Tree $payload
    $sourceExe=Join-Path $payload $exeName
    if(-not (Test-Path -LiteralPath $sourceExe -PathType Leaf)){throw 'Missing staged service executable.'}
    if((Numeric-Version ((Get-Item -LiteralPath $sourceExe).VersionInfo.FileVersion)) -ne $target){throw 'Staged service version mismatch.'}
    $sourceConfig=Join-Path $payload 'service.conf'
    $preserve=$false
    if($prior){$candidate=Join-Path $prior 'service.conf';if(Test-Path -LiteralPath $candidate -PathType Leaf){$sourceConfig=$candidate;$preserve=$true}}
    Ordinary $sourceConfig
    if((Get-Item -LiteralPath $sourceConfig).Length -gt 16384){throw 'Configuration too large.'}
    $renameChanged=$false
    if($renameRequested){$existing=Read-DisplayName $sourceConfig;$renameChanged=(-not $existing.Present -or $existing.Value -cne $desiredName)}
    $cpuModeChanged=$false
    if($EnablePawnIO -and $preserve){
        $raw=[IO.File]::ReadAllText($sourceConfig)
        $modes=[regex]::Matches($raw,'(?im)^[ 	]*cpu_mode[ 	]*=[ 	]*([^\r\n]*)')
        # No key defaults to auto. An explicit native setting only changes
        # after the user selected driver installation and setup confirmed it.
        if($modes.Count){$cpuModeChanged=($modes[$modes.Count-1].Groups[1].Value.Trim() -ieq 'native')}
    }
    $hashes=@{'AMDFamily17.bin'='DAE74615761B78BDF064DFB3E136252DDCC6FC727D88F14738D0E5800D427A91';'IntelMSR.bin'='D6ED85D65AB17A22F813EF98207D6D537155EE2DED5976A21CB48413C9B92E5F'}
    foreach($m in $hashes.Keys){if((Get-FileHash -LiteralPath (Join-Path $payload "modules\$m") -Algorithm SHA256).Hash -ne $hashes[$m]){throw "Bad module: $m"}}
    if($old -and $old.State -eq 'Running' -and $preserve){
        $same=Same-File $sourceExe (Join-Path $prior $exeName)
        foreach($m in $hashes.Keys){$same=$same -and (Same-File (Join-Path $payload "modules\$m") (Join-Path $prior "modules\$m"))}
        if($same -and -not $renameChanged -and -not $cpuModeChanged){
            # Repair startup policy in place, without interrupting telemetry.
            Assert-Same $old (Service)
            $previousDelay=Delayed $name
            if($old.StartMode -ne 'Auto' -or ($null -ne $previousDelay -and $previousDelay -ne 0)){
                try{
                    Set-Mode $name 'Auto'
                    Assert-ImmediateAutomatic $name
                    $updated=Service
                    if($updated.PathName -ne $old.PathName -or $updated.StartName -ne $old.StartName -or $updated.ProcessId -ne $old.ProcessId){
                        throw 'Service registration or process changed during startup-mode correction.'
                    }
                }catch{
                    $failure=$_
                    try{
                        $current=Service
                        if(-not $current -or $current.PathName -ne $old.PathName -or $current.StartName -ne $old.StartName -or $current.ProcessId -ne $old.ProcessId){
                            throw 'Registration or process changed; refusing automatic rollback of startup mode.'
                        }
                        Restore-Mode $old $previousDelay
                    }catch{Write-Warning "Startup-mode rollback incomplete: $_"}
                    throw $failure
                }
                Write-Output 'Startup mode corrected to Automatic (not delayed).'
            }else{Assert-ImmediateAutomatic $name}
            Write-Output 'Shared service already current and running. No restart.'
            exit 0
        }
    }
    Ordinary $dest; New-Item -ItemType Directory -Path (Join-Path $dest 'modules') -Force | Out-Null; Check-Tree $dest
    Copy-Item -LiteralPath $sourceExe -Destination (Join-Path $dest $exeName) -Force
    $newConfig=Join-Path $dest 'service.conf'
    if($preserve){
        Copy-Item -LiteralPath $sourceConfig -Destination $newConfig -Force
        if(-not (Same-File $sourceConfig $newConfig)){throw 'Existing service config copy verification failed.'}
    }else{
        $raw=[IO.File]::ReadAllText($sourceConfig)
        $lines=@($raw -split '\r?\n' | Where-Object {$_ -notmatch '^\s*cpu_mode\s*='})
        [IO.File]::WriteAllText($newConfig,($lines -join "`r`n").TrimEnd()+"`r`ncpu_mode=$CpuMode`r`n",[Text.UTF8Encoding]::new($false))
    }
    if($cpuModeChanged){
        $raw=[IO.File]::ReadAllText($newConfig)
        $updated=[regex]::Replace($raw,'(?im)^[ 	]*cpu_mode[ 	]*=[^\r\n]*','cpu_mode=auto')
        if([Text.Encoding]::UTF8.GetByteCount($updated) -gt 16384){throw 'Updated config too large.'}
        [IO.File]::WriteAllText($newConfig,$updated,[Text.UTF8Encoding]::new($false))
        if([IO.File]::ReadAllText($newConfig) -cne $updated){throw 'CPU mode write verification failed.'}
    }
    if($renameChanged){Write-DisplayName $newConfig $desiredName}
    foreach($m in $hashes.Keys){
        Copy-Item -LiteralPath (Join-Path $payload "modules\$m") -Destination (Join-Path $dest "modules\$m") -Force
        if((Get-FileHash -LiteralPath (Join-Path $dest "modules\$m") -Algorithm SHA256).Hash -ne $hashes[$m]){throw "Staged module mismatch: $m"}
    }
    if(-not (Same-File $sourceExe (Join-Path $dest $exeName))){throw 'Staged executable mismatch.'}
    Assert-Same $old (Service)
    Assert-Same $legacy (Service $legacyName)
    Check-Processes $old $legacy
    $oldDelayed=if($old){Delayed $name}else{$null}
    $legacyDelayed=if($legacy){Delayed $legacyName}else{$null}
    # Keep the receipt separate from the service configuration and retain the
    # original files. A handoff interrupted by power loss can be inspected.
    $receiptPath=Join-Path $root ('setup\service-switch-'+[guid]::NewGuid().ToString('N')+'.json')
    Ordinary $receiptPath
    $receipt=[ordered]@{Status='Staged';PreviousName=if($legacy){$legacyName}elseif($old){$name}else{''};PreviousPath=if($legacy){$legacy.PathName}elseif($old){$old.PathName}else{''};PreviousStartMode=if($legacy){$legacy.StartMode}elseif($old){$old.StartMode}else{''};PreviousDelayedStart=if($legacy){$legacyDelayed}else{$oldDelayed};WasRunning=if($legacy){$legacy.State -eq 'Running'}elseif($old){$old.State -eq 'Running'}else{$false};NewPath=$new;ConfigSource=$sourceConfig}
    $receipt | ConvertTo-Json | Set-Content -LiteralPath $receiptPath -Encoding UTF8 -ErrorAction Stop
    $legacyTouched=$false; $oldTouched=$false; $created=$false
    try{
        if($legacy){
            # Disable before stopping. At no point may both providers run.
            $legacyTouched=$true
            Set-Mode $legacyName 'Disabled'
            Stop-Checked $legacyName
            $l=Service $legacyName
            if(-not $l -or $l.StartMode -ne 'Disabled' -or $l.State -ne 'Stopped' -or $l.PathName -ne $legacy.PathName){throw 'Cannot confirm disabled legacy service.'}
            if(Service){throw 'Canonical service appeared during migration.'}
        }
        if($old){
            $oldTouched=$true
            Stop-Checked $name
            Set-Mode $name 'Manual'
            Change-Path $new
        }else{
            if(Service){throw 'Canonical service registration unexpectedly exists.'}
            New-Service -Name $name -BinaryPathName $new -DisplayName 'PC Stats Sensor Service' -Description 'Read-only native hardware telemetry' -StartupType Manual | Out-Null
            $created=$true
        }
        if((Service).PathName -ne $new){throw 'New service path verification failed.'}
        if($legacy -and ((Service $legacyName).State -ne 'Stopped' -or (Service $legacyName).StartMode -ne 'Disabled')){throw 'Legacy provider not stopped and disabled.'}
        Start-Checked $name $new
        Set-Mode $name 'Auto'
        Assert-ImmediateAutomatic $name
        $receipt.Status='NewVerified'
    }catch{
        $failure=$_
        try{
            if($oldTouched){
                Stop-Checked $name
                Change-Path $old.PathName
                Restore-Mode $old $oldDelayed
                if($old.State -eq 'Running'){Start-Checked $name $old.PathName}
            }elseif($created){
                $c=Service
                if($c -and $c.PathName -ne $new){throw 'Unexpected new registration; refusing rollback deletion.'}
                if($c){Set-Mode $name 'Disabled';Stop-Checked $name;Delete-Stopped $name $new}
            }
            if($legacyTouched){
                # Fail closed if the new service cannot be removed or proved
                # disabled and stopped. Never restart legacy alongside it.
                $c=Service
                if($c -and ($c.PathName -ne $new -or $c.State -ne 'Stopped' -or $c.StartMode -ne 'Disabled')){throw 'Canonical service may still run; legacy remains disabled.'}
                $l=Service $legacyName
                if(-not $l -or $l.PathName -ne $legacy.PathName){throw 'Legacy registration changed; manual recovery required.'}
                Restore-Mode $legacy $legacyDelayed
                if($legacy.State -eq 'Running'){Start-Checked $legacyName $legacy.PathName}
            }
            $receipt.Status='RolledBack'
        }catch{ $receipt.Status='RecoveryRequired';Write-Warning "Rollback incomplete: $_. Receipt: $receiptPath" }
        try{$receipt | ConvertTo-Json | Set-Content -LiteralPath $receiptPath -Encoding UTF8}catch{Write-Warning "Could not update receipt: $_"}
        throw $failure
    }
    # Commit only after startup verification. Delete the old SCM registration
    # last; it is already disabled/stopped. Never delete its files or registry
    # settings. If deletion is refused, keep the working new service and
    # the disabled legacy registration rather than restarting two providers.
    if($legacy){
        try{
            $l=Service $legacyName
            if(-not $l -or $l.PathName -ne $legacy.PathName -or $l.State -ne 'Stopped' -or $l.StartMode -ne 'Disabled'){throw 'Legacy cleanup state unexpected.'}
            if((Service).State -ne 'Running' -or (Service).PathName -ne $new){throw 'New service no longer verified.'}
            Delete-Stopped $legacyName $legacy.PathName
            $receipt.Status='Migrated'
        }catch{
            $cleanupFailure=$_
            $l=Service $legacyName
            if($l -and ($l.State -ne 'Stopped' -or $l.StartMode -ne 'Disabled')){
                # An external change interrupted cleanup. Fail closed:
                # shut down the new provider rather than permit competition.
                $receipt.Status='RecoveryRequired'
                try{if((Service).PathName -eq $new){Set-Mode $name 'Disabled';Stop-Checked $name}}catch{Write-Warning "Could not stop the new provider: $_"}
                $receipt | ConvertTo-Json | Set-Content -LiteralPath $receiptPath -Encoding UTF8
                throw "Legacy service unexpectedly enabled during cleanup. Review both services and $receiptPath before use."
            }
            $receipt.Status='LegacyCleanupPending'
            Write-Warning "Automatic legacy cleanup did not complete. New provider was verified; keep legacy disabled. Receipt: $receiptPath. $cleanupFailure"
        }
    }else{$receipt.Status='Installed'}
    try{$receipt | ConvertTo-Json | Set-Content -LiteralPath $receiptPath -Encoding UTF8}catch{Write-Warning "Could not update receipt: $_"}
    Write-Output "PC Stats Sensor Service ready: $new. Receipt: $receiptPath"
    exit 0
}catch{
    $message=[string]$_
    Write-Output ("PCSTATS_ERROR: $message")
    Write-Error -ErrorAction Continue $message
    exit 1
}
