<div align="center">

![DS 7 Crossback NAC Suite](docs/banner.jpg)

**English** · [Türkçe](https://github.com/oneydev/ds7-nac-suite/blob/main/README.tr.md)

Mods for the **DS 7 Crossback (2018+)** with the Continental **NAC Wave 4** head unit, installed from Windows or macOS.

[![Download v2.1](https://img.shields.io/badge/Download-v2.1%20%28Windows%20%2B%20macOS%29-9E7636?style=for-the-badge)](https://github.com/oneydev/ds7-nac-suite/releases/download/v2.1/DS7-NAC-Suite-v2.1-EN.zip)
[![Start here](https://img.shields.io/badge/Start%20here-161B26?style=for-the-badge)](START-HERE.md)
[![Full guide](https://img.shields.io/badge/Full%20guide-161B26?style=for-the-badge)](GUIDE.md)

[![Firmware](https://img.shields.io/badge/Firmware-44.07.33.32-15803D?style=flat-square)](#compatibility)
[![Platforms](https://img.shields.io/badge/Wizard-Windows%20%7C%20macOS-2563EB?style=flat-square)](#install)
[![License](https://img.shields.io/badge/License-MIT-6B7280?style=flat-square)](LICENSE)

Developed in Türkiye 🇹🇷 by **ONEY**

</div>

---

## Install

You need a DS 7 Crossback on firmware **`44.07.33.32`**, a Windows PC or a Mac, and an **ESP32-S3** board (16 MB flash).

1. **[Download DS7-NAC-Suite-v2.1-EN.zip](https://github.com/oneydev/ds7-nac-suite/releases/download/v2.1/DS7-NAC-Suite-v2.1-EN.zip)** and extract it. The same file is for Windows and macOS. A [Turkish version](https://github.com/oneydev/ds7-nac-suite/releases/download/v2.1/DS7-NAC-Suite-v2.1-TR.zip) is also available.
2. Open the wizard:
   - **Windows:** double-click `DS7-Setup-Wizard.exe`
   - **macOS:** double-click `mac_wizard.command`. If macOS blocks it, use **System Settings → Privacy & Security → Open Anyway**.
3. Follow the four steps. The wizard saves a backup to your Desktop before and after the installation, and the car screen restarts by itself at the end.

First time? Read [START-HERE.md](START-HERE.md). Older versions and checksums are on the [Releases](https://github.com/oneydev/ds7-nac-suite/releases) page.

> [!IMPORTANT]
> The Android Auto picture fix in v2.1 has been confirmed on one DS 7 Crossback (photos below). Selective Factory Reset and the update USB step were only tested with a simulated NAC and copies of real vehicle files, not on a car yet. See the [release notes](https://github.com/oneydev/ds7-nac-suite/releases/tag/v2.1).

## On the car

| CarPlay map | CarPlay music |
| :---: | :---: |
| ![CarPlay map](docs/photos/carplay-12inch-fullscreen-map.jpg) | ![CarPlay music](docs/photos/carplay-12inch-fullscreen-music.jpg) |
| **Cluster: full map** | **Cluster: music and map** |
| ![Full map in the cluster](docs/photos/cluster-fullscreen-map.jpg) | ![Music and map in the cluster](docs/photos/cluster-diamond-media-nav.jpg) |
| **Android Auto map** | **Android Auto music** |
| ![Android Auto map](docs/photos/android-auto-fullscreen-map.jpg) | ![Android Auto music](docs/photos/android-auto-music.jpg) |
| **Cluster map with Android Auto** | **Cluster: music and map with Android Auto** |
| ![Android Auto map in the cluster](docs/photos/android-auto-cluster-map.jpg) | ![Android Auto music and map in the cluster](docs/photos/android-auto-cluster-media-nav.jpg) |
| **Volume bar** | |
| ![Volume bar](docs/photos/volume-bar-real-car.jpg) | |

<sub>The Android Auto photos were taken with v2.1 on a user's DS 7.</sub>

## Features

Every module is optional and can be removed later. Pinch-to-zoom needs the first two modules.

| Module | What it does |
|---|---|
| **Fullscreen CarPlay and Android Auto** | Fills the 12" screen at `1760×720`, inside the slanted DS 7 frame |
| **Smooth UI and fast touch** | 49 Hz display, less touch delay, map dragging in CarPlay |
| **Cluster map and directions** | Phone map in the digital cluster, with turn arrows, distance and arrival time |
| **Cluster music** | Track, artist and album art on the left of the cluster |
| **Volume bar** | Slim smoked-glass bar with a champagne frame |
| **Pinch-to-zoom** | Two-finger zoom on CarPlay maps |
| **Phone button** | Opens the CarPlay Dashboard |
| **Debloat** | Turns off 5 background logging services |
| **Android Auto auto-start** | Starts Android Auto when the phone is connected by USB |

The rear-view camera and factory audio are not touched. On matching units the cluster map is decoded by the video chip; this part has only been tested on a parked car.

To show music on the left and the map on the right, use the car's **Personal** cluster view, explained in the [guide](GUIDE.md#6-troubleshooting).

## Compatibility

On the car screen, open **Settings → System Settings → System Configuration → View**.

| Firmware | What to do |
|---|---|
| **`44.07.33.32`** | Install directly |
| **`44.06`, `42.x` or any other version** | Update first. **Prepare Update USB** in Step 1 downloads the firmware and license to a FAT32 USB drive. [Update guide (PDF)](docs/NAC-44.07.33.32-Update-Guide.pdf) |

## Setup wizard

| 1. Check the firmware | 2. Prepare the ESP32-S3 |
| :---: | :---: |
| ![Step 1](docs/photos/wizard-step1.png) | ![Step 2](docs/photos/wizard-step2.png) |
| **3. Connect to the car** | **4. Choose and install** |
| ![Step 3](docs/photos/wizard-step3.png) | ![Step 4](docs/photos/wizard-step4.png) |

<sub>macOS wizard with sample data. The Windows wizard has the same steps.</sub>

## Backup and removal

- **Backup first.** If the backup before installation fails, nothing is installed. Contacts, locations, passwords and keys are not collected.
- **Checked patches.** Files are verified with checksums before and after patching, and the originals are kept on the unit.
- **Factory Reset.** Lists the installed modules and removes the ones you choose, or all of them.
- **Health Check.** Shows the state of the unit without changing anything.

<details>
<summary><b>Repository structure</b></summary>

```text
ds7-nac-suite/
├── DS7-Setup-Wizard.exe           # Windows WPF 4-step visual wizard
├── mac_wizard.command             # macOS 4-step visual wizard launcher
├── mac_install.command            # macOS CLI installer
├── mac_status.command             # macOS read-only health check
├── START-HERE.md                  # Short guide from an untouched car
├── mac_backup_multimedia.command  # macOS read-only full multimedia backup
├── mac_uninstall.command          # macOS factory restore
├── wizard/
│   ├── DS7SetupWizard.cs          # Windows WPF wizard source (C# / .NET Framework 4.x)
│   └── mac_wizard.py              # macOS visual web wizard (Python 3 stdlib)
├── nac/
│   ├── kur.sh                     # Unified installer 
│   ├── kaldir.sh                  # Selective & full factory restorer
│   ├── durum.sh                   # Read-only health check script
│   ├── yedek.sh                   # Read-only backup script
│   ├── cekirdek/                  # Core modules (01, 03, 05, 06, 07, 10)
│   ├── ds7-ozel/                  # DS 7 cluster map, turn-by-turn & media bridge
│   ├── moduller/                  # Extra modules (02, 04, 19, 21)
│   └── lib/                       # Shared shell helpers
├── open-my-nac/                   # ESP32-S3 SSH enabler firmware & prebuilt bins
├── docs/
│   ├── NAC-44.07.33.32-Update-Guide.pdf
│   └── photos/                    # Photos and wizard screenshots
├── GUIDE.md                       # Complete installation & troubleshooting guide
├── CHANGELOG.md                   # Release history
└── LICENSE                        # MIT License + third-party attributions
```

</details>

## Credits

- Developed by **ONEY** (`oneydev`, DS Türkiye Community).
- Built on the open-source PSA NAC community projects `open-my-nac` and `nac_unchained`. The video-chip map decoder is by PierreBebawy ([nac_unchained#77](https://github.com/Omelnyk55/nac_unchained/issues/77), PolyForm Noncommercial 1.0.0). See [LICENSE](LICENSE) for all licenses.
- See [CHANGELOG.md](CHANGELOG.md) for the version history.

> [!CAUTION]
> This is an independent community project, not affiliated with Stellantis, PSA, DS Automobiles or Continental. Modifying vehicle software is at your own risk. Keep both backups.
