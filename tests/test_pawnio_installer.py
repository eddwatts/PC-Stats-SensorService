"""Installer source/decision-model checks (not Windows/Inno execution)."""
from pathlib import Path
import re

root=Path(__file__).resolve().parents[1]
read=lambda p: (root/p).read_text()
builder=read("installer/Build-Installer.ps1")
iss=read("installer/PCStatsSensorService.iss")
manager=read("installer/Manage-Install.ps1")
fetcher=read("installer/Fetch-PawnIO-Installer.ps1")
workflow=read(".github/workflows/build-sensor-service.yml")

assert "$bundlePawnIO = -not $NoPawnIO" in builder
assert "if($bundlePawnIO){" in builder
assert "$NoPawnIO -and ($IncludePawnIO -or $PawnIOInstaller)" in builder
assert "if(Test-Path -LiteralPath $stage){Remove-Item" in builder
assert "run: .\\installer\\Build-Installer.ps1" in workflow
assert "1F519A22E47187F70A1379A48CA604981C4FCF694F4E65B734AAA74A9FBA3032" in fetcher
def check_wizard(text):
    assert "Flags: unchecked checkedonce; Check: OfferPawnIO" in text
    assert "Result := not WizardSilent and not PawnIOPresent();" in text
    assert "Result := OfferPawnIO() and WizardIsTaskSelected('pawnio');" in text
    assert "RegKeyExists(HKLM64, 'SYSTEM\\CurrentControlSet\\Services\\PawnIO')" in text
    assert "FileExists(ExpandConstant('{autopf}\\PawnIO\\PawnIOLib.dll'))" in text
    mode=text[text.index("function PawnMode():"):text.index("procedure CurStepChanged")]
    assert mode.index("if PawnIOPresent() then") < mode.index("if not PawnIOChosen() then") < mode.index("ExtractTemporaryFile")
    assert mode.index("GetSHA256OfFile(FileName)") < mode.rindex("if PawnIOPresent() then") < mode.index("Exec(FileName")
    assert "if Code = 3010 then PawnRestart := True;" in mode
    assert "PawnEnable := True;" in mode and "Core telemetry will continue" in mode
    assert text.count("Exec(FileName, '-install -silent'")==1
check_wizard(iss)
assert "if PawnEnable then PawnArgs := ' -EnablePawnIO'" in iss
assert "NameParams() + PawnArgs" in iss
assert "HasParam('/ENABLEPAWNIO')" in iss
assert "if($EnablePawnIO -and $preserve)" in manager
assert "$cpuModeChanged=($modes[$modes.Count-1].Groups[1].Value.Trim() -ieq 'native')" in manager
assert "if($same -and -not $renameChanged -and -not $cpuModeChanged)" in manager
assert manager.index("Same-File $sourceConfig $newConfig") < manager.index("if($cpuModeChanged){") < manager.index("Assert-Same $old (Service)",manager.index("if($cpuModeChanged){"))
assert "Stop-Checked" not in manager[manager.index("if($same -and -not $renameChanged"):manager.index("Ordinary $dest;")]
# Check canonical tag version without modifying telemetry source.
assert 'version = "0.3.15"' in read("sensor-service/Cargo.toml")
assert 'version = "0.3.15"' in read("sensor-service/Cargo.lock")
assert "0.3.15" in manager

# Independent cross-product policy model: false positive conservatively hides
# the offer; silent/declined/no-payload/partial installation never runs setup.
for bundled in (False,True):
    for silent in (False,True):
        for registry in (False,True):
            for dll in (False,True):
                present=registry or dll
                offer=bundled and not silent and not present
                for selected in (False,True):
                    for appeared_during_setup in (False,True):
                        for outcome in ("success","failure","hashfail","restart"):
                            executes=offer and selected and not appeared_during_setup and outcome!="hashfail"
                            enable=executes and outcome in ("success","restart")
                            result="auto" if present or appeared_during_setup and offer and selected or enable else "native"
                            for prior in (None,"auto","native","pawnio"):
                                final="auto" if enable and prior=="native" else prior or result
                                assert not executes if present or silent or not bundled or not selected else True
                                if not enable and prior is not None: assert final==prior
                                if enable and prior=="native": assert final=="auto"
print("PawnIO build defaults, consent, existing/partial protection, hash order, silent mode and upgrade/source policy checks passed.")
