"""Source checks, not a native installer or Rust execution test."""
from pathlib import Path
r=Path(__file__).resolve().parents[1]
def read(p): return (r/p).read_text()
src="sensor-service/src/"
m=read("installer/Manage-Install.ps1")
i=read("installer/PCStatsSensorService.iss")
assert 'display_name=' in read("sensor-service/service.conf")
assert 'protocol::parse_display_name(v)?' in read(src+"runtime.rs")
assert 'Publisher::new(&config.multicast,config.display_name.as_deref())' in read(src+"runtime.rs")
assert 'hostname:protocol::resolved_display_name(display_name)' in read(src+"multicast.rs")
assert 'protocol::host_packets(display_name)' in read(src+"usb.rs")
assert 'crate::multicast::machine_id()' in read(src+"usb.rs")
assert 'id:machine_id()?' in read(src+"multicast.rs")
# The no-restart startup repair has an earlier registration guard. Scope
# this ordering assertion to the actual inactive-slot staging transaction.
stage=m[m.index("    Ordinary $dest;"):]
assert stage.index("Same-File $sourceConfig $newConfig") < stage.index("Write-DisplayName $newConfig $desiredName") < stage.index("Assert-Same $old (Service)")
assert '$same -and -not $renameChanged' in m
assert 'QueryDisplayName' in m and 'PCSTATS_DISPLAY_NAME:' in m
assert 'NameRequested := ExplicitName' in i and 'NameParams() + PawnArgs, Code' in i
print("Friendly name source, transport identity and staged config checks passed.")
