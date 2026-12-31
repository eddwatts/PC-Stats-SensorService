# PC Stats Sensor Service

**One lightweight native Windows telemetry service for all three hardware projects.** Written in Rust, it samples PC hardware once, distributes measurements to supported USB displays/controllers and runs without a GUI, tray application or .NET runtime.

[Releases](https://github.com/eddwatts/PC-Stats-SensorService/releases) · [Build/release instructions](RELEASING.md) · [Legacy migration guide](installer/MIGRATION.md)

> **Current development version: 0.3.15.** This repository is the canonical source and installer. Windows service and executable: `PCStatsSensorService` / `PCStatsSensorService.exe`. Consumer projects pin the canonical release; they no longer need three copies of the service.

## Supported devices

| Project | Connection | What it receives |
| --- | --- | --- |
| [EmojiPad](https://github.com/eddwatts/emoji-pad) | Verified USB HID | Core measurements, identity, hostname, UTC and optional cable readings |
| [PC Stats Display](https://github.com/eddwatts/PC-Stats-Display) | Verified USB HID | Same telemetry for its standalone gauges, graphs and recordings |
| [PC Mini IPMI](https://github.com/eddwatts/PC-Mini-IPMI) | Deliberately enrolled USB CDC/serial | Existing Scarab-compatible PC telemetry; read-only cable status replies |

One provider supports up to eight verified HID displays plus a separately registered compatible Mini IPMI. The desktop EmojiPad Tray has its own device/control role; the service is not a macro, OBS, firmware update or motherboard power controller.

```mermaid
flowchart LR
    W[Windows counters and optional sensor backends] --> S[PCStatsSensorService]
    S -->|HID| E[EmojiPad]
    S -->|HID| D[PC Stats Display]
    S -->|Host telemetry| I[PC Mini IPMI]
    I -->|Read-only cable readings/faults| S
```

## Features

- Native Windows CPU load, GPU load, RAM and VRAM readings; CPU/GPU temperatures where a supported backend supplies them.
- CPU/GPU names, vendor identities, hostname and UTC anchors on capable display firmware; the original numeric HID packet remains compatible.
- Optional network statistics for Mini IPMI and the legacy compatible local telemetry pipe.
- Read-only GPU connector temperatures/faults from Mini IPMI. The service distinguishes unavailable and configured-faulty probes, and forwards the information to capable displays. Nothing in this path changes thermal settings or commands power/reset.
- One-second default sample/transmission target; configurable from 1,000 to 3,000 ms. The device's separate recording interval and SD/flash flush policies are firmware choices.
- Below-normal process priority and Windows EcoQoS enabled by default to reduce contention; Windows decides how to schedule cores. No hard-coded efficiency-core affinity or catch-up bursts.
- Idle handling when no consumers are active, releasing sampler handles after an idle period, and reconnect handling for verified USB devices.
- No external Rust crate dependencies in the service manifest; Windows APIs and optional official low-level sensor components.

## Extended multicast (0.3.14; unchanged in 0.3.15)

An optional/default-on extended stream on adjacent UDP port **47778** shares
the existing machine ID. Existing USB/HID/pipe and multicast v1 traffic are
unchanged. Additional CPU, GPU, system, storage, network, power and hardware
inventory data uses existing readings or slower native Windows counters.
No new driver or worker, no inbound listener. See [EXTENDED-MULTICAST.md](EXTENDED-MULTICAST.md)
for schema, units, controls, performance measurements and Windows soak checklist.
This is a source release for testing; detailed display pages are a later step.

## Standard multicast telemetry (v1)

Optional local IPv4 UDP output shares the same packet destination **239.255.77.77:47777** for every PC. Enabled by default (including upgrades with no multicast setting); set multicast_enabled=false to opt out. Existing explicit settings are preserved. The existing USB/serial/pipe transports are unchanged. A stable randomly generated identifier lives in a machine registry key independent of the installer A/B slots; the session and sequence identify service runs and samples. The sender requires no requests and is nonblocking; with multicast enabled the service samples even when no USB device is present.

Since 0.3.12, the service also sends the same persistent ID over capability-negotiated USB to Display 0.6.4-preview.2. A new connection token lets that display auto-select on a newly verified USB connection without overriding later manual selection. Older device protocols are unaffected.

See [multicast protocol, configuration and test procedure](MULTICAST.md). No authentication or encryption in protocol v1; use only a trusted local network. The display wireless preview is a separate optional firmware update. Do not publish untested Windows builds.

## Friendly PC name (since 0.3.13)

Both the standalone installer and the updated EmojiPad installer offer a PC display name, defaulting to the Windows computer name (or your previously saved custom name). For example, entering Gaming PC saves `display_name=Gaming-PC` in the active service.conf. Leave it blank to fall back to the Windows name automatically. Names use up to 36 ASCII letters, digits, hyphens and underscores, beginning with a letter or digit; the installer converts spaces to hyphens for existing display protocol compatibility.

USB HID hostname packets (E5) and multicast packets use the same label. The persistent machine ID, Windows hostname and service identity are unchanged. Existing recordings keyed by machine ID continue under the same identity although earlier files may retain an earlier label. Legacy Mini-IPMI CDC telemetry and numeric HID packets are unchanged.

For a manual change, edit service.conf beside the running service executable (slot A or B) as administrator, then restart PCStatsSensorService. A silent setup retains the previous setting unless explicitly passed /DISPLAYNAME=Gaming-PC or /USEWINDOWSNAME. An unchanged/default name does not force a restart; a requested change is applied to the inactive install slot before verification/switch and retains rollback.

## Sensor backends

- Native Windows monitoring for core metrics, with WDDM GPU counters where available.
- CPU temperature via compatible official signed PawnIO driver/modules when installed and selected; driver-free mode is available and may have unavailable CPU temperature.
- Optional NVIDIA NVML fallback only after three missing WDDM temperature samples for the selected NVIDIA GPU.
- Missing, unsupported or stale readings are unavailable, not invented zero values. Temperature accuracy depends on supported hardware, drivers and operating-system behaviour.

PawnIO is optional, not a prerequisite for the whole service. As of 0.3.15 the standard standalone and EmojiPad installers bundle the checksum-pinned official driver and offer an unchecked installation task only when neither an existing PawnIO registration nor the official DLL is detected. Unattended installation does not install a driver. Use `-NoPawnIO` when building a driver-free package. Existing driver selection and configuration are preserved on upgrade unless the user explicitly selects and successfully installs a missing driver; that action enables automatic CPU monitoring if previously configured as native. Only use official signed distributions. Do not disable platform protections to obtain readings. The modules bundled in the build source have upstream checksums and are not a substitute for the official driver. See [third-party notices](installer/THIRD_PARTY.md).

## Install and migrate

Windows 10/11 x64. Use the trusted standalone installer from [Releases](https://github.com/eddwatts/PC-Stats-SensorService/releases) when available, or build it locally. Current full EmojiPad Setup bundles the same standalone installer; PC Stats Display's compatibility wrapper delegates to it.

**Only run one telemetry provider.** If the recognised legacy Rust service `EmojiPadSensorService` is already installed, the 0.3.10 installer offers explicit migration instead of starting a second service. It stages and verifies the replacement, preserves existing configuration and Mini IPMI enrolment keys, disables/stops the old service, starts the new one and only then removes the old service registration. Failure attempts rollback; unknown/custom or simultaneous registrations are refused for manual review. Silent migration requires explicit `/MIGRATELEGACY`.

Review the [migration and rollback guide](installer/MIGRATION.md), retain backups and verify the result:

```powershell
Get-CimInstance Win32_Service |
    Where-Object { $_.Name -in @('PCStatsSensorService','EmojiPadSensorService') } |
    Select-Object Name,State,StartMode,PathName
```

Expected after successful migration: one `PCStatsSensorService` service, Running, Auto. Full EmojiPad uninstallation leaves the shared service installed; remove it independently only if no other device uses it. Do not reinstall old conflicting service packages.

## Configuration and troubleshooting

See [service.conf](sensor-service/service.conf) for the distributed defaults. Edit the installed configuration associated with the service, preserving a backup; changes take effect on restart.

| Setting | Default | Purpose |
| --- | --- | --- |
| `interval_ms` | 1000 | 1000–3000 ms heartbeat/sample target |
| `efficiency_mode` | true | Below-normal priority and EcoQoS |
| `cpu_mode` | auto | Official PawnIO if available; native disables PawnIO |
| `nvml_fallback` | true | Conditional NVIDIA temperature fallback |
| `emojipad` | true | Compatible HID display delivery |
| `mini_ipmi` | true | Registered serial device delivery |
| `mini_ipmi_enroll` | false | Opt-in registration/discovery; do not enable by default |
| `legacy_pipe` | true | Existing local pipe compatibility |
| `network_alias` | blank | Optional exact adapter alias |
| `multicast_enabled` | true | Local UDP output; set false to opt out |
| `multicast_address` / `multicast_port` | 239.255.77.77 / 47777 | Shared destination |
| `multicast_interface` | blank | Optional local outgoing IPv4 address |

Close debug serial monitors and flashers before testing Mini IPMI telemetry. Its serial port is exclusive; the service cannot use it while another program owns it. Verify the enrolled identity and the new firmware's serial ID when replacing a board. HID telemetry and a display's separate CDC CSV interface are distinct.

For an administrative restart where needed, use `Restart-Service PCStatsSensorService`. This temporarily stops host telemetry; the independently powered display/IPMI device should mark it unavailable and recover on fresh packets. Never restart while device safety depends on unverified settings.

Check resource use without opening Studio:

```powershell
Get-Process PCStatsSensorService -ErrorAction Stop |
    Select-Object Id,StartTime,CPU,
        @{Name='RAM_MB';Expression={[math]::Round($_.WorkingSet64/1MB,2)}},
        @{Name='Private_MB';Expression={[math]::Round($_.PrivateMemorySize64/1MB,2)}}
```

The developer's 29 December 2026 continuing service test observed approximately 11.7 MB working set and 7 MB private memory, with CPU time reported cumulatively at about 34 seconds in one capture. These are single-machine observations, not a benchmark guarantee. Log intervals, sensor backends, connected devices and OS memory accounting affect results.

## Build from source

Windows x64 developer machine with Rust stable MSVC (crate minimum 1.85), Visual Studio C++ Build Tools/Windows SDK and Inno Setup 6.3+/7.

```powershell
# Tests and native service executable:
.\sensor-service\Build.ps1

# Standalone setup and checksum:
.\installer\Build-Installer.ps1
```

Installer output: `installer/output/PC-Stats-SensorService-Setup-0.3.15-win-x64.exe` and companion SHA-256 file. The developer-only direct installation script is for fresh installations, not a replacement for the installer migration/upgrade path.

Consumers use a `sensor-service.version` pin and resolve the exact `sensor-v0.3.15` release tag. A clean local checkout at that tag can be provided to the consumer build. Do not copy source folders into the other repositories. On subsequent changes, bump the version, update consumer pins only when the canonical release is ready, and never move an existing release tag.

See [releasing](RELEASING.md) and [service source documentation](sensor-service/README.md). Test the exact installer artifact before creating the GitHub Release. Commit source independently of installer payloads; never publish private service configuration, device enrolment information, logs or credentials.

## Testing and platform support

The developer has exercised live telemetry with the related devices, including an extended running-service observation and display data recording. A multi-device soak, real Windows service migration/rollback, clean install/upgrade/uninstall, driver-free and optional driver paths, and reconnect behaviour should be retested with each release. Existing USB display recording continues to work with 0.3.10; wireless preview requires the multicast output of 0.3.12 or newer.

Windows x64 is the supported target. Experimental Linux/Steam Deck work is separate and is not represented as supported by this installer.

## Related resources and licence

- [EmojiPad](https://github.com/eddwatts/emoji-pad) — macro pad, Studio and Tray.
- [PC Stats Display](https://github.com/eddwatts/PC-Stats-Display) — standalone screen and recordings.
- [PC Mini IPMI](https://github.com/eddwatts/PC-Mini-IPMI) — independent PC controller.
- [ESP32 Web Flasher](https://github.com/eddwatts/ESP32-Web-Flasher) — [browser firmware installer](https://eddwatts.github.io/ESP32-Web-Flasher/). The service installer itself is a separate Windows download.

Original software: [MIT](LICENSE). Third-party modules/drivers retain their own copyright and licensing conditions; see [notices](installer/THIRD_PARTY.md).
