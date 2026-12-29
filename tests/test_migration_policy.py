"""Source ordering and a small fault model; NOT execution of Windows SCM."""
from pathlib import Path
from dataclasses import dataclass

root = Path(__file__).resolve().parents[1]
s = (root / 'installer/Manage-Install.ps1').read_text()
transaction = s[s.index('$legacyTouched=$false;'):s.index('# Commit only after startup verification.')]
ordered = ["Set-Mode $legacyName 'Disabled'", 'Stop-Checked $legacyName',
           'New-Service -Name $name', 'Start-Checked $name $new',
           "Set-Mode $name 'Auto'", "$receipt.Status='NewVerified'"]
assert [transaction.index(x) for x in ordered] == sorted(transaction.index(x) for x in ordered)
assert 'Delete-Stopped $legacyName $legacy.PathName' in s[s.index('# Commit only after startup verification.'):]
assert 'Restore-Mode $legacy $legacyDelayed' in transaction
assert 'Canonical service may still run; legacy remains disabled.' in transaction
assert 'Both service registrations exist.' in s
assert 'Refusing reparse point' in s
assert 'No changes made' in s
assert 'Same-File $sourceConfig $newConfig' in s
assert 'AllowLegacyMigration' in s

@dataclass
class Model:
    old: str = 'running'
    new: str = 'absent'
    old_enabled: bool = True
    new_enabled: bool = False
    def check(self):
        assert not (self.old == self.new == 'running')
        assert not (self.old_enabled and self.new_enabled)
    def step(self, stage):
        if stage == 'disable': self.old_enabled = False
        if stage == 'stop': self.old = 'stopped'
        if stage == 'create': self.new = 'stopped'
        if stage == 'start': self.new = 'running'
        if stage == 'auto': self.new_enabled = True
        if stage == 'delete': self.old = 'absent'
        self.check()

stages = ['stage','disable','stop','create','start','auto','delete']
for fail in stages + [None]:
    m = Model()
    for stage in stages:
        if fail == stage:
            if stage != 'delete':
                m.new_enabled = False
                m.new = 'absent'
                m.old = 'running'
                m.old_enabled = True
            # A deletion failure after verification leaves old disabled.
            m.check()
            break
        m.step(stage)
    if fail is None:
        assert m.old == 'absent' and m.new == 'running'
    elif fail == 'delete':
        assert m.old == 'stopped' and not m.old_enabled and m.new == 'running'
    else:
        assert m.old == 'running' and m.new == 'absent'
# Fault stopping a replacement during rollback: old remains disabled.
m = Model(old='stopped',new='running',old_enabled=False,new_enabled=False)
m.check()
print('Migration source ordering and independent failure-policy model passed; actual Windows installation untested.')
