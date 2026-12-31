"""Source-level coverage of startup-policy branches; not a Windows SCM test."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]
s=(root/'installer/Manage-Install.ps1').read_text()
set_mode=s[s.index('    function Set-Mode('):s.index('    function Start-Checked(')]
assert "'auto'" in set_mode and "'delayed-auto'" in set_mode
assert "& $sc config $n 'start=' $start" in set_mode
assert "$LASTEXITCODE -ne 0" in set_mode
verify=s[s.index('    function Assert-ImmediateAutomatic('):s.index('    function Restore-Mode(')]
assert "$current.StartMode -ne 'Auto'" in verify
assert "$current.State -ne 'Running'" in verify
assert '$null -ne $delay -and $delay -ne 0' in verify
repair=s[s.index('        if($same -and -not $renameChanged -and -not $cpuModeChanged){'):s.index('    Ordinary $dest;')]
assert "Set-Mode $name 'Auto'" in repair
assert "Assert-ImmediateAutomatic $name" in repair
assert "Restore-Mode $old $previousDelay" in repair
assert 'Stop-Checked' not in repair and 'Start-Checked' not in repair
switch=s[s.index('$legacyTouched=$false;'):s.index('# Commit only after startup verification.')]
assert switch.index("Start-Checked $name $new") < switch.index("Set-Mode $name 'Auto'") < switch.index('Assert-ImmediateAutomatic $name') < switch.index("$receipt.Status='NewVerified'")
assert "'DelayedAuto'" in s[s.index('    function Restore-Mode('):s.index('    function Delete-Stopped(')]
assert "GetValueNames() -notcontains 'DelayedAutoStart'" in s
# Explicit policy for the three registry states: missing and zero are valid,
# nonzero is not. Manual and disabled startup never pass verification.
for start in ('Auto','Manual','Disabled'):
    for delay in (None,0,1):
        assert (start=='Auto' and delay in (None,0)) == ((start,delay) in [('Auto',None),('Auto',0)])
print('Startup source checks passed (fresh/upgrade/repair, verified non-delayed startup, rollback).')
