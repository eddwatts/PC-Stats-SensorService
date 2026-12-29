# Release from a single canonical repository

This replaces the earlier v0.3.9 repository source. Extract this folder over
the existing **clean** PC-Stats-SensorService Git checkout; retain .git and
existing history/tags. Do not use git init or force-push again. Old-only
sensor-service/README_PROBE_V02.md and README_UPSTREAM.md are historical;
remove/retain as archival docs after reviewing. The source test in tests/
replaces the v0.3.9-specific test.

On Windows x64, with Rust MSVC and Inno Setup 6.3+/7:
```powershell
git status
.\installer\Build-Installer.ps1
```
Test the installer per installer/MIGRATION.md on a spare/test machine before
publishing. The output is installer/output/PC-Stats-SensorService-Setup-0.3.10-win-x64.exe
and its .sha256 file. Do not commit built output, service.conf from a running
installation, logs, private key material or other individual machine data.

After tests:
```powershell
git add -A
git diff --cached --stat
git commit -m "Shared PC Stats Sensor Service 0.3.10 and legacy migration"
git push
git tag -a sensor-v0.3.10 -m "Shared PC Stats Sensor Service 0.3.10"
git push origin sensor-v0.3.10
```
If sensor-v0.3.10 already exists on this canonical repo, do NOT move it:
use a new patch version and update consumers instead. Preserve sensor-v0.3.9.
The tag builds/tests the Windows installer in GitHub Actions and uploads an
unsigned artifact, not a published release. Test the exact artifact, then
create and publish the GitHub Release with the executable and checksum.

Consumers pin sensor-service.version to 0.3.10. The full EmojiPad build
resolves this tag (or a clean local checkout at it), builds the canonical
standalone installer and bundles it. The display wrapper delegates the same
standalone build. No Rust source copies are needed in consumer repositories.
