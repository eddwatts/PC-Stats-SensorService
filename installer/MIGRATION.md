# Explicit legacy service replacement (v0.3.10)

This installer supports the recognised legacy Rust EmojiPadSensorService
under protected Program Files: prior PC Stats Sensor Service A/B slots,
EmojiPad Rust A/B slots and EmojiPadRustSensorService developer folder with
a known Rust executable. Unknown, .NET/custom paths, custom accounts,
dependent services, services in transition, and simultaneous registrations
are refused. Do not bypass the check; supply the exact service details
for a separate migration plan.

1. Close all EmojiPad apps, firmware flashers, console sensor processes and
   other installers. Ensure the PC Mini IPMI controller is safe while host
   telemetry is temporarily unavailable.
2. Run the new standalone installer or the full EmojiPad setup. Approve the
   legacy migration prompt. Silent installs require explicit /MIGRATELEGACY.
3. The manager stages a version-checked executable and verifies module hashes
   in an inactive canonical slot. It copies the old service.conf byte-for-byte
   if present (including cpu_mode), leaves original binaries/logs/config alone,
   and leaves the legacy Mini IPMI registry keys intact.
4. It writes a private service-switch-*.json receipt in the canonical setup
   directory. It disables, then stops and verifies the old provider before
   creating the new service. It starts the new provider before switching it
   to automatic startup. Only then does it delete the old stopped registration.
5. If startup fails, it stops/removes the new registration, restores the old
   startup mode/delayed state and restarts it only if it had been running.
   A rollback failure leaves the old disabled rather than permit two providers.
   If legacy registration deletion fails after verification, the old provider
   remains disabled; inspect the receipt and resolve cleanup deliberately.

The receipt describes configuration source, previous SCM path/start/running
state and new path. It is not a full SCM/security backup. The manager preserves
the previous registration until new startup succeeds, but cannot promise an
automatic rollback after abrupt power loss or successful legacy deletion.
Custom service recovery settings are not copied to the new name. Keep old
files and avoid uninstalling old packages until the handoff is validated.

Check the result:
```powershell
Get-CimInstance Win32_Service |
    Where-Object { $_.Name -in @('PCStatsSensorService','EmojiPadSensorService') } |
    Select-Object Name,State,StartMode,PathName
```
Expected: only PCStatsSensorService, Running, Auto. If both registrations exist,
do not start the old one. Inspect service-switch-*.json in
Program Files/PC Stats Sensor Service/setup and the setup log. If old deletion
was marked pending, close Services MMC/other handles and reboot safely; check
again. Do not manually delete anything until the running replacement and
receipt agree. Unknown or changed registrations need manual review.

## Validation before public release
- Fresh install, same-version repair, upgrade, rejection of newer installed
  version, rejection of unknown/dual registration.
- Migration from running and stopped legacy service (both recognised parent
  and standalone paths), verify config hash and Mini IPMI enrolment retained,
  log path, no competing processes; test on a VM/spare PC first.
- Test interrupted/failed new startup with recoverable VM snapshots: verify
  old startup mode/running state restored and never run both providers.
- Test full EmojiPad setup, display telemetry and Mini IPMI host temperatures;
  uninstall EmojiPad and confirm shared service still running. Uninstall
  standalone deliberately only when no other product needs it.
- Test reboot, USB re-enrolment/reconnect and driver-free/PawnIO operation.
- A newer canonical running version is kept by full EmojiPad setup; standalone
  downgrade is refused. Firmware is unchanged.

The source-only portable checks are not proof of working Windows SCM
transactions. Native Rust, PowerShell/Inno compilation and actual Windows
install/rollback tests are mandatory before publishing a binary.
