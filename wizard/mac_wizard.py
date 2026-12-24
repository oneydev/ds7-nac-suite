#!/usr/bin/env python3
"""
DS 7 Crossback — macOS Visual Setup Wizard v2.0 (Zero Dependencies)
Uses only the Python 3 standard library and opens a clean 4-step DS 7 web UI in your browser.
Full feature parity with the Windows Setup Wizard (DS7-Setup-Wizard.exe):
  1) Firmware Version Check + 44.06.44.22_NAC-r0 Update Guide / Firmware & UIN License Downloader
  2) ESP32-S3 USB Port Auto-Scanner & Flashing (esptool)
  3) OPEN-MY-NAC Automatic IP Discovery & Connection Test
  4) Selective Install, One-Click Health Check, Selective/Full Factory Reset & Reboot
"""
import glob
import json
import os
import queue
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
import webbrowser
import zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PKG_ROOT = Path(__file__).resolve().parent.parent
SSH_OPTS = [
    "-o", "HostKeyAlgorithms=+ssh-rsa",
    "-o", "PubkeyAcceptedAlgorithms=+ssh-rsa",
    "-o", "StrictHostKeyChecking=accept-new",
    "-o", "ConnectTimeout=6",
]

STATE_LOCK = threading.Lock()
JOB = {
    "busy": False,
    "status": "Ready — Follow the steps in order.",
    "logs": [],
    "last_ok": None,
    "last_action": "",
}


def append_log(line: str):
    ts = time.strftime("%H:%M:%S")
    with STATE_LOCK:
        JOB["logs"].append(f"[{ts}] {line}")
        if len(JOB["logs"]) > 600:
            JOB["logs"] = JOB["logs"][-600:]


def set_job(busy=None, status=None, last_ok=None, last_action=None):
    with STATE_LOCK:
        if busy is not None:
            JOB["busy"] = busy
        if status is not None:
            JOB["status"] = status
        if last_ok is not None:
            JOB["last_ok"] = last_ok
        if last_action is not None:
            JOB["last_action"] = last_action


def run_stream(cmd, cwd=None, env=None, stdin_bytes=None) -> int:
    append_log("> " + " ".join(cmd if isinstance(cmd, list) else [cmd]))
    try:
        proc = subprocess.Popen(
            cmd,
            cwd=str(cwd or PKG_ROOT),
            env=env,
            stdin=subprocess.PIPE if stdin_bytes is not None else subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=False,
        )
        if stdin_bytes is not None:
            try:
                proc.stdin.write(stdin_bytes)
                proc.stdin.close()
            except Exception:
                pass
        for raw in iter(proc.stdout.readline, b""):
            txt = raw.decode("utf-8", errors="replace").rstrip("\r\n")
            if txt:
                append_log(txt)
        proc.wait()
        return proc.returncode
    except Exception as exc:
        append_log(f"[ERROR] {exc}")
        return -1


def list_serial_ports():
    pats = ["/dev/cu.usbmodem*", "/dev/cu.wchusbserial*", "/dev/cu.SLAB*", "/dev/cu.usbserial*"]
    found = []
    for p in pats:
        for item in sorted(glob.glob(p)):
            if "bluetooth" in item.lower():
                continue
            if item not in found:
                found.append(item)
    return found


def _probe_ssh_banner(ip: str, timeout: float = 1.1) -> bool:
    try:
        with socket.create_connection((ip, 22), timeout=timeout) as sock:
            sock.settimeout(timeout)
            banner = sock.recv(16)
            return banner.startswith(b"SSH-")
    except Exception:
        return False


def probe_nac_ip(preferred: str = ""):
    candidates = []
    if preferred:
        candidates.append(preferred.strip())
    for i in range(2, 16):
        ip = f"192.168.4.{i}"
        if ip not in candidates:
            candidates.append(ip)

    # Exclude our own local IP on the OPEN-MY-NAC subnet
    local_ips = set()
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("192.168.4.1", 80))
        local_ips.add(s.getsockname()[0])
        s.close()
    except Exception:
        pass
    candidates = [ip for ip in candidates if ip not in local_ips]

    # Parallel TCP port 22 (SSH banner) scan (~1 sec)
    hits = {}
    threads = []
    def worker(target):
        hits[target] = _probe_ssh_banner(target, 1.1)
    for ip in candidates:
        t = threading.Thread(target=worker, args=(ip,), daemon=True)
        t.start()
        threads.append(t)
    for t in threads:
        t.join(timeout=1.5)

    for ip in candidates:
        if hits.get(ip):
            return ip
    return None


def push_nac_folder(ip: str) -> bool:
    append_log(f"Transferring package files to vehicle ({ip})...")
    env = os.environ.copy()
    env["COPYFILE_DISABLE"] = "1"
    tar_cmd = ["tar", "-czf", "-", "-C", str(PKG_ROOT), "nac"]
    ssh_cmd = [
        "ssh", *SSH_OPTS, f"root@{ip}",
        "rm -rf /tmp/ds7v2 && mkdir -p /tmp/ds7v2 && tar -xzf - -C /tmp/ds7v2",
    ]
    try:
        p1 = subprocess.Popen(tar_cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
        p2 = subprocess.Popen(ssh_cmd, stdin=p1.stdout, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        p1.stdout.close()
        out, _ = p2.communicate(timeout=90)
        p1.wait(timeout=10)
        if out:
            for ln in out.decode("utf-8", errors="replace").splitlines():
                if ln.strip():
                    append_log(ln)
        return p1.returncode == 0 and p2.returncode == 0
    except Exception as exc:
        append_log(f"[ERROR] File transfer failed: {exc}")
        return False


def start_bg(action_name: str, fn):
    with STATE_LOCK:
        if JOB["busy"]:
            return False
        JOB["busy"] = True
        JOB["last_ok"] = None
        JOB["last_action"] = action_name

    def runner():
        try:
            ok = fn()
            set_job(busy=False, last_ok=bool(ok))
        except Exception as exc:
            append_log(f"[ERROR] {exc}")
            set_job(busy=False, status=f"Error: {exc}", last_ok=False)

    threading.Thread(target=runner, daemon=True).start()
    return True


def do_flash_esp(port: str) -> bool:
    set_job(status=f"Flashing ESP32-S3 ({port})...")
    pre = PKG_ROOT / "open-my-nac" / "prebuilt"
    req = ["bootloader.bin", "partition-table.bin", "ota_data_initial.bin", "open-my-nac.bin"]
    for f in req:
        if not (pre / f).is_file():
            append_log(f"[ERROR] Missing file: {pre / f}")
            set_job(status="Missing files in open-my-nac/prebuilt.")
            return False

    esptool_cmd = None
    if shutil.which("esptool.py"):
        esptool_cmd = ["esptool.py"]
    elif shutil.which("esptool"):
        esptool_cmd = ["esptool"]
    else:
        chk = subprocess.run([sys.executable, "-m", "esptool", "version"], capture_output=True)
        if chk.returncode == 0:
            esptool_cmd = [sys.executable, "-m", "esptool"]

    if not esptool_cmd:
        append_log("esptool is not installed — installing automatically for current user...")
        rc = run_stream([sys.executable, "-m", "pip", "install", "--user", "esptool"])
        if rc == 0:
            esptool_cmd = [sys.executable, "-m", "esptool"]
        else:
            append_log("[ERROR] Failed to install esptool. Run in Terminal: pip3 install esptool")
            set_job(status="esptool is not installed (see Technical Log).")
            return False

    cmd = [
        *esptool_cmd,
        "--chip", "esp32s3",
        "--port", port,
        "--baud", "460800",
        "--before", "default_reset",
        "--after", "hard_reset",
        "write_flash", "-z",
        "--flash_mode", "dio",
        "--flash_freq", "80m",
        "--flash_size", "detect",
        "0x0", str(pre / "bootloader.bin"),
        "0x8000", str(pre / "partition-table.bin"),
        "0x19000", str(pre / "ota_data_initial.bin"),
        "0x20000", str(pre / "open-my-nac.bin"),
    ]
    rc = run_stream(cmd)
    if rc == 0:
        set_job(status="ESP32-S3 flashed successfully! You can now plug it into the vehicle.")
        return True
    set_job(status="ESP32 flash failed. Check the BOOT+RESET instructions and retry.")
    return False


def do_full_backup(ip: str) -> bool:
    set_job(status=f"Backing up multimedia system ({ip})...")
    work = Path(tempfile.mkdtemp(prefix="ds7_backup_"))
    out_dir = work / "DS7-Multimedia-Backup"
    crit_dir = out_dir / "02_critical_files"
    crit_dir.mkdir(parents=True, exist_ok=True)
    try:
        def ssh_to_file(script: str, dst: Path) -> int:
            with open(dst, "wb") as f:
                p = subprocess.run(
                    ["ssh", *SSH_OPTS, f"root@{ip}", "sh -s"],
                    input=script.encode("utf-8"),
                    stdout=f,
                    stderr=subprocess.PIPE,
                )
            if p.stderr:
                for ln in p.stderr.decode("utf-8", errors="replace").splitlines():
                    if ln.strip():
                        append_log(ln)
            return p.returncode

        append_log("[1/5] Collecting system status and MD5/SHA-256 checksums...")
        sh1 = (
            "echo '=== OS-RELEASE ==='; cat /etc/os-release 2>/dev/null || true; "
            "echo '=== MOUNTS ==='; mount 2>/dev/null || true; "
            "echo '=== DF ==='; df -h / /opt /Data/mnt-wt /mnt/mmc_ovip 2>/dev/null || true; "
            "echo '=== MD5SUM ==='; "
            "for f in /usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 /usr/bin/conn_DigitalIPodOut "
            "/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 /usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0 "
            "/usr/lib/cinemo/libNmeCarPlay.so "
            "/mnt/mmc_ovip/media/datastore/ui/HMIApplications/Audio/qml/AudioHMILib/AUDIO_0008SkinLogic.qml "
            "/mnt/mmc_ovip/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StandByPanel/HMI_StandByPanel_DS.qml; "
            "do [ -f \"$f\" ] && md5sum \"$f\" || echo \"MISSING: $f\"; done; "
            "echo '=== SHA256SUM ==='; "
            "for f in /usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 /usr/bin/conn_DigitalIPodOut "
            "/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 /usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0; "
            "do [ -f \"$f\" ] && /usr/bin/sha256sum \"$f\" || echo \"MISSING: $f\"; done\n"
        )
        if ssh_to_file(sh1, out_dir / "01_system_status_and_hashes.txt") != 0:
            set_job(status=f"Could not connect to vehicle ({ip}). Check your OPEN-MY-NAC Wi-Fi connection.")
            return False

        set_job(status="Multimedia backup (2/5) — Copying 6 critical binaries & QML files...")
        append_log("[2/5] Copying 6 critical files...")
        crit_files = [
            "/usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0",
            "/usr/bin/conn_DigitalIPodOut",
            "/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0",
            "/usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0",
            "/mnt/mmc_ovip/media/datastore/ui/HMIApplications/Audio/qml/AudioHMILib/AUDIO_0008SkinLogic.qml",
            "/mnt/mmc_ovip/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StandByPanel/HMI_StandByPanel_DS.qml",
        ]
        run_stream(["scp", *SSH_OPTS, *[f"root@{ip}:{f}" for f in crit_files], str(crit_dir)])

        set_job(status="Multimedia backup (3/5) — Archiving QML UI files and TUR radio logos...")
        append_log("[3/5] Archiving all UI QML/JS/INI files and TUR radio logos (~2 MB)...")
        sh3 = (
            "{ find /mnt/mmc_ovip/media/datastore/ui -type f \\( -name '*.qml' -o -name '*.js' -o -name '*.ini' -o -name '*.json' \\) 2>/dev/null; "
            "echo /mnt/mmc_ovip/media/datastore/radio/PI_Code_List.csv; "
            "find /mnt/mmc_ovip/media/datastore/radio/stationLogos/TUR -type f 2>/dev/null; } | tar -czf - -T - 2>/dev/null\n"
        )
        ssh_to_file(sh3, out_dir / "03_mmc_qml_and_radio_tur.tar.gz")

        set_job(status="Multimedia backup (4/5) — Archiving /etc and critical libraries (~25s)...")
        append_log("[4/5] Archiving /etc and critical libraries (~13 MB, 20–30s)...")
        sh4 = (
            "{ find /etc -type f ! -name 'shadow*' ! -name 'wpa_supplicant*' 2>/dev/null; "
            "find /usr/share/ovip /usr/lib/ovip/Conn /usr/lib/ovip/Audio /usr/lib/ovip/Radio /usr/lib/ovip/Media /usr/lib/ovip/Vehicle /usr/lib/ovip/AAuto /usr/lib/ovip/Android -type f 2>/dev/null; "
            "for f in /usr/lib/cinemo/libNmeCarPlay.so /usr/bin/conn_DigitalIPodOut /usr/bin/conn_AndroidAutoProjection.out /usr/bin/ExportController /usr/bin/ExportProtocol /usr/lib/libiap.so; do [ -f \"$f\" ] && echo \"$f\"; done; "
            "} | tar -czf - -T - 2>/dev/null || true\n"
        )
        ssh_to_file(sh4, out_dir / "04_etc_and_critical_libs.tar.gz")

        set_job(status="Multimedia backup (5/5) — Saving file tree and creating ZIP...")
        append_log("[5/5] Collecting file tree listing and saving ZIP to Desktop...")
        ssh_to_file("find /bin /etc /lib /sbin /usr -maxdepth 4 2>/dev/null | sort\n", out_dir / "05_rootfs_file_list.txt")

        out_zip = Path.home() / "Desktop" / "DS7-Multimedia-Backup.zip"
        if out_zip.exists():
            out_zip.unlink()
        with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
            for p in sorted(out_dir.rglob("*")):
                if p.is_file():
                    zf.write(p, f"DS7-Multimedia-Backup/{p.relative_to(out_dir).as_posix()}")

        mb = out_zip.stat().st_size / (1024 * 1024)
        append_log(f"[DONE] Backup saved to Desktop: {out_zip} ({mb:.2f} MB)")
        set_job(status=f"Multimedia backup ready: DS7-Multimedia-Backup.zip on Desktop ({mb:.1f} MB)")
        try:
            subprocess.Popen(["open", "-R", str(out_zip)])
        except Exception:
            pass
        return True
    finally:
        shutil.rmtree(work, ignore_errors=True)


def do_health(ip: str) -> bool:
    set_job(status=f"Running vehicle health check ({ip})...")
    durum = PKG_ROOT / "nac" / "durum.sh"
    if not durum.is_file():
        append_log("[ERROR] nac/durum.sh not found.")
        set_job(status="nac/durum.sh not found.")
        return False
    rc = run_stream(["ssh", *SSH_OPTS, f"root@{ip}", "sh -s"], stdin_bytes=durum.read_bytes())
    if rc == 0:
        set_job(status="Health check completed (read-only).")
        return True
    set_job(status=f"Could not connect to vehicle ({ip}). Check your OPEN-MY-NAC Wi-Fi connection.")
    return False


def do_install(ip: str, mods: list, backup: bool) -> bool:
    if not mods:
        set_job(status="Select at least one module to install.")
        return False
    if backup:
        set_job(status="1/3 — Backing up original factory files...")
        bdir = PKG_ROOT / "ds7-nac-backup"
        bdir.mkdir(exist_ok=True)
        files = [
            "/usr/bin/ExportController",
            "/usr/bin/ExportProtocol",
            "/usr/lib/libiap.so",
            "/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0",
            "/usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0",
            "/usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0",
            "/usr/bin/conn_DigitalIPodOut",
        ]
        rc = run_stream(["scp", *SSH_OPTS, *[f"root@{ip}:{f}" for f in files], str(bdir)])
        if rc != 0:
            set_job(status=f"Could not connect to vehicle ({ip}) during backup.")
            return False

    set_job(status="2/3 — Uploading package files to vehicle...")
    if not push_nac_folder(ip):
        set_job(status="File transfer failed.")
        return False

    set_job(status="3/3 — Installing selected modules (1–2 minutes)...")
    only_arg = ",".join(mods)
    phone_arg = "--phone=both" if "aa" in mods else "--phone=iphone"
    rc = run_stream([
        "ssh", *SSH_OPTS, f"root@{ip}",
        f"sh /tmp/ds7v2/nac/kur.sh {phone_arg} --only={only_arg} --no-reboot",
    ])
    if rc == 0:
        set_job(status="Installation completed successfully! Click 'Reboot Vehicle' to apply.")
        return True
    set_job(status="An error occurred during installation (see Technical Log).")
    return False


def do_uninstall(ip: str, mods: list, full: bool) -> bool:
    set_job(status="Uploading uninstall scripts to vehicle...")
    if not push_nac_folder(ip):
        set_job(status="File transfer failed.")
        return False
    arg = "" if full else f"--only={','.join(mods)}"
    set_job(status="Restoring factory settings...")
    rc = run_stream([
        "ssh", *SSH_OPTS, f"root@{ip}",
        f"sh /tmp/ds7v2/nac/kaldir.sh {arg} --no-reboot",
    ])
    if rc == 0:
        set_job(status="Factory restore completed! Reboot the vehicle to apply changes.")
        return True
    set_job(status="An error occurred during uninstall (see Technical Log).")
    return False


def do_reboot(ip: str) -> bool:
    set_job(status="Rebooting NAC head unit...")
    run_stream([
        "ssh", *SSH_OPTS, f"root@{ip}",
        "sync; export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/run/dbus/system_bus_socket; /sbin/reboot",
    ])
    set_job(status="Reboot command sent! You can unplug the ESP32 board once the screen restarts.")
    return True


HTML_PAGE = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>DS 7 Crossback — Setup Wizard v2.0 (by ONEY)</title>
<style>
  :root{
    --bg:#F6F4EF;--card:#FFFFFF;--border:#E6E1D6;--gold:#9E7636;--gold-h:#856129;
    --gold-bg:#FBF8F1;--ink:#161B26;--muted:#525B6C;--green:#15803D;--red:#B91C1C;
  }
  *{box-sizing:border-box;margin:0;padding:0}
  body{font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI",sans-serif;background:var(--bg);color:var(--ink);min-height:100vh;display:flex;flex-direction:column}
  header{background:#fff;border-bottom:1px solid var(--border);padding:14px 26px;display:flex;align-items:center;justify-content:space-between;gap:14px}
  .brand{display:flex;align-items:center;gap:14px}
  .brand h1{font-size:17px;font-weight:700;letter-spacing:-0.01em}
  .brand p{font-size:12px;color:var(--muted);margin-top:2px}
  .top-actions{display:flex;gap:8px;flex-wrap:wrap}
  .stepper{background:#FAF8F4;border-bottom:1px solid var(--border);padding:12px 26px;display:grid;grid-template-columns:repeat(4,1fr);gap:8px}
  .step-btn{display:flex;align-items:center;justify-content:center;gap:8px;cursor:pointer;padding:6px 10px;border-radius:10px;transition:.15s}
  .step-btn:hover{background:#F0ECE3}
  .dot{width:26px;height:26px;border-radius:13px;background:#EBE7DE;color:#78808E;font-weight:700;font-size:12px;display:grid;place-items:center}
  .step-btn.active .dot{background:var(--gold);color:#fff}
  .step-btn.done .dot{background:#229A52;color:#fff}
  .step-btn span{font-size:13px;color:var(--muted);font-weight:500}
  .step-btn.active span{color:var(--ink);font-weight:700}
  main{flex:1;max-width:940px;width:100%;margin:22px auto;padding:0 20px}
  .card{background:var(--card);border:1px solid var(--border);border-radius:16px;padding:26px 28px;box-shadow:0 4px 18px rgba(22,27,38,.04)}
  .card h2{font-size:19px;font-weight:700;margin-bottom:6px}
  .lead{font-size:13.5px;color:var(--muted);margin-bottom:18px;line-height:1.5}
  .grid2{display:grid;grid-template-columns:1fr 1fr;gap:16px}
  .grid3{display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin-bottom:18px}
  .box{border-radius:12px;padding:18px;border:1.2px solid var(--border);background:#FAF8F4}
  .box.green{background:#F0FDF4;border-color:#BBF7D0}
  .box.green h3{color:#166534}.box.green p{color:#15803D}
  .box.amber{background:var(--gold-bg);border-color:#E3D4B7}
  .box h3{font-size:14.5px;font-weight:700;margin-bottom:7px}
  .box p{font-size:12.5px;color:var(--muted);line-height:1.5}
  .row{display:flex;align-items:center;gap:10px;flex-wrap:wrap;margin-top:12px}
  .btn{border:none;border-radius:9px;padding:10px 18px;font-size:13px;font-weight:600;cursor:pointer;transition:.15s;display:inline-flex;align-items:center;gap:6px}
  .btn:disabled{opacity:.45;cursor:not-allowed}
  .btn-primary{background:var(--gold);color:#fff}.btn-primary:hover:not(:disabled){background:var(--gold-h)}
  .btn-green{background:var(--green);color:#fff}.btn-green:hover:not(:disabled){background:#166534}
  .btn-outline{background:#fff;color:#7C5B26;border:1px solid #D8CCB8}.btn-outline:hover:not(:disabled){background:#FBF6EC}
  .btn-green-o{background:#fff;color:var(--green);border:1px solid #BBF7D0}.btn-green-o:hover:not(:disabled){background:#F0FDF4}
  .btn-red-o{background:#fff;color:var(--red);border:1px solid #F1C5C5}.btn-red-o:hover:not(:disabled){background:#FEF2F2}
  .btn-ghost{background:transparent;color:var(--muted);padding:6px 10px;font-size:12.5px}.btn-ghost:hover{background:#ECE8DF}
  input[type=text],select{height:38px;border:1px solid #D8CCB8;border-radius:8px;padding:0 12px;font-size:13.5px;font-family:ui-monospace,SFMono-Regular,Menlo,monospace;background:#fff;color:var(--ink)}
  .mod-grid{display:grid;grid-template-columns:1fr 1fr;gap:10px 18px;background:#FAF8F4;border:1px solid var(--border);border-radius:12px;padding:14px 16px;margin-bottom:12px}
  .mod-col{display:flex;flex-direction:column;gap:4px}
  .chk{display:flex;align-items:flex-start;gap:9px;font-size:13px;font-weight:600;cursor:pointer;line-height:1.35}
  .mod-grid .chk{padding:6px 8px;border-radius:8px;border:1px solid transparent;transition:background .15s,border-color .15s}
  .mod-grid .chk:hover{background:#FBF6EC;border-color:#DFC99B}
  .chk input{margin-top:2px;width:16px;height:16px;accent-color:var(--gold)}
  .chk small{display:block;font-weight:400;color:var(--muted);font-size:11.5px}
  .mod-hint{background:var(--gold-bg);border:1px solid #DFC99B;border-radius:10px;padding:10px 14px;margin-bottom:14px;min-height:66px;display:flex;flex-direction:column;justify-content:center}
  .mod-hint-head{display:flex;justify-content:space-between;align-items:center;gap:8px;margin-bottom:3px}
  .mod-hint-title{font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:.05em;color:var(--gold)}
  .mod-hint-badge{font-size:10.5px;font-weight:600;color:#7C5B26;background:#F3E8D2;padding:1px 7px;border-radius:999px}
  .mod-hint-text{font-size:12.5px;color:var(--muted);line-height:1.42}
  .mod-hint.active .mod-hint-text{color:var(--ink)}
  .msg{margin-top:12px;font-size:13px;font-weight:500;min-height:20px}
  .msg.ok{color:var(--green)}.msg.err{color:var(--red)}.msg.info{color:var(--gold)}
  .log-wrap{background:#151820;color:#E2E8F0;padding:12px 20px;border-top:1px solid #2A303C;display:none}
  .log-wrap.open{display:block}
  .log-head{display:flex;justify-content:space-between;align-items:center;margin-bottom:6px;font-size:11.5px;color:#9CA3AF}
  #logBox{width:100%;height:150px;background:transparent;border:none;color:#E2E8F0;font-family:ui-monospace,Menlo,monospace;font-size:11.5px;resize:vertical;outline:none;line-height:1.45}
  footer{background:#fff;border-top:1px solid var(--border);padding:12px 26px;display:flex;align-items:center;justify-content:space-between;gap:12px}
  .status-line{display:flex;align-items:center;gap:10px;font-size:12.5px;color:var(--muted)}
  .spinner{width:15px;height:15px;border:2px solid #E6E1D6;border-top-color:var(--gold);border-radius:50%;animation:sp .8s linear infinite;display:none}
  .spinner.show{display:inline-block}
  @keyframes sp{to{transform:rotate(360deg)}}
  .hidden{display:none!important}
  .sec-tag{font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:.06em;color:var(--gold);margin-bottom:6px}
  @media(max-width:740px){.grid2,.grid3,.mod-grid{grid-template-columns:1fr}}
</style>
</head>
<body>
<header>
  <div class="brand">
    <svg width="36" height="36" viewBox="0 0 36 36">
      <polygon points="18,2 34,18 18,34 2,18" fill="#FBF6EC" stroke="#9E7636" stroke-width="2"/>
      <polygon points="18,9 27,18 18,27 9,18" fill="#9E7636" fill-opacity="0.24"/>
    </svg>
    <div>
      <h1>DS 7 Crossback — Setup Wizard v2.0</h1>
      <p>By ONEY (Türkiye 🇹🇷) · macOS Visual Tool · NAC Wave 4 (44.07 &amp; 44.06)</p>
    </div>
  </div>
  <div class="top-actions">
    <button class="btn btn-green-o" style="padding:8px 13px;font-size:12.2px" onclick="runHealth()">Health Check</button>
    <button class="btn btn-outline" style="padding:8px 13px;font-size:12.2px" onclick="runFullBackup()" title="Saves a read-only ZIP backup of the vehicle's multimedia system and QML files to your Desktop">Backup Multimedia</button>
    <button class="btn btn-outline" style="padding:8px 13px;font-size:12.2px" onclick="openLocal('GUIDE.md')">Guide</button>
    <button class="btn btn-red-o" style="padding:8px 13px;font-size:12.2px" onclick="runFullUninstall()">Factory Reset</button>
  </div>
</header>

<nav class="stepper">
  <div class="step-btn active" id="st0" onclick="goStep(0)"><div class="dot">1</div><span>Firmware Check</span></div>
  <div class="step-btn" id="st1" onclick="goStep(1)"><div class="dot">2</div><span>Prepare ESP32-S3</span></div>
  <div class="step-btn" id="st2" onclick="goStep(2)"><div class="dot">3</div><span>Vehicle Connection</span></div>
  <div class="step-btn" id="st3" onclick="goStep(3)"><div class="dot">4</div><span>Install Modules</span></div>
</nav>

<main>
  <!-- STEP 1 -->
  <section class="card" id="page0">
    <h2>Before You Begin: NAC Firmware Version</h2>
    <p class="lead">On your vehicle screen, open <strong>Settings → System Settings → System Configuration → View</strong> and check the installed firmware version.</p>
    <div class="grid2">
      <div class="box green">
        <h3>My version is 44.07.33.32 or 44.06.44.22</h3>
        <p>You can proceed directly to installation. On <strong>44.07.33.32_NAC-r0</strong>, both Core and Extra modules are supported; on <strong>44.06.44.22_NAC-r0</strong>, Core modules (Fullscreen, 49 Hz, Cluster Map, Media) are installed automatically.</p>
        <div class="row"><button class="btn btn-green" onclick="goStep(1)">Start Setup →</button></div>
      </div>
      <div class="box">
        <h3>My version is older than 44 (42.x, etc.)</h3>
        <p>42.x firmware versions are not supported. Update to <strong>44.06.44.22_NAC-r0</strong> first (note: <code>r0</code>, not <code>r1</code>); use the tools below to download the firmware and your license key.</p>
        <div class="row">
          <button class="btn btn-outline" onclick="openLocal('docs/NAC-44.06.44.22-Update-Guide.pdf')">Update Guide (PDF)</button>
          <button class="btn btn-outline" onclick="toggleUin()">44.06.44.22 License Tool</button>
        </div>
      </div>
    </div>

    <div class="box amber hidden" id="uinPanel" style="margin-top:16px">
      <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:8px">
        <h3 style="margin:0;color:#7C5B26">44.06.44.22_NAC-r0 License Downloader (via UIN)</h3>
        <a class="btn btn-ghost" style="color:var(--gold);text-decoration:none" href="https://ds4emloty3shq.cloudfront.net/CONTINENTAL/NAC_EU/ovip-int-firmware-version/PSA_ovip-int-firmware-version_44-06-44-22_NAC-r0_NAC_EUR_WAVE4.tar" target="_blank">Download 44.06.44.22_NAC-r0 Firmware ↗</a>
      </div>
      <p style="margin-top:6px">Extract <code>SWL</code> + <code>UpdateInfo.xml</code> to a FAT32 (MBR) USB drive, then place the downloaded <code>.key</code> file into the <code>license/</code> folder at the USB root (or try updating without a license folder while connected to a phone Wi-Fi hotspot).</p>
      <div class="row">
        <input type="text" id="txtUin" maxlength="20" placeholder="20-character UIN (e.g. 0D0123456789ABCDEF01)" style="width:350px" oninput="checkUin()">
        <button class="btn btn-primary" id="btnUin" disabled onclick="downloadUin()">Download 44.06.44.22 License</button>
      </div>
      <div class="msg" id="uinMsg" style="font-size:12px"></div>
    </div>
  </section>

  <!-- STEP 2 -->
  <section class="card hidden" id="page1">
    <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:8px">
      <h2>Prepare ESP32-S3 Board (One-Time)</h2>
      <button class="btn btn-ghost" style="color:var(--gold)" onclick="goStep(2)">SSH already enabled, skip this step →</button>
    </div>
    <p class="lead">Connect your 16 MB flash ESP32-S3 board to your Mac with a data-capable USB-C cable — the board is <strong>detected automatically</strong>, then flash <code>open-my-nac</code> in one click.</p>
    <div class="box amber" id="espBanner" style="padding:12px 16px;margin-bottom:14px">
      <p id="espBannerTxt" style="margin:0;font-weight:600;color:#92400E">● Waiting for ESP32-S3 (auto-scanning)... Plug in the board with a data-capable USB-C cable and it will be detected immediately.</p>
    </div>
    <div class="row">
      <select id="cmbPorts" style="min-width:380px"></select>
      <button class="btn btn-outline" onclick="refreshPorts(false)">Manual Refresh</button>
      <button class="btn btn-primary" id="btnFlash" disabled onclick="flashEsp()">Flash ESP32-S3 Board</button>
    </div>
    <div class="msg" id="flashMsg"></div>
    <div class="box amber" style="margin-top:16px">
      <p><strong>Tip:</strong> If flashing stalls at <code>Connecting...</code>, hold down the <strong>BOOT</strong> button on the board, press and release <strong>RESET</strong> once, then release BOOT and try again.</p>
    </div>
  </section>

  <!-- STEP 3 -->
  <section class="card hidden" id="page2">
    <h2>Plug Into the Vehicle &amp; Connect to Wi-Fi</h2>
    <p class="lead">Shift the vehicle into <strong>P</strong>, switch the screen to <strong>Radio</strong>, and unplug any external wireless CarPlay dongle.</p>
    <div class="grid3">
      <div class="box"><h3 style="color:var(--gold)">1. Plug Into Car</h3><p>Plug the ESP32-S3 board into the car's CarPlay USB port and turn the ignition on (wait ~10s).</p></div>
      <div class="box"><h3 style="color:var(--gold)">2. Connect Car Wi-Fi</h3><p>In the vehicle Wi-Fi settings, connect to <strong>OPEN-MY-NAC</strong> using password <code>openmynac</code>. Ready once the LED turns solid green.</p></div>
      <div class="box"><h3 style="color:var(--gold)">3. Connect Mac Wi-Fi</h3><p>Connect your Mac to the same <strong>OPEN-MY-NAC</strong> (<code>openmynac</code>) Wi-Fi network, then auto-detect below.</p></div>
    </div>
    <div class="row">
      <input type="text" id="txtIp" value="192.168.4.4" style="width:170px">
      <button class="btn btn-primary" onclick="probeNac()">Auto-Detect &amp; Verify Vehicle</button>
      <a class="btn btn-outline" style="text-decoration:none" href="http://192.168.4.1" target="_blank">192.168.4.1 Status Page ↗</a>
    </div>
    <div class="msg" id="pingMsg"></div>
  </section>

  <!-- STEP 4 -->
  <section class="card hidden" id="page3">
    <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:8px;margin-bottom:4px">
      <h2>Module Selection — Install, Health &amp; Factory Reset</h2>
      <div class="row" style="margin:0">
        <button class="btn btn-ghost" style="color:var(--gold)" onclick="selPreset('iphone')">iPhone Recommended</button>
        <button class="btn btn-ghost" style="color:var(--green)" onclick="selPreset('android')">Include Android</button>
        <button class="btn btn-ghost" onclick="selPreset('none')">Clear</button>
      </div>
    </div>
    <p class="lead">Only live-verified, stable DS 7 features are included (factory camera and factory audio remain untouched).</p>

    <div class="mod-grid">
      <div class="mod-col">
        <div class="sec-tag">Core Features (44.07 &amp; 44.06)</div>
        <label class="chk" title="Expands CarPlay and Android Auto to true 1760×720 fullscreen on the DS 7 12-inch display without disturbing the side climate panels. (44.07 &amp; 44.06)" onmouseenter="showModHint('03')" onmouseleave="resetModHint()"><input type="checkbox" value="03" checked><span>12" Fullscreen CarPlay / AA (1760×720)<small>True DS 7 fullscreen with side climate panels intact</small></span></label>
        <label class="chk" title="Boosts display refresh to 49 Hz, removes touch latency, enables 60 FPS Android Auto, and unlocks touch-drag panning on CarPlay maps. (44.07 &amp; 44.06)" onmouseenter="showModHint('05')" onmouseleave="resetModHint()"><input type="checkbox" value="05" checked><span>49 Hz Smooth UI &amp; Instant Touch<small>Zero-lag touch response + map drag panning</small></span></label>
        <label class="chk" title="Projects Apple Maps / Google Maps centered at 344×344 onto the digital diamond cluster; shows turn arrows, distance, exit info, and ETA with wireless dongles. (44.07 &amp; 44.06)" onmouseenter="showModHint('06')" onmouseleave="resetModHint()"><input type="checkbox" value="06" checked><span>Diamond Cluster Map (344×344) &amp; Turn Cards<small>15 FPS + lag protection + wireless dongle turn-by-turn</small></span></label>
        <label class="chk" title="Displays track/artist info and live-updating album art on the left cluster dial, unlocking the DS 7 5535/5535 media lock. (44.07 &amp; 44.06)" onmouseenter="showModHint('10')" onmouseleave="resetModHint()"><input type="checkbox" value="10" checked><span>Left Cluster Media &amp; Live Album Art<small>Track/artist display + 5535/5535 lock unlocked</small></span></label>
        <label class="chk" title="Disables 5 unnecessary background telemetry/logging services to keep the system faster and cooler. (44.07 &amp; 44.06)" onmouseenter="showModHint('07')" onmouseleave="resetModHint()"><input type="checkbox" value="07" checked><span>System Debloat<small>5 unnecessary telemetry services disabled</small></span></label>
      </div>
      <div class="mod-col">
        <div class="sec-tag">Extra Features (44.07.33.32) &amp; Optional</div>
        <label class="chk" title="Pressing the physical Phone button on the steering wheel or console opens the CarPlay Dashboard directly. (44.07.33.32)" onmouseenter="showModHint('phonebtn')" onmouseleave="resetModHint()"><input type="checkbox" value="phonebtn" checked><span>Physical Phone Button → CarPlay Dashboard<small>Single press opens CarPlay Home</small></span></label>
        <label class="chk" title="Adds two-finger pinch-to-zoom on CarPlay maps, calibrated specifically for the DS 7 1760×720 display without coordinate drift. (44.07.33.32)" onmouseenter="showModHint('pinch')" onmouseleave="resetModHint()"><input type="checkbox" value="pinch" checked><span>CarPlay Pinch-to-Zoom (1760×720)<small>Calibrated two-finger zoom for DS 7 display</small></span></label>
        <label class="chk" title="Replaces the top volume bar with a DS 7 v2 smoked-glass &amp; diamond translucent bar featuring 140 ms animations and source labels. Does not modify stock files. (44.07.33.32)" onmouseenter="showModHint('volume')" onmouseleave="resetModHint()"><input type="checkbox" value="volume" checked><span>DS 7 v2 Smoked-Glass &amp; Diamond Volume Bar<small>140 ms animation, leaves stock files untouched</small></span></label>
        <label class="chk" title="Shows a DS 7 B.R.M.-inspired Clous de Paris live analog + digital clock in Dark standby mode while preserving the top climate bar and tap-to-wake. (44.07.33.32)" onmouseenter="showModHint('standby')" onmouseleave="resetModHint()"><input type="checkbox" value="standby" checked><span>DS 7 B.R.M. Night Standby Clock (Dark Mode)<small>Clous de Paris live analog + digital clock</small></span></label>
        <label class="chk" title="Adds extra Turkish FM station logos (Kral Pop, Metro FM, TRT Radyo 3, Radyo Fenomen, Power FM 30CA) while keeping all 23 stock Turkish logos intact. (Optional)" onmouseenter="showModHint('radio')" onmouseleave="resetModHint()"><input type="checkbox" value="radio"><span>Extra Turkish FM Radio Station Logos<small>23 stock preserved + Kral Pop, Metro FM, TRT 3...</small></span></label>
        <label class="chk" title="Automatically launches Android Auto when connected via USB and enables cluster track metadata for Android users. (Optional)" onmouseenter="showModHint('aa')" onmouseleave="resetModHint()"><input type="checkbox" value="aa"><span>Android Auto Auto-Launch &amp; Cluster Metadata<small>For Android phone users</small></span></label>
      </div>
    </div>

    <div class="mod-hint" id="modHintBox">
      <div class="mod-hint-head">
        <span class="mod-hint-title" id="modHintTitle">Module Summary</span>
        <span class="mod-hint-badge" id="modHintBadge">Reversible to factory in one click</span>
      </div>
      <div class="mod-hint-text" id="modHint">Hover over any module to see full details.</div>
    </div>

    <label class="chk" style="margin-bottom:14px;font-weight:500"><input type="checkbox" id="chkBackup" checked><span>Automatically back up original factory files before installing (recommended)</span></label>

    <div class="row">
      <button class="btn btn-primary" onclick="runInstall()">Install Selected Modules</button>
      <button class="btn btn-green-o" onclick="runHealth()">Health Check</button>
      <button class="btn btn-red-o" onclick="runUninstallSel()">Uninstall Selected</button>
      <button class="btn btn-green hidden" id="btnReboot" onclick="runReboot()">Reboot Vehicle</button>
    </div>
    <div class="msg" id="instMsg"></div>
  </section>
</main>

<div class="log-wrap" id="logWrap">
  <div class="log-head">
    <span>Technical Activity Log</span>
    <button class="btn btn-ghost" style="color:#E2E8F0;padding:3px 10px" onclick="copyLog()">Copy</button>
  </div>
  <textarea id="logBox" readonly></textarea>
</div>

<footer>
  <div class="status-line">
    <div class="spinner" id="spin"></div>
    <span id="lblStatus">Ready — Follow the steps in order.</span>
    <button class="btn btn-ghost" onclick="toggleLog()" id="btnLog">Technical Log ▼</button>
  </div>
  <div class="row" style="margin:0">
    <button class="btn btn-outline hidden" id="btnBack" onclick="goStep(curStep-1)">← Back</button>
    <button class="btn btn-primary" id="btnNext" onclick="goStep(curStep+1)">Next →</button>
  </div>
</footer>

<script>
let curStep = 0;
let lastLogLen = 0;
let lastPortSig = null;
let portWatchTimer = null;
let isBusyNow = false;

function updatePortWatcher(){
  if(curStep===1 && !isBusyNow){
    if(!portWatchTimer) portWatchTimer = setInterval(()=>refreshPorts(true), 1500);
  } else if(portWatchTimer){
    clearInterval(portWatchTimer);
    portWatchTimer = null;
  }
}

function goStep(n){
  if(n<0||n>3) return;
  curStep = n;
  for(let i=0;i<4;i++){
    document.getElementById('page'+i).classList.toggle('hidden', i!==n);
    const st = document.getElementById('st'+i);
    st.classList.toggle('active', i===n);
    st.classList.toggle('done', i<n);
  }
  document.getElementById('btnBack').classList.toggle('hidden', n===0);
  document.getElementById('btnNext').classList.toggle('hidden', n===3);
  updatePortWatcher();
  if(n===1) refreshPorts(false);
}

function toggleUin(){ document.getElementById('uinPanel').classList.toggle('hidden'); }
function checkUin(){
  const v = document.getElementById('txtUin').value.trim().toUpperCase();
  const ok = /^[0-9A-F]{20}$/.test(v);
  document.getElementById('btnUin').disabled = !ok;
  const m = document.getElementById('uinMsg');
  m.textContent = v.length===0 ? '' : (ok ? 'Valid 20-character UIN code.' : 'Enter a 20-character hex UIN ('+v.length+'/20).');
  m.className = 'msg ' + (ok ? 'ok' : 'info');
}
function downloadUin(){
  const uin = document.getElementById('txtUin').value.trim().toUpperCase();
  window.open('https://majestic-web.mpsa.com/mjf00-web/rest/LicenseDownload?mediaVersion=001315031671116172&uin='+uin, '_blank');
}

function toggleLog(forceOpen){
  const w = document.getElementById('logWrap');
  const open = forceOpen===true ? true : !w.classList.contains('open');
  w.classList.toggle('open', open);
  document.getElementById('btnLog').textContent = open ? 'Technical Log ▲' : 'Technical Log ▼';
}
function copyLog(){
  navigator.clipboard.writeText(document.getElementById('logBox').value);
}

const DEFAULT_MOD_HINT = 'Hover over any module to see full details.';
const MOD_HINTS = {
  '03': ['12" Fullscreen CarPlay / AA', "Expands CarPlay and Android Auto to true 1760×720 fullscreen on the DS 7 12-inch display without disturbing the side climate panels. (44.07 & 44.06)"],
  '05': ['49 Hz Smooth UI & Instant Touch', "Boosts display refresh to 49 Hz, removes touch latency, enables 60 FPS Android Auto, and unlocks touch-drag panning on CarPlay maps. (44.07 & 44.06)"],
  '06': ['Diamond Cluster Map (344×344) & Turn Cards', "Projects Apple Maps / Google Maps centered at 344×344 onto the digital diamond cluster; shows turn arrows, distance, exit info, and ETA with wireless dongles. (44.07 & 44.06)"],
  '10': ['Left Cluster Media & Live Album Art', "Displays track/artist info and live-updating album art on the left cluster dial, unlocking the DS 7 5535/5535 media lock. (44.07 & 44.06)"],
  '07': ['System Debloat', "Disables 5 unnecessary background telemetry/logging services to keep the system faster and cooler. (44.07 & 44.06)"],
  'phonebtn': ['Physical Phone Button → CarPlay Dashboard', "Pressing the physical Phone button on the steering wheel or console opens the CarPlay Dashboard directly. (44.07.33.32)"],
  'pinch': ['CarPlay Pinch-to-Zoom (1760×720)', "Adds two-finger pinch-to-zoom on CarPlay maps, calibrated specifically for the DS 7 1760×720 display without coordinate drift. (44.07.33.32)"],
  'volume': ['DS 7 v2 Smoked-Glass & Diamond Volume Bar', "Replaces the top volume bar with a DS 7 v2 smoked-glass & diamond translucent bar featuring 140 ms animations and source labels. Does not modify stock files. (44.07.33.32)"],
  'standby': ['DS 7 B.R.M. Night Standby Clock (Dark Mode)', "Shows a DS 7 B.R.M.-inspired Clous de Paris live analog + digital clock in Dark standby mode while preserving the top climate bar and tap-to-wake. (44.07.33.32)"],
  'radio': ['Extra Turkish FM Radio Station Logos', "Adds extra Turkish FM station logos (Kral Pop, Metro FM, TRT Radyo 3, Radyo Fenomen, Power FM 30CA) while keeping all 23 stock Turkish logos intact. (Optional)"],
  'aa': ['Android Auto Auto-Launch & Cluster Metadata', "Automatically launches Android Auto when connected via USB and enables cluster track metadata for Android users. (Optional)"]
};

function showModHint(code){
  const item = MOD_HINTS[code];
  if(!item) return;
  document.getElementById('modHintTitle').textContent = 'Module Summary — ' + item[0];
  document.getElementById('modHint').textContent = item[1];
  document.getElementById('modHintBox').classList.add('active');
}
function resetModHint(){
  document.getElementById('modHintTitle').textContent = 'Module Summary';
  document.getElementById('modHint').textContent = DEFAULT_MOD_HINT;
  document.getElementById('modHintBox').classList.remove('active');
}

function getMods(){
  return Array.from(document.querySelectorAll('.mod-grid input[type=checkbox]:checked')).map(x=>x.value);
}
function selPreset(kind){
  const rec = new Set(['03','05','06','10','07','phonebtn','pinch','volume','standby']);
  if(kind==='android') rec.add('aa');
  document.querySelectorAll('.mod-grid input[type=checkbox]').forEach(x=>{
    x.checked = kind==='none' ? false : rec.has(x.value);
  });
}

async function api(path, body){
  const r = await fetch(path, {method: body?'POST':'GET', headers:{'Content-Type':'application/json'}, body: body?JSON.stringify(body):undefined});
  return await r.json();
}
async function openLocal(rel){ await api('/api/open', {path: rel}); }
async function refreshPorts(silent){
  try{
    const d = await api('/api/ports');
    const sig = d.ports.join('|');
    if(silent && sig === lastPortSig) return;
    lastPortSig = sig;
    const sel = document.getElementById('cmbPorts');
    const prev = sel.value;
    sel.innerHTML = '';
    const banner = document.getElementById('espBanner');
    const btxt = document.getElementById('espBannerTxt');
    const btn = document.getElementById('btnFlash');
    if(!d.ports.length){
      sel.innerHTML = '<option value="">Waiting for ESP32-S3 (plug in board for auto-detection)...</option>';
      btn.disabled = true;
      banner.className = 'box amber';
      btxt.style.color = '#92400E';
      btxt.textContent = '● Waiting for ESP32-S3 (auto-scanning)... Plug in the board with a data-capable USB-C cable and it will be detected immediately.';
    } else {
      d.ports.forEach(p=>{ const o=document.createElement('option'); o.value=p; o.textContent=p; sel.appendChild(o); });
      if(d.ports.includes(prev)) sel.value = prev;
      btn.disabled = isBusyNow;
      banner.className = 'box green';
      btxt.style.color = '#166534';
      btxt.textContent = '✓ ESP32-S3 auto-detected and selected: ' + sel.value;
    }
  }catch(e){}
}
async function flashEsp(){
  const port = document.getElementById('cmbPorts').value;
  if(!port){ alert('Please select an ESP32-S3 USB port first.'); return; }
  toggleLog(true);
  await api('/api/flash', {port});
}
async function probeNac(){
  const ip = document.getElementById('txtIp').value.trim();
  const m = document.getElementById('pingMsg');
  m.className='msg info'; m.textContent='Auto-scanning for vehicle (192.168.4.2–15)...';
  const d = await api('/api/probe', {ip});
  if(d.ip){
    document.getElementById('txtIp').value = d.ip;
    m.className='msg ok'; m.textContent='Connected! Vehicle found at '+d.ip+' — You can proceed to installation.';
  } else {
    m.className='msg err'; m.textContent='Vehicle not found. Make sure your Mac is connected to the OPEN-MY-NAC (openmynac) Wi-Fi network.';
  }
}
async function runHealth(){
  toggleLog(true);
  await api('/api/health', {ip: document.getElementById('txtIp').value.trim()});
}
async function runFullBackup(){
  const ip = document.getElementById('txtIp').value.trim();
  if(!confirm('This will create a 100% read-only backup of the vehicle ('+ip+') multimedia system and QML files as DS7-Multimedia-Backup.zip on your Desktop (~35s). Start now?')) return;
  toggleLog(true);
  await api('/api/backup-full', {ip});
}
async function runInstall(){
  const mods = getMods();
  if(!mods.length){ alert('Please select at least one module.'); return; }
  const ip = document.getElementById('txtIp').value.trim();
  if(!confirm('Install '+mods.length+' selected module(s) to the vehicle ('+ip+')?')) return;
  toggleLog(true);
  await api('/api/install', {ip, mods, backup: document.getElementById('chkBackup').checked});
}
async function runUninstallSel(){
  const mods = getMods();
  if(!mods.length){ alert('Please select at least one module to uninstall.'); return; }
  const ip = document.getElementById('txtIp').value.trim();
  if(!confirm('Uninstall '+mods.length+' selected module(s) from the vehicle ('+ip+') and restore factory files?')) return;
  toggleLog(true);
  await api('/api/uninstall', {ip, mods, full:false});
}
async function runFullUninstall(){
  const ip = document.getElementById('txtIp').value.trim();
  if(!confirm('Remove ALL DS 7 mods and restore the vehicle ('+ip+') to 100% factory state?')) return;
  toggleLog(true);
  await api('/api/uninstall', {ip, mods:[], full:true});
}
async function runReboot(){
  const ip = document.getElementById('txtIp').value.trim();
  if(!confirm('Reboot the NAC head unit now?')) return;
  await api('/api/reboot', {ip});
}

async function poll(){
  try{
    const s = await api('/api/status');
    isBusyNow = !!s.busy;
    updatePortWatcher();
    document.getElementById('spin').classList.toggle('show', s.busy);
    document.getElementById('lblStatus').textContent = s.status;
    if(s.logs.length !== lastLogLen){
      const b = document.getElementById('logBox');
      b.value = s.logs.join('\n');
      b.scrollTop = b.scrollHeight;
      lastLogLen = s.logs.length;
    }
    if(!s.busy && s.last_ok !== null){
      if(s.last_action==='install' || s.last_action==='uninstall'){
        const im = document.getElementById('instMsg');
        im.className = 'msg ' + (s.last_ok ? 'ok' : 'err');
        im.textContent = s.status;
        if(s.last_ok) document.getElementById('btnReboot').classList.remove('hidden');
      } else if(s.last_action==='flash'){
        const fm = document.getElementById('flashMsg');
        fm.className = 'msg ' + (s.last_ok ? 'ok' : 'err');
        fm.textContent = s.status;
      } else if(s.last_action==='health' || s.last_action==='backup'){
        const im = document.getElementById('instMsg');
        im.className = 'msg ' + (s.last_ok ? 'ok' : 'err');
        im.textContent = s.status;
      }
    }
  }catch(e){}
  setTimeout(poll, 700);
}
poll();
</script>
</body>
</html>
"""


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _json(self, obj, code=200):
        raw = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def _read_json(self):
        ln = int(self.headers.get("Content-Length", "0") or "0")
        return json.loads(self.rfile.read(ln).decode("utf-8")) if ln > 0 else {}

    def do_GET(self):
        if self.path in ("/", "/index.html"):
            raw = HTML_PAGE.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
        elif self.path == "/api/status":
            with STATE_LOCK:
                self._json(dict(JOB))
        elif self.path == "/api/ports":
            self._json({"ports": list_serial_ports()})
        else:
            self.send_error(404)

    def do_POST(self):
        data = self._read_json()
        if self.path == "/api/open":
            rel = data.get("path", "")
            target = (PKG_ROOT / rel).resolve()
            if str(target).startswith(str(PKG_ROOT.resolve())) and target.exists():
                if sys.platform == "darwin":
                    subprocess.Popen(["open", str(target)])
                elif sys.platform == "win32":
                    os.startfile(str(target))
                else:
                    subprocess.Popen(["xdg-open", str(target)])
                self._json({"ok": True})
            else:
                self._json({"ok": False, "error": "File not found"})
        elif self.path == "/api/probe":
            found = probe_nac_ip(data.get("ip", ""))
            self._json({"ip": found})
        elif self.path == "/api/flash":
            ok = start_bg("flash", lambda: do_flash_esp(data.get("port", "")))
            self._json({"started": ok})
        elif self.path == "/api/health":
            ok = start_bg("health", lambda: do_health(data.get("ip", "192.168.4.4")))
            self._json({"started": ok})
        elif self.path == "/api/backup-full":
            ok = start_bg("backup", lambda: do_full_backup(data.get("ip", "192.168.4.4")))
            self._json({"started": ok})
        elif self.path == "/api/install":
            ok = start_bg("install", lambda: do_install(data.get("ip", "192.168.4.4"), data.get("mods", []), bool(data.get("backup", True))))
            self._json({"started": ok})
        elif self.path == "/api/uninstall":
            ok = start_bg("uninstall", lambda: do_uninstall(data.get("ip", "192.168.4.4"), data.get("mods", []), bool(data.get("full", False))))
            self._json({"started": ok})
        elif self.path == "/api/reboot":
            ok = start_bg("reboot", lambda: do_reboot(data.get("ip", "192.168.4.4")))
            self._json({"started": ok})
        else:
            self.send_error(404)


def pick_port():
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def main():
    port = pick_port()
    url = f"http://127.0.0.1:{port}"
    append_log(f"macOS Visual Wizard started: {url}")
    append_log(f"Package directory: {PKG_ROOT}")
    srv = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"[DS7-WIZARD] Opening UI: {url}")
    print("[DS7-WIZARD] Close this Terminal window or press Ctrl+C to quit.")
    threading.Timer(0.4, lambda: webbrowser.open(url)).start()
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        srv.server_close()


if __name__ == "__main__":
    main()
