# DS 7 Crossback — NAC Wave 4 Enhancement Suite  by ONEY

[![Author](https://img.shields.io/badge/Author-ONEY-9E7636?style=flat-square)](https://github.com/oneydev/ds7-nac-suite)
[![Made in Türkiye](https://img.shields.io/badge/Made%20in-T%C3%BCrkiye%20%F0%9F%87%B9%F0%9F%87%B7-E30A17?style=flat-square)](https://github.com/oneydev/ds7-nac-suite)
[![Vehicle](https://img.shields.io/badge/Vehicle-DS%207%20Crossback%20(2018%2B)-161B26?style=flat-square)](https://github.com/oneydev/ds7-nac-suite)
[![Head Unit](https://img.shields.io/badge/Head%20Unit-Continental%20NAC%20Wave%204-161B26?style=flat-square)](#firmware-compatibility)
[![Firmware](https://img.shields.io/badge/Firmware-44.07.33.32-15803D?style=flat-square)](#firmware-compatibility)
[![Platforms](https://img.shields.io/badge/Wizard-Windows%20%26%20macOS-2563EB?style=flat-square)](#quick-start)
[![License](https://img.shields.io/badge/License-MIT-6B7280?style=flat-square)](LICENSE)

A clean, vehicle-verified, reversible enhancement suite for **2018+ DS 7 Crossback (Continental NAC Wave 4)** vehicles — **developed & tested in Türkiye 🇹🇷 by ONEY** for the global DS 7 community. Complete with zero-dependency **Windows** and **macOS** 4-step visual setup wizards, automatic ESP32-S3 USB detection, automatic NAC IP discovery, one-click read-only health checks, full multimedia backup, and 100% factory restore.

![DS 7 NAC Suite v2.0 Showcase](docs/showcase.png)

### Real Vehicle Photos (2018 DS 7 Crossback — Live Installed by ONEY)

| 12" True Fullscreen CarPlay Map + Live Cluster | Diamond Cluster: Live Album Art + Map & Turn-by-Turn |
| :---: | :---: |
| ![12-inch Fullscreen CarPlay Map](docs/photos/carplay-12inch-fullscreen-map.jpg) | ![Diamond Cluster Media and Map](docs/photos/cluster-diamond-media-nav.jpg) |
| **Fullscreen Cluster Navigation + ETA** | **12" Fullscreen CarPlay Music + Live Cluster** |
| ![Fullscreen Cluster Navigation](docs/photos/cluster-fullscreen-map.jpg) | ![12-inch Fullscreen CarPlay Music](docs/photos/carplay-12inch-fullscreen-music.jpg) |

**DS 7 v2 Volume Bar Over CarPlay (live on the car)**

![DS 7 volume bar over fullscreen CarPlay](docs/photos/volume-bar-real-car.jpg)

**Android Auto on another DS 7 Crossback (installed with a version before v2.1)**

| Fullscreen map | Map + music |
| :---: | :---: |
| ![Android Auto fullscreen map](docs/photos/android-auto-fullscreen-map.jpg) | ![Android Auto map and music](docs/photos/android-auto-map-music.jpg) |

![Android Auto map on the cluster](docs/photos/android-auto-cluster-map.jpg)

*These photos were taken before v2.1. The icons cut off at the left and right edges are what the v2.1 Android Auto fix addresses; that fix has not been tried on a car yet. Place names and mileage are blurred.*

---

## Key Features

### Core Features (`44.07.33.32_NAC-r0`)
| Module | Description |
|---|---|
| **True 12" Fullscreen CarPlay & Android Auto (`03`)** | Expands CarPlay & Android Auto to native DS 7 **`1760×720 @ x=80`** without overlapping the side HVAC touch panels. |
| **49 Hz Smooth UI & Zero-Latency Touch (`05`)** | Raises display refresh to 49 Hz, eliminates touch drag delay, enables 60 FPS Android Auto, and unlocks smooth CarPlay map panning (`CARPLAY_MAP_DRAG=1`). |
| **Diamond Cluster Map & Turn-by-Turn (`06` + DS 7 Bridge)** | Projects Apple Maps / Google Maps centered inside the DS 7 digital diamond cluster (**`344×344`**, 15 FPS + lag guard) with wireless-dongle turn arrows, lane/exit cues, distance, and ETA. |
| **Smooth Cluster Map on the Video Chip (`19`, comes with `06`)** | Decodes the CarPlay cluster map on the NAC's video chip instead of the processor. On one parked DS 7 the decoder's load fell from 20–26 % to 6–8 % of one core; not yet tested on the road. Installed only on `44.07.33.32` units with the tested files, and falls back to the original decoder on any problem. |
| **Left Cluster Media & Live Album Art (`10` + DS 7 Bridge)** | Displays live track/artist/album info and dynamically refreshing album artwork in the left cluster; removes the DS 7 `5535/5535` media lock. |
| **System Debloat (`07`)** | Disables 5 redundant background telemetry/logging daemons (`DLT_LEVELS=0`) for a cooler, snappier head unit. |

### Extra Features (`44.07.33.32_NAC-r0`)
| Module | Description |
|---|---|
| **CarPlay Pinch-to-Zoom (`04`)** | Two-finger pinch-to-zoom inside CarPlay maps, specifically ported to DS 7's **`1760×720`** canvas with zero coordinate drift. |
| **Physical Phone Button → CarPlay Dashboard (`02`)** | Maps the steering-wheel / console Phone button directly to the Apple CarPlay Dashboard. |
| **DS 7 v2 Smoked-Glass & Diamond Volume Bar (`21`)** | Ultra-slim smoked glass body, brushed champagne-gold frame, 140 ms smooth animation, and audio source label. **Non-destructive (`mount --bind`) — never alters stock QML on disk.** |

### Optional Modules
* **Android Auto Auto-Start & Cluster Metadata (`aa`):** Auto-launches Android Auto on USB connect and enables cluster media metadata.

> **Intentionally Excluded:** Rear-view camera mods and Siri/Navigation volume-boost hacks are **not** included in v2.0. Your vehicle's factory camera feed and OEM audio calibration remain 100% untouched.

---

## Firmware Compatibility

Check your current NAC version in the car: **Settings → System Settings → System Configuration → View**.

| NAC Firmware Version | Status | What Gets Installed |
|---|---|---|
| **`44.07.33.32_NAC-r0`** | **Fully Supported** | All **Core + Extra** features (full suite) |
| **`44.06.44.22`, `42.x` and older** | **Update first** | Update to **`44.07.33.32_NAC-r0`** using **Prepare Update USB** in Step 1 of either wizard (firmware + license on a FAT32 USB) |

---

## Visual Setup Wizards (Windows & macOS)

Both wizards share the exact same 4-step workflow and smart hardware automation:

1. **Firmware Check & Update USB:** Verifies compatibility and prepares a `44.07.33.32_NAC-r0` update USB (firmware + UIN `.key` license) for units on other versions.
2. **Automatic ESP32-S3 Flasher:** Continuously scans USB ports every 1.5s, filters out Bluetooth COM ports, prioritizes Espressif (`VID_303A`) / CP210x / CH340 / CH9102 / FTDI chips, and flashes `open-my-nac` in one click.
3. **Automatic NAC IP Discovery:** Parallel TCP port 22 (`SSH-` banner) scanner checks `192.168.4.2–15` in ~1 second (excluding your computer's own IP) and auto-fills the vehicle's IP.
4. **Selective Install, Health Check & Full Backup:**
   * Hover over any module to read its live description.
   * **Health Check:** 100% read-only system audit (`nac/durum.sh`).
   * **Backup Multimedia:** 100% read-only full system/QML/`/etc` backup saved to your Desktop as `DS7-Backup-….tar.gz` (never collects contacts, GPS history, passwords or keys). **Taken automatically before and after every installation**; without the first backup, installation does not start.
   * **Selective Uninstall / 100% Factory Restore:** Revert individual modules or restore the entire head unit to factory state.

| Step 1 — Firmware Check & Update USB | Step 2 — Prepare the ESP32-S3 Board |
| :---: | :---: |
| ![Setup Wizard Step 1](docs/photos/wizard-step1.png) | ![Setup Wizard Step 2](docs/photos/wizard-step2.png) |
| **Step 3 — Find the Vehicle & Verify SSH Login** | **Step 4 — Selective Install, Finished with Both Backups Saved** |
| ![Setup Wizard Step 3](docs/photos/wizard-step3.png) | ![Setup Wizard Step 4](docs/photos/wizard-step4.png) |

*Screenshots: macOS wizard connected to a simulated NAC. The Windows wizard has the same steps.*

---

## Quick Start

Download the latest release ZIP from the **[Releases](https://github.com/oneydev/ds7-nac-suite/releases)** page and extract it.

### Windows
1. Double-click **`DS7-Setup-Wizard.exe`**.
2. Follow the 4 on-screen steps: **Firmware Check → Prepare ESP32-S3 → Connect to `OPEN-MY-NAC` Wi-Fi → Install**.

### macOS
* **Visual Wizard (Recommended):** Double-click **`mac_wizard.command`** to launch the 4-step browser UI (uses built-in Python 3 stdlib — zero pip installs required for the UI).
* **Terminal Shortcuts:**
  * `mac_install.command` — Interactive CLI installer
  * `mac_status.command` — Read-only health check
  * `mac_backup_multimedia.command` — Read-only full multimedia backup to Desktop
  * `mac_uninstall.command` — 100% factory restore

> **macOS Gatekeeper Tip:** On first launch of a `.command` file, if macOS shows an unidentified developer warning, go to **System Settings → Privacy & Security → Open Anyway** (or right-click → **Open**).

For complete step-by-step instructions, USB firmware upgrade details, and troubleshooting, read **[GUIDE.md](GUIDE.md)** or the illustrated **[44.07.33.32_NAC-r0 Update Guide (PDF)](docs/NAC-44.07.33.32-Update-Guide.pdf)**.

---

## Safety & Architecture Guarantees

* **SHA-256 Verification:** Every binary patch verifies pre- and post-write SHA-256 checksums and stores untouched originals permanently in `/Data/mnt-wt/ds7_ekstra_backup/`.
* **Non-Destructive UI Overlays:** The Volume Bar (`21`) uses a `mount --bind` overlay with a boot watchdog — the stock QML file on flash is never overwritten, and any anomaly automatically reverts to factory QML.
* **Read-Only Remount:** At the end of every operation, `/` and `/mnt/mmc_ovip` are remounted read-only (`ro`) and synced cleanly.
* **100% Reversible:** One click in either wizard (or `sh /tmp/ds7v2/nac/kaldir.sh`) restores the head unit to factory condition.

---

## Repository Structure

```text
ds7-nac-suite/
├── DS7-Setup-Wizard.exe           # Windows WPF 4-step visual wizard
├── mac_wizard.command             # macOS 4-step visual wizard launcher
├── mac_install.command            # macOS CLI installer
├── mac_status.command             # macOS read-only health check
├── START-HERE.md                 # Short guide from an untouched car
├── mac_backup_multimedia.command  # macOS read-only full multimedia backup
├── mac_uninstall.command          # macOS factory restore
├── wizard/
│   ├── DS7SetupWizard.cs          # Windows WPF wizard source (C# / .NET Framework 4.x)
│   └── mac_wizard.py              # macOS visual web wizard (Python 3 stdlib)
├── nac/
│   ├── kur.sh                     # Unified installer (44.07 & 44.06 aware)
│   ├── kaldir.sh                  # Selective & full factory restorer
│   ├── durum.sh                   # Read-only health check script
│   ├── yedek.sh                   # Read-only backup script
│   ├── cekirdek/                  # Core modules (01, 03, 05, 06, 07, 10)
│   ├── ds7-ozel/                  # DS 7 cluster map, turn-by-turn & media bridge
│   ├── moduller/                  # Extra modules (02, 04, 19, 21)
│   └── lib/                       # Shared shell helpers
├── open-my-nac/                   # ESP32-S3 SSH enabler firmware & prebuilt bins
├── docs/
│   └── showcase.png               # Suite visual preview
├── GUIDE.md                       # Complete installation & troubleshooting guide
├── CHANGELOG.md                   # Release history
└── LICENSE                        # MIT License + third-party attributions
```

---

## Credits & Disclaimer

* **Developed, curated & vehicle-verified in Türkiye 🇹🇷 by ONEY** (`oneydev` · DS Türkiye Community).
* Built upon the open-source PSA NAC Wave 4 community ecosystem (`open-my-nac`, `nac_unchained`; the video-chip decoder in `19` is by PierreBebawy, [nac_unchained#77](https://github.com/Omelnyk55/nac_unchained/issues/77), PolyForm Noncommercial 1.0.0) and tailored specifically for **DS 7 Crossback** hardware geometry (`1760×720` display, `344×344` CIROCCO diamond cluster, DS HMI theme).
* **Disclaimer:** This is an independent community project not affiliated with Stellantis, PSA, DS Automobiles, or Continental. Use at your own discretion — always keep a factory backup before modifying vehicle software.
