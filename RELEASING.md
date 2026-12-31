# Release from the canonical service repository

Current source version: 0.3.15. Build and test on Windows x64:

```powershell
.\installer\Build-Installer.ps1
```

Output: installer/output/PC-Stats-SensorService-Setup-0.3.15-win-x64.exe
and its SHA-256. Test the exact installer, upgrade from 0.3.10, legacy
migration/rollback on a safe test machine, USB and the default-on multicast path (including explicit opt-out). See MULTICAST.md, EXTENDED-MULTICAST.md and installer/MIGRATION.md. This installer-only update keeps the 0.3.14 telemetry implementation. Test the PawnIO offer on a fresh PC, existing driver, decline, successful installation, failed installation, driver-free build and EmojiPad nested setup before tagging. Validate the extended stream remains compatible. Do not commit test machine
service.conf, registry values, logs or compiled payloads.

Review and push source independently. After Windows validation only:

```powershell
git tag -a sensor-v0.3.15 -m "PC Stats Sensor Service 0.3.15 optional PawnIO installer defaults"
git push origin sensor-v0.3.15
```

The tagged CI builds an artifact; an actual release and uploaded verified
installer/checksum are separate. Do not move older release tags. Only bump
consumer sensor-service.version pins after validating this canonical release.
