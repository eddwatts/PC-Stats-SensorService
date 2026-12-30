# PC Stats Sensor Service 0.3.13 — multicast v1

Outbound-only UDP, enabled by default. All PCs send to one shared destination, default
239.255.77.77:47777. The normal sampling interval drives the output, 1 s by
default (1000..3000 ms). TTL=1. No inbound listener, no extra sampler, no
worker, no additional crates. Socket errors are rate limited and retried
without stopping existing USB and pipe telemetry. Enabling output means
sampling continues when otherwise idle. An initial identity failure disables
only multicast and is logged; correct the registry access/identity and restart.

The 0.3.13 setup preserves installed configuration, except for an explicitly changed friendly display name. Existing
0.3.10 configurations without a multicast_enabled setting now inherit true.
An explicit multicast_enabled=false still disables network output. Fresh
installs start sending automatically; an upgrade does not overwrite a prior
explicit choice. There is no public-network-profile detection: disable output
on PCs attached to networks where local telemetry disclosure is unwanted.
If you need to adjust the settings, edit the **active slot's** service.conf
as administrator (not the inactive slot or setup payload). To locate it:

```powershell
Get-CimInstance Win32_Service -Filter "Name='PCStatsSensorService'" |
    Select-Object Name,State,PathName
```

The active executable lives in ServiceSlots\A or B. These are the defaults;
add or edit keys in place only if you need to change them (do not duplicate):

```ini
multicast_enabled=true
multicast_address=239.255.77.77
multicast_port=47777
multicast_interface=
```

Use multicast_enabled=false to disable transmission. Blank interface uses Windows routing. With two NICs, set the local IPv4
address of the intended LAN adapter, not the multicast or receiver address.
Use the default group and port for display preview. Restart the service
from an elevated PowerShell prompt once the PC is safe to lose telemetry
temporarily:

```powershell
Restart-Service PCStatsSensorService
.\tools\Listen-Multicast.ps1 -Seconds 30
# On another Windows computer with the script:
.\tools\Listen-Multicast.ps1 -Seconds 30
```

Use -Raw for the received JSON; -Interface specifies the listener's local
IPv4 address. Allow only the intended local network profile through any
firewall you control, if reception is blocked; no firewall rules or port
forwards are installed automatically. Wi-Fi client isolation and VLAN
boundaries may prevent multicast. The sender does not receive commands.
UDP delivery is not guaranteed. The ID identifies records, not authenticity.
Anyone on the receiving network may observe or forge this telemetry. Do not
use it for safety-critical control or on untrusted networks.

## Wire format

One UTF-8/ASCII JSON object per datagram, **maximum 768 bytes**. v1 sender
emits the canonical field order without whitespace outside strings or
escaped strings. Receivers may enforce these bounds. Example:

```json
{"v":1,"id":"0123456789abcdef0123456789abcdef","session":"012345679abcdef0","seq":7,"utc_ms":1798502401000,"name":"TEST-PC","cpu":"ABC","gpu":"","cv":0,"gv":0,"values":[523,null,null,900,500,null,null,412],"faults":1,"down_kib_s":null,"up_kib_s":null}
```

- id: random 128-bit ID (32 lowercase hex), stable across reboot and A/B
  upgrades. Stored as 16-byte REG_BINARY SenderId in the 64-bit HKLM
  SOFTWARE\PCStatsSensorService\Multicast key. It is not Windows MachineGuid,
  a MAC address, secret, or authentication token. If cloning a machine image,
  do not clone an already-created SenderId to another independently monitored PC.
- session: random 64-bit nonzero value (16 lowercase hex) per service process.
- seq: unsigned 32-bit wrapping counter per session; ignore duplicates and
  out-of-order packets. A reboot may reset seq, distinguished by session.
- utc_ms: sender Unix UTC milliseconds in 2020..2099, otherwise null.
- name: sanitized hostname (max 36 ASCII letters/digits/hyphen/underscore).
  cpu/gpu: bounded 80-character printable ASCII model names (quotes and
  backslashes omitted). cv/gv: vendor 0 unknown, 1 Intel, 2 AMD, 3 NVIDIA.
- values: eight nullable integers in tenths: CPU °C, CPU %, GPU °C, GPU %,
  RAM %, VRAM %, cable A °C, cable B °C. Bounds match HID (0..2000 CPU/GPU
  temp, 0..1000 load/memory, 0..1500 cable temperature). A fault has null
  cable reading and its bit in faults (A=1, B=2). Stale cables become null.
- down_kib_s/up_kib_s: nullable integer KiB/s, bounded to 1,024,000,000.
  Existing wire temperature semantics unchanged.

## Build

```powershell
.\sensor-service\Build.ps1
.\installer\Build-Installer.ps1
```

Test the actual installer and start/stop/restart, two or more PCs broadcasting
simultaneously, idle with no USB consumers, suspend/resume, local IPv4
interface changes, network loss, older USB devices and extended service
resource use. The Windows compiler/runtime and PowerShell are not available
in the preparation environment. Native Rust tests are included; source policy
checks and matching C++ receiver fixtures are not Windows runtime evidence.
No binaries are included. Consumer pins remain at 0.3.10 until the 0.3.13
canonical artifact has been verified and tagged; existing devices remain
compatible.

## Shared USB machine identity (0.3.12)

The same persistent SenderId is also sent to displays advertising the new
M/1 capability. The service loads the ID once per process, shared by USB
and multicast. This works even with multicast_enabled=false. A missing or
invalid registry identity does not stop legacy numeric USB telemetry.

The original EPTM GetFeature signature and 17-byte HID report (including
report ID 0x21) remain unchanged. New firmware sets bytes 11/12 of that
report to ASCII M / 1, in addition to N/1 and X/1. Only such firmware
receives two 17-byte E8 chunks immediately before each E3 numeric sample:

| Byte (incl. report ID) | Meaning |
| --- | --- |
| 0 | 0x21 report ID |
| 1 | 0xE8 |
| 2 | 1 |
| 3 | chunk 0 or 1 |
| 4 | corresponding E3 sample sequence |
| 5..12 | eight binary sender-ID bytes |
| 13..16 | nonzero little-endian USB connection token |

The two chunks must arrive in order, match sequence and connection token,
and be consumed once by the matching E3. A new verified HID handle gets a
new connection token; ordinary reports do not trigger auto-selection.
This adds two small feature reports per sample only for compatible
displays, not extra hardware polling. It allows a direct USB source and
its multicast copy to be associated unambiguously without relying on a
computer name. Computer names remain human-readable labels. No new
authentication or control protocol is introduced.

Display preview 2 needs this service for identified USB recording;
older services still provide untagged USB live readings. Existing
EmojiPad and Mini IPMI protocols are unchanged. Test USB and multicast
on two or three computers, with the same name if possible, and explicitly
check that disabling multicast still emits the USB ID.

## Friendly name (0.3.13)

Set display_name in service.conf (blank = Windows computer name). It is also sent over USB HID E5; the stable sender ID is unchanged. Historical recordings remain keyed by ID. The installer accepts spaces and converts them to hyphens.
