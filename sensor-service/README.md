# EmojiPad / PC Stats Sensor Service 0.3.9

**Windows x64 native Rust service** for PC Stats Display, PC Mini IPMI, and compatible EmojiPad devices. The Windows service identity is **`EmojiPadSensorService`** so that these consumers share a single provider without contention.

This repository packages the current v0.3.9 Rust source without an older service binary. It has no external Rust crate dependencies in its `Cargo.toml`; it uses Windows APIs and optional official PawnIO modules for CPU temperatures. Unsupported sensor values remain unavailable instead of being fabricated.

## New in 0.3.9

- Nominal one-second active sampling and USB transmission (previous default
  was two seconds). The existing interval setting still accepts 1000–3000 ms.
- Below Normal process priority and Windows execution-speed power throttling
  (EcoQoS on Windows 11; the older equivalent on supported Windows 10).
  No forced affinity, no core enumeration, no timer-resolution or I/O
  priority changes. Windows chooses cores based on its scheduling policy.
- Both requests run once at service or `--console` startup, using native
  Kernel32 APIs. Failures are independent, nonfatal and logged.
- No extra runtime dependency, thread, polling timer or background process.
  The demand-driven idle logic is unchanged. Missed sampling time is not
  made up by running a batch of historical polls. Delays can still cause
  the existing freshness timeouts under heavy CPU load.
- The five-second cable/snapshot expiry, six-second display heartbeat
  timeout, all HID/serial/pipe protocols, firmware and driver policy remain
  unchanged. Full EmojiPad still records SD history at two-second cadence.
  The diagnostic `--probe` mode is unchanged.

### Configuration and upgrades

New installs and a missing config use:

```ini
interval_ms=1000
efficiency_mode=true
```

Set `efficiency_mode=false` to return to Normal priority and the OS-managed
power policy. It does not explicitly force HighQoS. Restart the service
after config changes. A missing efficiency_mode key defaults to true.

The installer deliberately preserves existing explicit interval settings.
If upgrading from 0.3.8, your installed config probably still contains
`interval_ms=2000`. To test at one second, edit the **active installed**
service.conf, not the source template. In an elevated PowerShell window:

```powershell
$svc = Get-CimInstance Win32_Service -Filter "Name='EmojiPadSensorService'"
$svc | Select-Object Name, State, PathName
```

Open service.conf beside the executable shown in PathName (A or B in the
standalone install), change the interval to 1000 and save it as UTF-8.
Leave all other values intact; optionally add efficiency_mode=true if it
is absent. Then run `Restart-Service EmojiPadSensorService`.

A failed installer upgrade still switches back to the previous untouched
slot. If manually downgrading to an older service, remove the new
efficiency_mode config key from the configuration given to that old
version, since older parsers reject unknown keys.

### Test Intel and AMD machines

After installation, confirm live data on the pad, standalone display and
Mini IPMI as applicable. Use the read-only script from the source root:

```powershell
.\sensor-service\Measure-Service.ps1 -Seconds 60
```

It reports process priority, measured CPU time and usage normalized over
all logical CPUs, current working set and private committed bytes,
plus recent startup log entries. Run as administrator if Windows restricts
access to the service process. The expected priority is BelowNormal;
the service log should say "EcoQoS request accepted" if supported.
Task Manager's efficiency icon is not required, and API acceptance alone
does not establish that every thread ran on an E-core.

For a meaningful comparison, test the same PC and display(s) at idle and
while gaming/under normal CPU load: 2000ms + efficiency off, 1000ms +
efficiency off, then 1000ms + efficiency on. Allow readings to settle
before each 60-second measurement. Check reconnect, sleep/wake, missing cable
data, telemetry continuity under load, and memory. Below-normal priority
can increase delay under intense CPU contention; enable the opt-out if
needed. Compare actual processor energy/core residency with suitable
hardware counters or ETW/WPA if available, rather than inferring power
savings from CPU time alone.

Windows APIs: [SetPriorityClass](https://learn.microsoft.com/windows/win32/api/processthreadsapi/nf-processthreadsapi-setpriorityclass),
[SetProcessInformation](https://learn.microsoft.com/windows/win32/api/processthreadsapi/nf-processthreadsapi-setprocessinformation),
[Quality of Service](https://learn.microsoft.com/windows/win32/procthread/quality-of-service).

## Build on Windows

Install a Windows MSVC Rust 1.85+ toolchain and Visual Studio C++ Build Tools, then run:

```powershell
.\sensor-service\Build.ps1
```

The script tests and builds `sensor-service/EmojiPadSensorService.exe`. Build the **standalone installer** from the repository root using:

```powershell
.\installer\Build-Installer.ps1
```

The installer handles service registration, startup, upgrades and rollback. The older `Install-Service.ps1` is for *fresh developer-only* installations and deliberately refuses to overwrite an existing service; do not use it to upgrade EmojiPad-managed installations. If EmojiPad has already installed this service, no second installation is required.

Config: [`service.conf`](service.conf). The two binary modules in [`modules`](modules/) are verified unchanged upstream PawnIO Modules 0.2.11; they are **not** a substitute for the official optional signed PawnIO driver. See [`../installer/THIRD_PARTY.md`](../installer/THIRD_PARTY.md) for licensing and verification.

Full original developer notes (including historical v0.3 verification claims): [README_UPSTREAM.md](README_UPSTREAM.md).
