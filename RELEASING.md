# Release from the canonical service repository

Current source version: 0.3.13. Build and test on Windows x64:

```powershell
.\installer\Build-Installer.ps1
```

Output: installer/output/PC-Stats-SensorService-Setup-0.3.13-win-x64.exe
and its SHA-256. Test the exact installer, upgrade from 0.3.10, legacy
migration/rollback on a safe test machine, USB and the default-on multicast path (including explicit opt-out). See MULTICAST.md and installer/MIGRATION.md. Do not commit test machine
service.conf, registry values, logs or compiled payloads.

Review and push source independently. After Windows validation only:

```powershell
git tag -a sensor-v0.3.13 -m "PC Stats Sensor Service 0.3.13 friendly PC display name"
git push origin sensor-v0.3.13
```

The tagged CI builds an artifact; an actual release and uploaded verified
installer/checksum are separate. Do not move older release tags. Only bump
consumer sensor-service.version pins after validating this canonical release.
