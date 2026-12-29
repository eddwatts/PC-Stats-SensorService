# PC Stats Sensor Service — shared Windows telemetry
Version **0.3.10**. Canonical source for EmojiPad, PC Stats Display and PC Mini IPMI.

The Windows service and executable are **PCStatsSensorService** /
**PCStatsSensorService.exe**. Existing HID/pipe protocols and the legacy
registry keys under EmojiPadSensorService are retained for compatibility,
including Mini IPMI USB enrolment. The v0.3.10 Rust sources are unchanged
from the saved standalone release; installer integration is the change.

Build on Windows x64 with Rust MSVC, Visual Studio C++ Build Tools, Inno Setup
6.3+ or 7:
```powershell
.\installer\Build-Installer.ps1
```
The standalone installer is also bundled into full EmojiPad Setup, keeping
one independently installed service. Uninstalling EmojiPad does not remove
the shared service. PC Stats Display and Mini IPMI use the standalone release.
Do not manually install two telemetry providers.

- [Release workflow](RELEASING.md)
- [Legacy migration, rollback and tests](installer/MIGRATION.md)
- [Service documentation](sensor-service/README.md)
- [Third-party notices](installer/THIRD_PARTY.md)

Windows installer builds and migration are not tested in the Linux preparation
environment. Do not publish unverified binaries.
