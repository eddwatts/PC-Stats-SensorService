# Third-party components and licensing

This service-only package derives its installer layout and service-management logic from the user's MIT-licensed EmojiPad project, and shares the v0.3.10 Rust telemetry service. The project software licence does not replace third-party licence obligations.

- **Official PawnIO Modules 0.2.11**: two unchanged, optional driver-dependent binary modules shipped in `sensor-service/modules`. Their upstream source is https://github.com/namazso/PawnIO.Modules/tree/0.2.11 under **LGPL 2.1 or later** (included as `installer/LGPL-2.1.txt`). Verified SHA256 values:
  - `AMDFamily17.bin`: `DAE74615761B78BDF064DFB3E136252DDCC6FC727D88F14738D0E5800D427A91`
  - `IntelMSR.bin`: `D6ED85D65AB17A22F813EF98207D6D537155EE2DED5976A21CB48413C9B92E5F`
- **PawnIO 2.2.0 official signed driver installer**: included by default at **build time** (opt out with `-NoPawnIO`) and an unchecked optional task at **interactive installation time**, only when no existing driver registration or DLL is detected. Retrieved unchanged from https://github.com/namazso/PawnIO.Setup/releases/tag/2.2.0 and SHA256-verified against `1F519A22E47187F70A1379A48CA604981C4FCF694F4E65B734AAA74A9FBA3032`. No installer is bundled in this source ZIP. Do not use developer/unrestricted driver builds.
- **Rust service 0.3.8**: no external crates declared by `Cargo.toml`, compiled against platform-provided Windows APIs and vendor GPU/CPU interfaces.
- **Inno Setup**: external installer compiler; not included in this repository.

If you distribute a binary installer, confirm the compiled binary's source, bundled notices, checksum, vendor signature status, and relevant redistributable-component licences before publishing it. The standalone installer never removes an existing shared PawnIO driver during uninstall.
