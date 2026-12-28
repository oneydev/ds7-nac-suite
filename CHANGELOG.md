# Changelog

All notable changes to the **DS 7 Crossback — NAC Wave 4 Enhancement Suite (by ONEY)** are documented here.

## [2.1] — Unreleased

### Added
- **Update USB step in wizard Step 1 (Windows and macOS).** Cars on 44.06, 42.x or any version other than 44.07.33.32 are first updated to `44.07.33.32_NAC-r0`. The wizard checks the chosen USB drive (external, FAT32, enough free space), fills the UIN from the `instkey_` file, downloads and checks the firmware, extracts it to the USB root and writes the license into `license/`. **Only Download License** saves the `.key` to the Desktop.

### Fixed
- **Android Auto no longer runs under the slanted DS 7 screen frame.** Until now only CarPlay was narrowed to `1760×720 @ x=80`; Android Auto still used all 1920 px, so icons and buttons at both sides were cut off. It now uses the same area (`widthMargin=160` plus one more instruction in `conn_AndroidAutoProjection.out`). Installing over an older version applies it; a `cfg` you edited yourself is kept. Checked on copies of files from a real unit, not yet on a car.

### Changed
- **The NAC restarts by itself after a successful install.** The installer (wizard and shell script) sends the reboot after the post-install backup, then checks that the unit's SSH port really went down. If it did not restart, the message asks you to hold the car's phone button for 10 seconds. The wizard no longer freezes if the connection hangs while the unit shuts down.
- The wizard's **Reboot** button now checks the restart the same way, instead of reporting "sent" without verification.
- The install confirmation dialog says the car screen restarts by itself.
- **Factory Reset now asks what to remove.** It reads the installed modules (`durum.sh --kod`, read-only) and offers **Remove Selected** or **Remove All**.
- The guides now explain how to turn on the cluster view with music on the left and the map on the right (the car's own **Personal** view).
- After a successful removal (Factory Reset or **Uninstall Selected**) the NAC restarts by itself; the "reboot now?" question is gone. A failed removal never reboots.

## [2.0.7] — 2026-12-28

### Fixed (on the vehicle)
- **Selecting only the volume bar failed.** The shared framework it needs was not installed.
- **`kaldir.sh --only=` with an empty or unknown name** no longer falls through to another action; it stops with an error. Failed steps are now listed and the script no longer reports success.
- Removing the cluster map while keeping cluster media left the media bridge without its library.
- Removing fullscreen or fast touch now also removes pinch-to-zoom, which depends on them.
- The phone-button and pinch scripts refuse to touch a file they do not recognise.
- Files are written to a temporary name first, and `/` is set back to read-only even when a script stops early.
- The fullscreen check used checksums from the old 1920 px patch.

### Fixed (Windows and macOS wizards)
- Health check, uninstall and reboot now find the vehicle and verify the login first, and report failures instead of success.
- Uninstall does not start if the upload failed.
- Files are sent with `tar` over SSH, because the NAC has no `scp` program and older SSH clients need one.
- A backup is accepted only if it contains the seven files needed for a restore.
- An `esptool` older than 4.9 is replaced; it does not know the reset that ESP32-S3 boards need.

### Fixed (Windows only)
- The older OpenSSH on some Windows 10 PCs (8.1) rejected the login option the wizard used.
- After a successful reboot command the wizard could report a failure, because Windows OpenSSH returns `-1` when the connection drops.
- With the Technical Log open, the bottom buttons were off screen on 768 px high displays.

### Fixed (macOS only)
- **Step 2 wrote the ESP32 boot record to the wrong address** (`0x19000` instead of `0xf000`). New boards worked anyway, but a board that had been used before could keep its old boot selection. Windows was not affected.
- Step 2 now restarts the board with `watchdog_reset`, as Windows does.
- The Technical Log stopped updating after 600 lines.
- The Terminal scripts stop when the upload fails and no longer ask for an SSH password.

### Changed
- Street, city and mileage details are blurred in the photos.
- The guides name `44.06.44.22` without `r0`, because the `r0` download is the one to avoid.

### Tested
- Install and uninstall scripts: run on a PC against a copy of real `44.07.33.32` vehicle files; all 66 checked factory files were identical after removal.
- Mac wizard and Terminal scripts: run on virtual Macs (macOS 15 and 26 on Apple silicon, macOS 15 on Intel) against a simulated NAC. No real ESP32 or car was connected.
- Windows wizards: main buttons and failure cases run on Windows 11 against a simulated NAC, including failed uploads, dropped connections and incomplete backups. With OpenSSH 8.1 only the login was tested.
- ESP32 write commands: run on an emulated ESP32-S3 with `esptool` 5.7.0. Not completed with 4.x.

## [2.0.6] — 2026-12-27

### Fixed
- **Step 1 pointed to a firmware file the car can reject.** The `44.06.44.22_NAC-r0` download fails with "version not compatible with hardware" because its signature does not match the file. Both wizards, the guides and the PDF now use the re-signed `44.07.33.32_NAC-r0` (`MJBSU_…001315031692686757.tar`) and its own license key.
- The guides wrongly said never to use `44.06.44.22_NAC-r1`; it is `r0` that should be avoided.
- The PDF guide showed pictures under the wrong captions.

## [2.0.5] — 2026-12-25

### Fixed (macOS only)
- **Step 2 could not install `esptool` with Homebrew's Python** ("externally-managed-environment"). It now gets its own folder (`~/.ds7-nac-esptool`).
- `mac_backup_multimedia.command` and `mac_install.command` could reject a valid backup because macOS `gzip -t` is stricter; the archive is now checked by reading it to the end.
- `mac_status.command` and `mac_uninstall.command` now search the same IP range as the installer (192.168.4.2–15).
- The wizard keeps the Mac awake while it is open.

### Tested
- Both wizards and all Mac scripts were run on GitHub's virtual Macs (macOS 15 and 26 on Apple silicon, macOS 15 on Intel) against a simulated NAC. No real ESP32 or car was connected.

## [2.0.4] — 2026-12-25

### Added
- **`19` Smooth cluster map.** The CarPlay cluster map is decoded on the NAC's video chip. It installs together with `06`, only when the car's files match the tested `44.07.33.32` versions, and falls back to the original decoder on any problem. Tested on one parked DS 7 with a wireless dongle: decoder load 20–26 % → 6–8 % of one core, no damaged pictures. Not yet tested on the road. Skip it with `--no-smooth`, remove it with `sh nac/kaldir.sh --only=smooth`. Source: PierreBebawy, nac_unchained#77 (PolyForm Noncommercial 1.0.0).

### Fixed
- `mac_install.command`: answering "yes" to the reboot question did not restart the NAC. The wizards were not affected.

### Removed
- **`22` Standby clock.** It installed without errors but never appeared on screen on a real car. If you installed it with an older version, a full uninstall or `sh nac/kaldir.sh --only=standby` still removes it.
- The release zip no longer contains the ESP32 presets for other head units (Wave 1, AIO), a 5.7 MB GIF and GitHub-only files. The repository still has them.

## [2.0.3] — 2026-12-25

### Added
- **Mandatory backups.** Both wizards and `mac_install.command` now find the car's IP, verify a real SSH login, save a **clean** backup, install, then save a **modded** backup to the Desktop. If the clean backup fails or is incomplete, installation does not start.
- `START-HERE.md`: short guide from an untouched car to a finished install.

### Changed
- One shared read-only script (`nac/yedek.sh`) replaces three separate backup implementations. Backups are dated and never overwrite each other. Keys are now excluded as well.
- Step 3 of the wizards accepts only a successful SSH login; a ping reply is no longer enough.

## [2.0.2] — 2026-12-25

### Removed
- **Turkey FM radio station logos (`23`)** were removed from the installer, both wizards and the docs. Factory radio logos are untouched.

If you installed them with v2.0.1, uninstall them with v2.0.1 first (`sh nac/kaldir.sh --only=radio`); this version no longer contains their uninstaller.

## [2.0.1] — 2026-12-25

### Fixed
- **`44.06.44.22` / `44.02.16.52`: installation stopped at module `03`.** The checksums of the `1760 px` CarPlay patch did not match the bytes it writes on these firmwares, so CarPlay stayed stock and the installer aborted before `05`, `06`, `07` and `10`. Checked offline with files laid out like `44.06`; not yet confirmed on a real `44.06` car. `44.07.33.32` was not affected.
- **`23` TR radio logos could not be installed:** `PI_Code_List.csv` is now looked up in `radio/stationLogos/`. The same path is fixed in uninstall and in all three multimedia backup tools.
- **Installing only extra modules (e.g. `--only=radio`) failed with "unsupported firmware"** when Pinch-to-Zoom was already installed.

## [2.0.0] — 2026-12-24

### Added
- **Windows WPF 4-Step Visual Wizard (`DS7-Setup-Wizard.exe`)** and **macOS Zero-Dependency Visual Web Wizard (`mac_wizard.command` + `wizard/mac_wizard.py`)** with feature parity.
- **Live Automatic ESP32-S3 USB Port Detection:** Polls every 1.5s, hides Bluetooth COM ports, prioritizes Espressif (`VID_303A`), CP210x, CH340/CH9102, and FTDI USB-Serial bridges.
- **Parallel Automatic NAC IP Discovery:** Scans `192.168.4.2–15` over TCP port 22 (`SSH-` banner) in ~1 second, excluding the host's own IP.
- **Interactive Hover Module Summaries:** Hovering any of the 11 modules in Step 4 displays a live description banner and tooltip.
- **One-Click Read-Only Full Multimedia Backup:** Built into both Windows and macOS wizards (plus standalone `mac_backup_multimedia.command`), saving `DS7-Multimedia-Backup.zip` to Desktop without touching vehicle files or personal data.
- **One-Click Read-Only Health Check (`nac/durum.sh`):** Audits firmware version, mount states (`ro`), installed modules, and binary integrity.
- **DS 7 v2 Smoked-Glass & Diamond Volume Bar (`21`):** Non-destructive `mount --bind` QML overlay with 140 ms smooth animation and source label (`44.07.33.32`).
- **DS 7 B.R.M. Night Standby Clock (`22`):** Non-destructive `mount --bind` *Clous de Paris* analog + digital clock for Dark mode with automatic watchdog rollback (`44.07.33.32`).
- **Built-in `44.06.44.22_NAC-r0` UIN License Downloader** in Step 1 for upgrading `42.x` units.
- **Selective Install & Selective Uninstall** (`--only=...`) alongside 100% Factory Restore.

### Changed
- Unified core (`03`, `05 v4`, `06 v14` + `344×344` DS 7 diamond cluster + turn-by-turn bridge, `07 v2.1`, `10 v2`, optional `01_AA_AutoStart`) and extra modules (`02`, `04` DS 7 `1760×720` pinch-to-zoom, `21`, `22`, optional `23` TR radio logos) under a single clean installer (`nac/kur.sh`) that automatically adapts to `44.07.33.32_NAC-r0` vs `44.06.44.22_NAC-r0`.

### Removed
- Removed Siri/Navigation volume-boost hack (`01_fix_carplay_sound`) and all rear-view camera mods (`08-rear-camera`, `Better Camera`) to keep OEM camera and audio behavior 100% stock and reliable.
