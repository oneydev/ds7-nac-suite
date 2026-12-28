# DS 7 Crossback — Complete Installation & Troubleshooting Guide (v2.1)

> **By ONEY — Made in Türkiye 🇹🇷** (`oneydev/ds7-nac-suite`)

This guide walks you through every step: verifying or upgrading your NAC Wave 4 firmware, flashing an ESP32-S3 board once, connecting over `OPEN-MY-NAC` Wi-Fi, installing or reverting individual modules, and taking a read-only full multimedia backup.

---

## 1. Prerequisites

* **Vehicle:** 2018+ DS 7 Crossback with Continental **NAC Wave 4** head unit.
* **Firmware:** **`44.07.33.32_NAC-r0`** (all Core + Extra features). Any other version (44.06, 42.x) must be updated to it first (Step 1). The `nac/kur.sh` script still accepts 44.06, but it is no longer the recommended path.
* **Hardware (one-time SSH enabler):** An **ESP32-S3** development board with **16 MB flash** + a **data-capable** USB cable (charge-only cables will not be detected).
* **Computer:** Windows 10/11 (`.NET Framework 4.x` + OpenSSH built-in; Python 3 only needed for Step 2 ESP32 flashing) or macOS (Python 3 + OpenSSH built-in).

---

## 2. Step 1 — Check Firmware (and Update Older Versions to `44.07.33.32_NAC-r0`)

In your DS 7: **Settings → System Settings → System Configuration → View**.

* If you see **`44.07.33.32_NAC-r0`**, skip directly to [Step 2](#3-step-2--prepare-the-esp32-s3-board-one-time).
* If you see anything else (`44.06.44.22`, `42.x` such as `42.03.31.32_NAC-r0`), the installer will not touch any files. Update the car to **`44.07.33.32_NAC-r0`** first with the wizard's update USB:

### Update USB (`44.07.33.32_NAC-r0`)
1. **Plug an empty FAT32 USB drive (16–32 GB)** into the car. Go to **System Configuration → View** and export the information to the USB. Then plug the USB into your computer. If the drive is not FAT32, format it yourself as FAT32 (MBR) in Disk Utility (macOS) or Disk Management (Windows); this erases the drive.
2. In **Step 1** of the wizard, click **Prepare Update USB** and select the USB drive. The UIN fills in automatically from the `instkey_<20-CHAR-UIN>` file on the USB root; otherwise type it in.
3. Click **Prepare USB**. The wizard downloads the firmware (about 6.3 GB; it resumes if interrupted), gets your license, extracts the firmware to the USB root, writes the license into `license/`, and checks every file's size. Existing files on the USB are not deleted. The layout afterwards:
   ```text
   USB_ROOT/
   ├── SWL/
   ├── UpdateInfo.xml
   └── license/
       └── license_<UIN>_001315031692686757.key
   ```
   * The firmware file must be `MJBSU_ovip-int-firmware-version_001315031692686757.tar`. The `PSA_ovip-int-firmware-version_44-07-33-32_…` copy has the same size, but its signature does not match the file and the car can reject it with "version not compatible with hardware".
   * The key works only for that car and that firmware version. To get only the `.key` file, use **Download License Only**; it saves to your Desktop.
   * Two community members reported a successful update with this file (2026-12-28). That is their report, not our test.
4. **Install in the car:**
   * Engine running, gear **P**, Start/Stop off, phone and dongle unplugged.
   * Plug in the USB, confirm, and wait **25–45 minutes**. Do not switch off the car or unplug the USB.
   * Afterwards the version must read **`44.07.33.32_NAC-r0`**. Return to the wizard and click **Start Setup**. The update erases the navigation map.

---

## 3. Step 2 — Prepare the ESP32-S3 Board (One-Time)

1. Open **`DS7-Setup-Wizard.exe`** (Windows) or **`mac_wizard.command`** (macOS) and proceed to **Step 2**.
2. Plug your 16 MB ESP32-S3 board into your computer with a **data-capable USB cable**.
3. The wizard **automatically scans USB ports every 1.5 seconds**, hides Bluetooth COM ports, and selects your ESP32-S3 as soon as it is plugged in (green status banner).
4. Click **Flash ESP32-S3 Board** (the wizard automatically uses `esptool` to flash `open-my-nac/prebuilt/*.bin`).

> **Stuck on `Connecting...`?** Hold the **BOOT** button on the ESP32-S3, press and release **RESET** once, release **BOOT**, then click **Flash ESP32-S3 Board** again.

---

## 4. Step 3 — Connect to the Vehicle (`OPEN-MY-NAC`)

1. Shift the car into **P**, switch the infotainment screen to **Radio**, and unplug any wireless CarPlay dongle.
2. Plug the prepared **ESP32-S3** into the car's **CarPlay USB port** and turn the ignition on (wait ~10 seconds).
3. On the **car's screen**, go to Wi-Fi settings and connect to **`OPEN-MY-NAC`** (password: **`openmynac`**). Wait until the ESP32 LED turns **solid green** (SSH is now active).
4. Connect your **Windows PC or Mac** to the same **`OPEN-MY-NAC`** (`openmynac`) Wi-Fi network.
5. In **Step 3** of the wizard, click **Auto-Find & Verify Vehicle**.
   * The wizard scans `192.168.4.2–15` in parallel (~1 second) over SSH port 22, automatically discovers your car's IP even if DHCP assigned a different address, updates the IP box, and unlocks **Step 4**.

---

## 5. Step 4 — Install, Health Check, Backup & Factory Restore

### Selective Installation
* Hover over any of the **9 modules** to read a live summary of what it does and which firmware versions it supports.
* Use the quick presets (**iPhone Recommended**, **Include Android**, **Clear**) or toggle individual checkboxes.
* **Mandatory backups:** the wizard finds the car's IP, logs in over SSH and saves `DS7-Backup-1-CLEAN-….tar.gz` to your Desktop. If this backup fails, installation does not start. After installation it saves `DS7-Backup-2-MODDED-….tar.gz`. Keep both files.
* Click **Install Selected Modules** (~1–2 minutes).
* When complete, the car screen restarts by itself. Once it is back, unplug the ESP32-S3 and connect your phone or wireless CarPlay dongle. If it does not restart, hold the car's phone button for 10 seconds.

### One-Click Read-Only Health Check
* Click **Health Check** in the top bar (or Step 4) at any time to inspect firmware version, active mounts, installed modules, and SHA-256 verification status without modifying a single byte.

### One-Click Read-Only Full Multimedia Backup
* Click **Backup Multimedia** in the top bar of either wizard (or run `mac_backup_multimedia.command` on macOS).
* In about 1–2 minutes it saves **`DS7-Backup-….tar.gz`** to your Desktop: system report, the libraries and programs the modules touch, UI QML/JS/INI files, factory radio logos, `/etc` and installed add-ons.
* **100% read-only** — modifies nothing on the car and never extracts contacts, locations, passwords or keys.

### Selective Uninstall & 100% Factory Restore
* **Remove specific modules:** Check only the modules you want to revert in Step 4 and click **Uninstall Selected**.
* **Factory Reset:** The **Factory Reset** button in the top bar lists the modules installed on the car; choose **Remove Selected** or **Remove All**. `mac_uninstall.command` removes everything.
* After a successful removal the wizard restarts the car screen by itself; if it does not restart, hold the phone button for 10 seconds.

---

## 6. Troubleshooting

| Symptom | Cause & Fix |
|---|---|
| Cluster does not show **music on the left and the map on the right** | This is the car's own **Personal** view and is set once: on the touch screen open **Settings → OPTIONS → Instrument panel personalisation**, choose **Media** on the left and **Navigation** on the right, and confirm. Leave the right side on **Default** (empty) for music only. Then pick **Personal** with the thumbwheel on the left of the steering wheel, with the phone connected and its map open. |
| Android Auto always shows **music next to the map** | The phone picks the layout from the screen width. v2.1 narrows the picture to 1760 px, so music may now open on its own (not yet tried on a car). If not, turn off **Show quick controls for apps** in the phone's Android Auto settings. |
| ESP32-S3 not detected in Step 2 | You are likely using a charge-only USB cable or the wrong USB-C port on the board (boards with two USB-C ports have one marked `USB`/`OTG` and one `UART`). Try a data cable and the other port. |
| `Vehicle not found` in Step 3 | Confirm both the **car** and your **computer** are connected to `OPEN-MY-NAC` (`openmynac`), and that the ESP32 LED is solid green. Check `http://192.168.4.1` in your browser to see connected clients. |
| macOS says `"mac_wizard.command" cannot be opened` | Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**. |
| Cluster map stutters or shows coloured blocks | Run `sh nac/kaldir.sh --only=smooth` on the NAC and reboot; the map goes back to the original decoder. |
| Standby clock from an older version | It was removed in v2.0.4 because it never appeared on a real car. If you installed it, remove it with `sh nac/kaldir.sh --only=standby`. |
| `42.x` firmware rejected by installer | By design: the mods require `44.07.33.32_NAC-r0`. Update the car using Step 1 (Update USB) first. |
| "Version not compatible with hardware" during the firmware update | Check that the firmware file name starts with `MJBSU_` and that the `.key` file matches your UIN and UpdateID `001315031692686757`. |
| Want to double-check everything after install | Run **Health Check** (`nac/durum.sh`) — it verifies mounts (`ro`), active daemons, and binary hashes in read-only mode. |
