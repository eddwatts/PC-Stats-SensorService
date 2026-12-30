# Service-only installer (Inno Setup)

This installer reuses the verified architecture of EmojiPad 0.11.9: build/test Rust, stage its service/config/checksum-pinned modules, install with Inno Setup, use **A/B slots** for safe upgrades, and restore the previous service registration on failed upgrades.

**No GUI, tray, Studio or firmware updater is installed.** Inno `AppId` and installation folder are distinct from EmojiPad's full suite, but the Windows service is called **`PCStatsSensorService`**. The USB HID and named-pipe protocols remain EmojiPad-compatible.

## Build on Windows 10/11 x64

Install Rust 1.85+ MSVC (`x86_64-pc-windows-msvc`), the corresponding Visual Studio C++ Build Tools and Inno Setup 6.3+ or 7. From the repository root run:

```powershell
.\installer\Build-Installer.ps1
```

Optional: add `-IncludePawnIO` to download/package the official **unchanged** PawnIO 2.2.0 installer for a **user-selected optional** setup task (hash verified). Or supply your local verified installer via `-PawnIOInstaller C:\path\PawnIO_setup.exe`. Without it, core telemetry still works but CPU temperature may be unavailable.

The build script refuses to package any missing/bad executable or driver module, and verifies the expected source package version. Compilation generates `output/PC-Stats-SensorService-Setup-0.3.10-win-x64.exe` and its SHA-256 file. Cargo.toml sets the version. Existing canonical services are never downgraded.

## Upgrade and coexistence

- **Existing EmojiPad full suite / legacy standalone:** preflight recognises only supported protected Rust installation paths and LocalSystem registrations. Explicit interactive consent (or /MIGRATELEGACY for unattended use) is required. The installer copies the legacy configuration into an inactive canonical slot, disables and stops the old provider, starts/verifies the new one, and removes only the old registration after success. A failed handoff restores the old path/start mode/running state where possible. Old executable/config/logs remain. Unknown paths, custom accounts, both registered providers, or active maintenance are refused; see MIGRATION.md.
- **Standalone PC Stats installation:** service runs as LocalSystem and installs to `Program Files\PC Stats Sensor Service\ServiceSlots\A` or `B`; upgrades stage to the inactive slot first and roll back on failure.
- Uninstall only deletes the registration owned by this installer. It does not remove a shared PawnIO driver, alter EmojiPad installations or wipe saved service configuration/logs.
- Service normally has `emojipad=true` and `mini_ipmi=true` to support both hardware consumers; the display can be used without Mini IPMI.

Do not distribute an installer binary unless it has been compiled and tested on Windows, includes the official licence notices, and is signed if required by your release policy. See [`THIRD_PARTY.md`](THIRD_PARTY.md).

## PC display name

Setup offers a friendly display name, prefilled with the Windows computer name or the previously configured name. Blank uses the Windows name automatically; spaces become hyphens. The name is shared across USB HID and Wi-Fi multicast. An unchanged name preserves configuration. Silent setup retains it unless /DISPLAYNAME=Gaming-PC or /USEWINDOWSNAME is explicitly supplied. A newer shared service is never downgraded by the EmojiPad installer; use the newer service installer to change its name.

## Build on GitHub Actions

The workflow `.github/workflows/build-sensor-service.yml` has a manual **Run workflow** action and also runs on `sensor-v*` tags. It uses a GitHub-hosted Windows runner to build the service from source and compile the Inno Setup `.exe`, then uploads it as a downloadable **Actions artifact**. It does **not** upload to GitHub Releases automatically or sign the binary.

For an optional PawnIO-installation checkbox, build locally with `-IncludePawnIO` after checking the pinned official installer and third-party licensing; the default CI build intentionally does not bundle a driver installer.
