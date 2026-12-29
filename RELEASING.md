# One source, three consumers

The canonical repository name is **eddwatts/PC-Stats-SensorService**.
The existing Windows service identity remains **EmojiPadSensorService**.
No device IDs, telemetry protocols, service binary names or data locations
change. The consumer projects are EmojiPad, PC Stats Display and PC Mini IPMI.

## First setup (Windows PowerShell)

Extract this folder into C:\pc-mini-ipmi\github\PC-Stats-SensorService
(or your usual Git workspace). Review LICENSE, installer/THIRD_PARTY.md,
service.conf and all files before making a public repository. Do not copy live
installed service configurations, logs or binaries into this source checkout.

If the GitHub repo does not already exist, create an empty public repo with
that name on github.com (no generated README), then:

```powershell
Set-Location C:\pc-mini-ipmi\github\PC-Stats-SensorService
git init -b main
git add -A
git diff --cached --stat
git commit -m "PC Stats Sensor Service v0.3.9 - shared canonical source"
git remote add origin https://github.com/eddwatts/PC-Stats-SensorService.git
git push -u origin main
```

If it already exists, clone it instead and review/merge this source; never
force-push or replace existing history.

## Build and publish

On Windows x64 with Rust MSVC, Visual Studio Build Tools, Inno Setup 6.3+/7:
```powershell
.\installer\Build-Installer.ps1
```

The build script derives the service installer version from Cargo.toml and
emits the executable and its .sha256 file under installer/output. The optional
driver is not included by default. Use -IncludePawnIO only after reviewing
the official pinned driver and redistribution terms.

Test a fresh install, a same-owner upgrade, rollback, configuration retention,
uninstall, both Intel and AMD if possible, and telemetry for all three
consumers. The existing standalone installer refuses to take over a service
owned by the full EmojiPad setup or an unrecognised installation. Keep that
safeguard: do not install two copies or forcibly change the Windows service
registration. Cross-owner transfer is a separate migration task.

After testing and committing the exact source, tag it:
```powershell
git status --short
git tag -a sensor-v0.3.9 -m "Shared Sensor Service 0.3.9"
git push origin sensor-v0.3.9
```
GitHub Actions builds/tests the tagged source on Windows and creates an
unsigned artifact. Download/test that exact artifact before publishing it.
Create a GitHub release for sensor-v0.3.9 with the installer .exe and .sha256
as assets, or use GitHub CLI (if installed and authenticated) to create a draft:
```powershell
gh release create sensor-v0.3.9 --draft --title "PC Stats Sensor Service 0.3.9" installer/output/PC-Stats-SensorService-Setup-0.3.9-win-x64.exe installer/output/PC-Stats-SensorService-Setup-0.3.9-win-x64.exe.sha256
```
Review and publish only validated files. Do not move or overwrite a released
tag; use a new version to fix problems.

## Future changes

Update sensor-service/Cargo.toml, refresh Cargo.lock with cargo generate-lockfile,
run tests and the installer build, commit and push, then make a new
sensor-vX.Y.Z tag. The installation helper and service name remain unchanged.
Update only sensor-service.version in consumer builds when intentionally
selecting a new tested tag. PC Stats Display and Mini IPMI link to the shared
standalone release and need no per-version source-copy or firmware rebuild.

This initial migration is source consolidation, not an unattended installed
service takeover or a signed binary release. Windows build and upgrade tests
are required before distributing installers.
