# Start here — from an untouched car (DS 7 Crossback, 44.07.33.32)

> Installation is done on 44.07.33.32 only. If you see an error, stop, do not retry repeatedly, and send the text on the screen.

## 1. At home
1. Extract the zip to a folder. Do not run anything from inside the zip.
2. On the car screen open **Settings → System Settings → System Configuration → View**. The version must be `44.07.33.32`. Otherwise (44.06, 42.x, etc.) do not install; under "My version is older" click **Prepare Update USB** in the wizard to update the car to 44.07.33.32 first.
3. Plug an **ESP32-S3 (16 MB)** board into your computer.
4. Windows: `DS7-Setup-Wizard.exe`, Mac: `mac_wizard.command`. Prepare the board in **Step 2** (needs internet). Skip this if it was already prepared.

**On a Mac, do this at home while you have internet:**
- If a "Not Opened" window appears, click **Done**, **not Move to Trash**. Then open **System Settings → Privacy & Security → Open Anyway**.
- If macOS asks for the command line developer tools, click **Install**, then open the file again when it finishes.
- Keep the MacBook's lid open during the whole installation.

## 2. Connecting in the car
1. Outdoors, start the engine, shift to **P**, and keep the engine running until you are done.
2. Unplug the CarPlay dongle and phone, and open the radio screen.
3. Plug the ESP32 into the car's CarPlay USB port and wait 10 seconds.
4. In the **car screen's** Wi-Fi settings join `OPEN-MY-NAC` (password `openmynac`).
5. The board's light blinks orange, then turns **solid green** when ready.
6. Join the same Wi-Fi on **your computer**. Losing internet is normal.

## 3. Installation
1. Wizard **Step 3**: find the vehicle. It must report a successful SSH login.
2. **Step 4**: keep the preselected modules and click **Install Selected Modules**. For Android, click **Include Android** first.
3. The wizard saves a clean backup, installs, and saves a modded backup. Without the clean backup, installation does not start. Keep the computer awake.
4. When it reports success, the car screen restarts by itself. If it does not, hold the car's phone button for 10 seconds.
5. When the screen is back, unplug the board, connect your phone or dongle, and try CarPlay.

## 4. Keep these files
- `DS7-Backup-1-CLEAN-….tar.gz`
- `DS7-Backup-2-MODDED-….tar.gz`

Do not post them publicly. To report a problem, open an Issue with the full **Technical Log**. To go back, connect the same way and click **Factory Reset**: remove only the modules you pick, or all of them. The car screen then restarts by itself.
