"""Source/independent wire-size checks. Native code is tested by cargo on Windows."""
from pathlib import Path
import hashlib
import json

root = Path(__file__).resolve().parents[1]
src = root / "sensor-service" / "src"
def read(name):
    return (src/name).read_text(encoding="utf-8")
def sha(s):
    return hashlib.sha256(s.encode()).hexdigest()

# v0.3.13 wire and USB transport source must not change. Normalized LF so
# these checks also work in a Windows checkout.
assert sha(read("protocol.rs")) == "9e92fcb3ecc1571d0f11930aa04cc7f7a19a70f6b969d0bcb3eccb049e892a11"
assert sha(read("usb.rs")) == "28b0937cb178b1c582e91d0637d0ca91b8861100c96940b5e24ca1ca1b1bb6c2"
assert sha(read("pipe.rs")) == "6c1bf3923bf7cdaaf6e3e6954d03eb7d720d0ea7dd7a1f9ae005979e9f95e0c8"
m=read("multicast.rs")
assert sha(m[m.index("pub fn encode("):m.index("#[cfg(all(windows")]) == "d3cf1413d36da415fd67092636f84ee1553bfb45118be9ac3b04f8c436c64f79"
assert "crate::extended::port(self.settings.port)" in m
assert "fn can_send_extended" in m
detail=m[m.index("pub fn send_extended"):m.index("pub fn reset_socket")]
assert "self.socket=None" not in detail and "self.seq=" not in detail
assert "send_to" in detail and "self.extended_retry" in detail
r=read("runtime.rs")
assert "multicast.as_ref().is_some_and(|p|p.extended_enabled())" in r
assert r.index("p.send(&sample") < r.index("SNAPSHOT.notify();HID_WAKE.notify();",r.index("p.send(&sample")) < r.index("s.finish_extended()")
assert 'if p.can_send_extended()&&!stopping()' in r
assert "extended_sent=" in r and "detail_avg_us=" in r
assert '"multicast_extended"=>c.multicast.extended=boolean()?' in r
assert '"multicast_disk_capacity"=>c.multicast.disk_capacity=boolean()?' in r
w=read("win.rs")
sampler=w[w.index("pub struct Sampler"):]
assert sampler.count(".perf().ok()")==1
assert "d.gpu(g,perf.as_ref(),engine_totals.as_ref()" in sampler
assert sampler.count("net_snapshot()")==1 and sampler.count("memory_status()")==1
d=read("win_extended.rs")
assert "counter_array(self.counters[i],128*1024)" in d
assert not any(x in d for x in ("CreateFileW","DeviceIoControl","GetDiskFreeSpaceExW"))
assert "std::mem::take(&mut self.batch)" in d
e=read("extended.rs")
assert "MAX_PACKET: usize = 1200" in e and "MAX_DATA: usize = 920" in e
# Independent worst-case envelope/fragmentation model and data shape fixtures.
def wire(kind,data,part=31,parts=32):
    return json.dumps(dict(v=2,id="a"*32,session="b"*16,seq=2**32-1,base_seq=2**32-1,
        utc_ms=4102444799999,kind=kind,part=part,parts=parts,data=data),separators=(",",":"))
worst="x"*24
assert len(wire(worst,"x"*918)) <= 1200
def chunks(rows):
    chunks=[]; part=[]
    for row in rows:
        if len(json.dumps(part+[row],separators=(",",":")))>920:
            chunks.append(part);part=[]
        part.append(row)
    chunks.append(part)
    return chunks
fixtures={
    "logical":[[65535,i%64,1000,20000] for i in range(256)],
    "topology":[[65535,i%64,i,255] for i in range(256)],
    "network":[["f"*16,"a"*48,2**32-1,10**13,10**13,10**12,10**12,2**64-1,2**64-1,2**64-1,2**64-1] for _ in range(16)],
    "gpu_inventory":[["f"*40,"g"*80,2**64-1,2**64-1,2**64-1] for _ in range(16)],
    "disk":[[2**32-1,10**12,10**12,1000] for _ in range(16)],
    "volume":[[chr(65+i)+":",10**9,1000,10**12] for i in range(26)],
}
for k,rows in fixtures.items():
    parts=chunks(rows)
    assert len(parts)<=32 and [r for p in parts for r in p]==rows
    for i,part in enumerate(parts):
        packet=wire(k,part,i,len(parts))
        assert len(packet)<=1200 and json.loads(packet)["data"]==part
print("Extended stream source isolation, cadence/ABI guards, legacy SHA-256, and independent packet bounds passed.")
