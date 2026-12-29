# PC Stats Sensor Service — shared Windows telemetry service

Version **0.3.9**, based on the shared 0.3.8 standalone service source.
New defaults: one-second telemetry, Below Normal CPU priority and EcoQoS.
No firmware, USB ID, service name or protocol changes.
This is the canonical source for EmojiPad,
[PC Stats Display](https://github.com/eddwatts/PC-Stats-Display) and
[PC Mini IPMI](https://github.com/eddwatts/PC-Mini-IPMI). All use one existing
Windows service named `EmojiPadSensorService`. Do not copy the Rust source into
consumer repositories. This source checkout does not contain a precompiled installer.

Build on Windows 10/11 x64 with Rust MSVC, Visual Studio C++ Build Tools,
Inno Setup 6.3+ or 7, and PowerShell:

```powershell
.\installer\Build-Installer.ps1
```

Expected output: `installer/output/PC-Stats-SensorService-Setup-0.3.9-win-x64.exe`.

This uses the existing **EmojiPadSensorService** Windows service name. If a
full EmojiPad installation manages that service, do not attempt to install
another copy; the installer preflight is designed to reject takeover.

See [the service README](sensor-service/README.md) for configuration,
upgrade notes and an Intel/AMD measurement command.

This source has not been compiled into an installer in the preparation
environment. Test installation, upgrade, restart, rollback, and uninstall
before distributing a binary to other people. Optional PawnIO driver support
is opt-in; third-party binaries retain their own licences.


## Shared development workflow

Use a single local checkout named `PC-Stats-SensorService` alongside your other
projects. Publish a tested version with a tag such as `sensor-v0.3.9`.
The EmojiPad installer builds the service from that pinned tag (or an explicit
clean local checkout at the same tag). PC Stats Display and PC Mini IPMI users
download the standalone installer from this repository's Releases.

The installer build derives its version from Cargo.toml. Update the package
version in Cargo.toml and regenerate Cargo.lock before a new tag. 
The GitHub workflow builds/tests on Windows and uploads the installer plus
SHA-256 to Actions artifacts. It does not automatically publish; test the
installer on Windows and create/publish the release manually.

See [RELEASING.md](RELEASING.md) for the initial GitHub setup and release process.
The existing installer ownership and rollback safeguards are unchanged.
Installing the standalone package over an EmojiPad-managed service is refused.
