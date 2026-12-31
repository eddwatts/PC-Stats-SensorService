"""Source-level release/ABI/config guards; run native Rust tests on Windows too."""
from pathlib import Path
import hashlib
import tomllib
import re
r = Path(__file__).resolve().parents[1]
def read(f): return (r/f).read_text(encoding="utf-8")
def sha(f): return hashlib.sha256((r/f).read_bytes()).hexdigest().upper()
svc="sensor-service/"
runtime=read(svc+"src/runtime.rs")
win=read(svc+"src/win.rs")
conf=dict(line.split("=",1) for line in read(svc+"service.conf").splitlines() if line and not line.startswith("#"))
assert conf["interval_ms"]=="1000" and conf["efficiency_mode"]=="true"
assert conf["multicast_enabled"]=="true"
assert conf["multicast_address"]=="239.255.77.77" and conf["multicast_port"]=="47777"
multicast=read(svc+"src/multicast.rs")
assert "Self{enabled:true,group:GROUP,port:PORT,interface:None,extended:true,disk_capacity:true}" in multicast
assert "multicast:crate::multicast::Settings::default()" in runtime
assert '"multicast_enabled"=>c.multicast.enabled=boolean()?' in runtime
assert "ID.get_or_init(read_machine_id).clone()" in multicast
usb=read(svc+"src/usb.rs")
protocol=read(svc+"src/protocol.rs")
assert "protocol::machine_capability(&cap)" in usb
assert "crate::multicast::machine_id()" in usb
assert "protocol::machine_id_packets(id,packet[4],self.connection)" in usb
assert usb.index("protocol::machine_id_packets(id,packet[4],self.connection)") < usb.index("HidD_SetFeature(self.h.0,packet.as_ptr(),17)")
assert "p[11]==b'M'&&p[12]==1" in protocol

assert "interval:Duration::from_secs(1),efficiency_mode:true" in runtime
assert '"efficiency_mode"=>c.efficiency_mode=boolean()?' in runtime
assert "1000..=3000" in runtime
assert "crate::win::configure_efficiency(config.efficiency_mode);" in runtime
run=runtime.split("fn run(config:Config)",1)[1]
assert run.index("configure_efficiency") < run.index("thread::Builder")
assert "const BELOW_NORMAL_PRIORITY_CLASS:u32=0x0000_4000" in win
assert "const NORMAL_PRIORITY_CLASS:u32=0x0000_0020" in win
assert "const PROCESS_POWER_THROTTLING:i32=4" in win
assert "const PROCESS_POWER_THROTTLING_EXECUTION_SPEED:u32=1" in win
assert re.search(r"#\[repr\(C\)\]\s*#\[derive\([^\n]*\)\]\s*struct ProcessPowerThrottlingState\s*\{\s*version:u32,\s*control_mask:u32,\s*state_mask:u32,",win)
assert "mem::size_of::<ProcessPowerThrottlingState>()==12" in win
assert "SetPriorityClass(process,priority)" in win
assert "SetProcessInformation(process,PROCESS_POWER_THROTTLING" in win
assert "control_mask:mask,state_mask:mask" in win
assert "request unavailable: {err}; continuing" in win
assert "SetProcessAffinityMask" not in win and "SetThreadAffinityMask" not in win
assert ".filter(|(t,_)|t.elapsed()<Duration::from_secs(5))" in runtime
assert "if shared.demanded()||multicast.is_some(){config.interval}else{Duration::from_secs(10)}" in runtime
assert "Same-File $sourceConfig $newConfig" in read("installer/Manage-Install.ps1")
assert "Check-Existing $old" in read("installer/Manage-Install.ps1")
assert 'const NAME:&str="PCStatsSensorService";' in runtime
assert r"SOFTWARE\EmojiPadSensorService\MiniIPMI" in read(svc+"src/usb.rs")
assert r"SOFTWARE\EmojiPadSensorService\Runtime" in read(svc+"src/usb.rs")
manifest=tomllib.loads(read(svc+"Cargo.toml"))
version=manifest["package"]["version"]
assert re.fullmatch(r"\d+\.\d+\.\d+",version) and not manifest.get("dependencies")
assert tomllib.loads(read(svc+"Cargo.lock"))["package"][0]["version"]==version
assert '$version=$manifestVersion.Groups[1].Value' in read("installer/Build-Installer.ps1")
assert '"/DAppVersion=$version"' in read("installer/Build-Installer.ps1")
assert '#ifndef AppVersion' in read("installer/PCStatsSensorService.iss")
assert "sensor-v$version" in read(".github/workflows/build-sensor-service.yml")
assert "Setup-${{ steps.version.outputs.version }}-win-x64.exe.sha256" in read(".github/workflows/build-sensor-service.yml")
assert sha(svc+"modules/AMDFamily17.bin")=="DAE74615761B78BDF064DFB3E136252DDCC6FC727D88F14738D0E5800D427A91"
assert sha(svc+"modules/IntelMSR.bin")=="D6ED85D65AB17A22F813EF98207D6D537155EE2DED5976A21CB48413C9B92E5F"
print(f"{version} config, scheduler ABI, release version and pinned module source checks passed.")
