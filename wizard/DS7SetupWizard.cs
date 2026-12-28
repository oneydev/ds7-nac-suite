using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.IO.Ports;
using System.Management;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Threading;

namespace DS7SetupWizard
{
    public static class Program
    {
        [STAThread]
        public static void Main()
        {
            var app = new Application();
            var controller = new WizardController();
            app.Run(controller.Window);
        }
    }

    // Update USB preparation (UI-independent; testable)
    public static class UsbUpdate
    {
        public const string MediaVersion = "001315031692686757";
        public const string FirmwareName = "MJBSU_ovip-int-firmware-version_001315031692686757.tar";
        public const string ProdHost = "https://majestic-web.mpsa.com";
        public const long FirmwareSize = 6312212480L;
        public const long MinUsbFree = 6979321856L; // 6.5 GB

        public static string LicenseUrl(string host, string uin)
        {
            return host + "/mjf00-web/rest/LicenseDownload?mediaVersion=" + MediaVersion + "&uin=" + uin;
        }

        public static string KeyFileName(string uin)
        {
            return "license_" + uin + "_" + MediaVersion + ".key";
        }

        public static string GbText(long bytes)
        {
            return (bytes / 1000000000.0).ToString("0.0");
        }

        // Drive rules (plain values): removable, FAT32, at least 6.5 GB free
        public static string CheckDriveRules(bool removable, string format, long freeBytes)
        {
            if (!removable) return "The selected drive is not a removable USB. System or internal disks cannot be used.";
            if (!string.Equals(format, "FAT32", StringComparison.OrdinalIgnoreCase))
                return "The USB stick is not FAT32. Format it yourself as FAT32 (MBR); this erases everything on the stick.";
            if (freeBytes < MinUsbFree) return "The USB stick needs at least 6.5 GB of free space.";
            return null;
        }

        // Stop if the SWL folder holds anything except SWL/001315031692686757; user files are never touched
        public static string CheckSwl(string usbRoot)
        {
            string swl = Path.Combine(usbRoot, "SWL");
            if (File.Exists(Path.Combine(usbRoot, "UpdateInfo.xml")) && !Directory.Exists(Path.Combine(swl, MediaVersion)))
                return "The USB stick already holds another update (UpdateInfo.xml). Please use an empty USB stick.";
            if (!Directory.Exists(swl)) return null;
            foreach (string p in Directory.GetFileSystemEntries(swl))
            {
                if (!string.Equals(Path.GetFileName(p), MediaVersion, StringComparison.OrdinalIgnoreCase))
                    return "The USB stick's SWL folder contains other files. Please use an empty USB stick.";
            }
            return null;
        }

        // UIN from the instkey_<20 characters>... file in the stick root
        public static string UinFromNames(IEnumerable<string> paths)
        {
            foreach (string p in paths)
            {
                Match m = Regex.Match(Path.GetFileName(p).ToUpperInvariant(), "^INSTKEY_([A-Z0-9]{20})");
                if (m.Success) return m.Groups[1].Value;
            }
            return null;
        }

        // Response: plain text = the key file itself; JSON = {"file":..., "errorMsg":...}
        public static byte[] ParseLicense(byte[] body, out string error)
        {
            error = null;
            string t = body == null ? "" : Encoding.UTF8.GetString(body).Trim();
            if (t.Length == 0) { error = "The license server returned an empty response."; return null; }
            if (t.StartsWith("<", StringComparison.Ordinal) || t.IndexOf("<html", StringComparison.OrdinalIgnoreCase) >= 0)
            {
                error = "The license server returned HTML; check the connection or the UIN.";
                return null;
            }
            if (!t.StartsWith("{", StringComparison.Ordinal)) return body;
            string err = JsonString(t, "errorMsg");
            if (!string.IsNullOrEmpty(err)) { error = "The license server reported an error: " + err; return null; }
            string file = JsonString(t, "file");
            if (string.IsNullOrEmpty(file)) { error = "No license file exists for this UIN."; return null; }
            return TryBase64(file) ?? Encoding.UTF8.GetBytes(file);
        }

        // Small JSON reader: "key":"value" (null gives null)
        private static string JsonString(string json, string key)
        {
            Match m = Regex.Match(json, "\"" + key + "\"\\s*:\\s*(null|\"((?:[^\"\\\\]|\\\\.)*)\")");
            if (!m.Success || !m.Groups[2].Success) return null;
            try { return Regex.Unescape(m.Groups[2].Value); }
            catch (ArgumentException) { return m.Groups[2].Value; }
        }

        private static byte[] TryBase64(string s)
        {
            string c = Regex.Replace(s, @"\s", "");
            if (c.Length == 0 || c.Length % 4 != 0 || !Regex.IsMatch(c, @"^[A-Za-z0-9+/]*={0,2}$")) return null;
            try { return Convert.FromBase64String(c); }
            catch (FormatException) { return null; }
        }

        public static byte[] FetchLicense(string host, string uin, out string error)
        {
            error = null;
            try
            {
                ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; // TLS 1.2
                var req = (HttpWebRequest)WebRequest.Create(LicenseUrl(host, uin));
                req.Timeout = 30000;
                using (var resp = (HttpWebResponse)req.GetResponse())
                using (var ms = new MemoryStream())
                {
                    resp.GetResponseStream().CopyTo(ms);
                    return ParseLicense(ms.ToArray(), out error);
                }
            }
            catch (WebException ex)
            {
                error = "Could not reach the license server: " + ex.Message;
                return null;
            }
        }

        public static long FileLen(string path)
        {
            return File.Exists(path) ? new FileInfo(path).Length : 0;
        }

        public static long FreeBytes(string dir)
        {
            return new DriveInfo(Path.GetPathRoot(Path.GetFullPath(dir))).AvailableFreeSpace;
        }

        // Resumable download with curl; success only when the size is exact
        public static void Download(string url, string path, long size, Action<long> progress)
        {
            long have = FileLen(path);
            if (have == size) return;
            if (have > size) File.Delete(path); // our own download is corrupt; start over
            string curl = Path.Combine(Environment.SystemDirectory, "curl.exe");
            var psi = new ProcessStartInfo(curl, "-sS --fail --location --retry 3 -C - -o \"" + path + "\" \"" + url + "\"")
            {
                UseShellExecute = false,
                CreateNoWindow = true
            };
            using (Process p = Process.Start(psi))
            {
                while (!p.WaitForExit(500)) progress(FileLen(path));
                if (p.ExitCode != 0) throw new IOException("The firmware download failed (curl code " + p.ExitCode + ").");
            }
            if (FileLen(path) != size)
            {
                File.Delete(path);
                throw new IOException("The downloaded firmware size does not match the expected size.");
            }
        }

        private static int RunTool(string exe, string args, out string stdout)
        {
            var psi = new ProcessStartInfo(exe, args) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true };
            using (Process p = Process.Start(psi))
            {
                stdout = p.StandardOutput.ReadToEnd();
                p.WaitForExit();
                return p.ExitCode;
            }
        }

        // bsdtar -tv line: -rw-r--r--  0 user group  1234 Jan  1 12:00 path/file
        public static Dictionary<string, long> ParseTarListing(string listing)
        {
            var d = new Dictionary<string, long>();
            foreach (string line in listing.Split('\n'))
            {
                Match m = Regex.Match(line.TrimEnd('\r'), @"^-\S+\s+\S+\s+\S+\s+\S+\s+(\d+)\s+\S+\s+\S+\s+\S+\s+(.+)$");
                if (m.Success) d[m.Groups[2].Value] = long.Parse(m.Groups[1].Value);
            }
            return d;
        }

        public static string CompareSizes(Dictionary<string, long> expected, string root)
        {
            if (expected.Count == 0) return "The firmware archive listing is empty.";
            foreach (var kv in expected)
            {
                string f = Path.Combine(root, kv.Key.Replace('/', '\\'));
                if (!File.Exists(f)) return "File missing on the USB stick: " + kv.Key;
                if (new FileInfo(f).Length != kv.Value) return "File size is wrong on the USB stick: " + kv.Key;
            }
            return null;
        }

        // Extracts with tar -xf into the stick root; every file size is compared with the archive listing
        public static string Extract(string tarPath, string usbRoot)
        {
            string tar = Path.Combine(Environment.SystemDirectory, "tar.exe");
            string output;
            int rc = RunTool(tar, "-xf \"" + tarPath + "\" -C \"" + usbRoot + "\"", out output);
            if (rc != 0) return "The firmware could not be extracted to the USB stick (tar code " + rc + ").";
            rc = RunTool(tar, "-tvf \"" + tarPath + "\"", out output);
            if (rc != 0) return "The firmware archive could not be read (tar code " + rc + ").";
            return CompareSizes(ParseTarListing(output), usbRoot);
        }

        // Writes into USB/license/, then reads back and compares
        public static string WriteLicense(string usbRoot, string fileName, byte[] key)
        {
            string dir = Path.Combine(usbRoot, "license");
            Directory.CreateDirectory(dir);
            string f = Path.Combine(dir, fileName);
            File.WriteAllBytes(f, key);
            byte[] back = File.ReadAllBytes(f);
            bool same = back.Length == key.Length;
            for (int i = 0; same && i < key.Length; i++) same = back[i] == key[i];
            return same ? null : "The license could not be written to the USB stick (verification failed).";
        }

        // Whole flow: SWL check, license (first), firmware, extraction, license write. Returns null on success.
        // The UIN and license content are never logged.
        public static string Prepare(string host, string uin, string usbRoot, string downloadsDir, string desktopDir, long fwSize, Action<string> status, Action<string> log)
        {
            try
            {
                string err = CheckSwl(usbRoot);
                if (err != null) return err;

                status("Getting the license...");
                byte[] key = FetchLicense(host, uin, out err);
                if (key == null) return err;
                string keyName = KeyFileName(uin);
                File.WriteAllBytes(Path.Combine(desktopDir, keyName), key);
                log("License file saved to the Desktop.");

                string tar = Path.Combine(downloadsDir, FirmwareName);
                long need = fwSize - FileLen(tar);
                if (need > 0 && FreeBytes(downloadsDir) < need) return "Not enough free space in the Downloads drive for the firmware.";
                Download(host + "/nas/eu/mjb00/PSA/mjbsu/" + FirmwareName, tar, fwSize,
                    n => status("Downloading firmware: " + GbText(n) + " / " + GbText(fwSize) + " GB"));
                log("Firmware downloaded and size verified.");

                status("Extracting firmware to the USB stick (this can take several minutes)...");
                err = Extract(tar, usbRoot);
                if (err != null) return err;
                log("Extracted to the USB stick; file sizes verified.");

                err = WriteLicense(usbRoot, keyName, key);
                if (err != null) return err;
                log("License written to the USB stick and verified.");
                return null;
            }
            catch (Exception ex)
            {
                return "Error: " + ex.Message;
            }
        }
    }

    public class WizardController
    {
        private readonly string _pkgRoot;
        private readonly Window _win;
        private int _step = 0;
        private int _maxUnlockedStep = 0;
        private bool _isBusy = false;
        private bool _logOpen = false;

        // XAML References
        private readonly Grid[] _pages = new Grid[4];
        private readonly Border[] _stepDots = new Border[4];
        private readonly TextBlock[] _stepLabels = new TextBlock[4];
        private readonly Button _btnBack;
        private readonly Button _btnNext;
        private readonly Button _btnToggleLog;
        private readonly Border _logDrawer;
        private readonly TextBox _txtLog;
        private readonly TextBlock _lblStatus;
        private readonly ProgressBar _progress;

        // Step 0 (Start / Firmware Version)
        private readonly Border _uinPanel;
        private readonly TextBox _txtUin;
        private readonly TextBlock _lblUinMsg;
        private readonly Button _btnUinDownload;
        private readonly ComboBox _cmbUsb;
        private readonly Button _btnUsbRefresh;
        private readonly Button _btnUsbPrepare;
        private readonly TextBlock _lblUsbMsg;
        private const string UsbDoneText = "Update USB is ready. In the car:\n" +
            "1. Engine running, gear P, Start/Stop off; phone and dongle unplugged.\n" +
            "2. Plug in the USB stick, confirm, wait 25-45 minutes. Do not switch off or unplug.\n" +
            "3. The version must read 44.07.33.32_NAC-r0; come back here and click 'Start Setup'.\n" +
            "Note: the update erases the navigation map.";

        // Step 1 (ESP32-S3)
        private readonly ComboBox _cmbPorts;
        private readonly Button _btnFlash;
        private readonly TextBlock _lblFlashMsg;
        private readonly Border _espBanner;
        private readonly TextBlock _lblEspBanner;
        private readonly DispatcherTimer _portTimer;
        private bool _scanningPorts = false;
        private string _lastPortSig = null;
        private bool _hasDetectedUsbPort = false;

        // Step 2 (Vehicle Wi-Fi)
        private readonly TextBox _txtIp;
        private readonly Button _btnPing;
        private readonly TextBlock _lblPingMsg;

        // Step 3 (Install, Health Check & Selective Factory Reset — v2.1)
        private readonly CheckBox _chkMod03;
        private readonly CheckBox _chkMod05;
        private readonly CheckBox _chkMod06;
        private readonly CheckBox _chkMod10;
        private readonly CheckBox _chkMod07;
        private readonly CheckBox _chkPhoneBtn;
        private readonly CheckBox _chkPinch;
        private readonly CheckBox _chkVolume;
        private readonly CheckBox _chkAA;
        private readonly Button _btnInstall;
        private readonly Button _btnUninstallSel;
        private readonly Button _btnHealth;
        private readonly Button _btnBackupFullTop;
        private readonly Button _btnReboot;
        private readonly TextBlock _lblInstallMsg;
        private readonly TextBlock _lblModHintTitle;
        private readonly TextBlock _lblModHint;
        private const string DefaultModHint = "Hover over any module to see its full description.";

        public Window Window { get { return _win; } }

        public WizardController()
        {
            _pkgRoot = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            _win = (Window)XamlReader.Parse(GetXaml());

            _pages[0] = (Grid)_win.FindName("Page0");
            _pages[1] = (Grid)_win.FindName("Page1");
            _pages[2] = (Grid)_win.FindName("Page2");
            _pages[3] = (Grid)_win.FindName("Page3");

            for (int i = 0; i < 4; i++)
            {
                _stepDots[i] = (Border)_win.FindName("Dot" + i);
                _stepLabels[i] = (TextBlock)_win.FindName("StepLbl" + i);
                int idx = i;
                var sp = (StackPanel)_win.FindName("StepBtn" + i);
                sp.MouseLeftButtonUp += (s, e) =>
                {
                    if (_isBusy) return;
                    if (idx <= _maxUnlockedStep) GoToStep(idx);
                    else SetStatus("Complete the current step first.");
                };
            }

            _btnBack = (Button)_win.FindName("BtnBack");
            _btnNext = (Button)_win.FindName("BtnNext");
            _btnToggleLog = (Button)_win.FindName("BtnToggleLog");
            _logDrawer = (Border)_win.FindName("LogDrawer");
            _txtLog = (TextBox)_win.FindName("TxtLog");
            _lblStatus = (TextBlock)_win.FindName("LblStatus");
            _progress = (ProgressBar)_win.FindName("MainProgress");

            _uinPanel = (Border)_win.FindName("UinPanel");
            _txtUin = (TextBox)_win.FindName("TxtUin");
            _lblUinMsg = (TextBlock)_win.FindName("LblUinMsg");
            _btnUinDownload = (Button)_win.FindName("BtnUinDownload");
            _cmbUsb = (ComboBox)_win.FindName("CmbUsb");
            _btnUsbRefresh = (Button)_win.FindName("BtnUsbRefresh");
            _btnUsbPrepare = (Button)_win.FindName("BtnUsbPrepare");
            _lblUsbMsg = (TextBlock)_win.FindName("LblUsbMsg");

            _cmbPorts = (ComboBox)_win.FindName("CmbPorts");
            _btnFlash = (Button)_win.FindName("BtnFlash");
            _lblFlashMsg = (TextBlock)_win.FindName("LblFlashMsg");
            _espBanner = (Border)_win.FindName("EspBanner");
            _lblEspBanner = (TextBlock)_win.FindName("LblEspBanner");

            _portTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(1500) };
            _portTimer.Tick += async (s, e) =>
            {
                if (_step == 1 && !_isBusy) await RefreshPortsAsync(false);
            };
            _win.Closed += (s, e) => _portTimer.Stop();

            _txtIp = (TextBox)_win.FindName("TxtIp");
            _btnPing = (Button)_win.FindName("BtnPing");
            _lblPingMsg = (TextBlock)_win.FindName("LblPingMsg");

            _chkMod03 = (CheckBox)_win.FindName("ChkMod03");
            _chkMod05 = (CheckBox)_win.FindName("ChkMod05");
            _chkMod06 = (CheckBox)_win.FindName("ChkMod06");
            _chkMod10 = (CheckBox)_win.FindName("ChkMod10");
            _chkMod07 = (CheckBox)_win.FindName("ChkMod07");
            _chkPhoneBtn = (CheckBox)_win.FindName("ChkPhoneBtn");
            _chkPinch = (CheckBox)_win.FindName("ChkPinch");
            _chkVolume = (CheckBox)_win.FindName("ChkVolume");
            _chkAA = (CheckBox)_win.FindName("ChkAA");
            _btnInstall = (Button)_win.FindName("BtnInstall");
            _btnUninstallSel = (Button)_win.FindName("BtnUninstallSel");
            _btnHealth = (Button)_win.FindName("BtnHealth");
            _btnBackupFullTop = (Button)_win.FindName("BtnBackupTop");
            _btnReboot = (Button)_win.FindName("BtnReboot");
            _lblInstallMsg = (TextBlock)_win.FindName("LblInstallMsg");
            _lblModHintTitle = (TextBlock)_win.FindName("LblModHintTitle");
            _lblModHint = (TextBlock)_win.FindName("LblModHint");

            WireEvents();
            GoToStep(0);
            TriggerPortRefresh(true);
            Log("Wizard ready. Package directory: " + _pkgRoot);
        }

        private void WireEvents()
        {
            ((Button)_win.FindName("BtnPdf")).Click += (s, e) => OpenLocal("GUIDE.md");
            ((Button)_win.FindName("BtnHealthTop")).Click += async (s, e) => await CheckHealthAsync();
            _btnBackupFullTop.Click += async (s, e) => await FullMultimediaBackupAsync();
            ((Button)_win.FindName("BtnUninstallTop")).Click += async (s, e) => await UninstallAsync();

            _btnBack.Click += (s, e) => { if (!_isBusy && _step > 0) GoToStep(_step - 1); };
            _btnNext.Click += (s, e) =>
            {
                if (_isBusy || _step >= 3) return;
                if (_step == 0) UnlockAndGo(1);
                else if (_step + 1 <= _maxUnlockedStep) GoToStep(_step + 1);
                else SetStatus("Complete this step first to continue.");
            };
            _btnToggleLog.Click += (s, e) => ToggleLog();
            ((Button)_win.FindName("BtnCopyLog")).Click += (s, e) =>
            {
                if (!string.IsNullOrEmpty(_txtLog.Text))
                {
                    Clipboard.SetText(_txtLog.Text);
                    SetStatus("Technical log copied to clipboard.");
                }
            };

            // Step 0
            ((Button)_win.FindName("BtnVersionOk")).Click += (s, e) => UnlockAndGo(1);
            ((Button)_win.FindName("BtnVersionOld")).Click += (s, e) =>
            {
                _uinPanel.Visibility = _uinPanel.Visibility == Visibility.Visible ? Visibility.Collapsed : Visibility.Visible;
                if (_uinPanel.Visibility == Visibility.Visible) RefreshUsbList();
            };
            ((Button)_win.FindName("BtnOpenNacPdf")).Click += (s, e) => OpenLocal(@"docs\NAC-44.07.33.32-Update-Guide.pdf");
            ((Button)_win.FindName("BtnOpenNacSite")).Click += (s, e) => Process.Start("https://majestic-web.mpsa.com/nas/eu/mjb00/PSA/mjbsu/MJBSU_ovip-int-firmware-version_001315031692686757.tar");
            _txtUin.TextChanged += (s, e) => ValidateUin();
            _btnUinDownload.Click += async (s, e) => await LicenseOnlyAsync();
            _btnUsbRefresh.Click += (s, e) => RefreshUsbList();
            _cmbUsb.SelectionChanged += (s, e) => OnUsbSelected();
            _btnUsbPrepare.Click += async (s, e) => await PrepareUsbAsync();

            // Step 1
            ((Button)_win.FindName("BtnRefreshPorts")).Click += async (s, e) => await RefreshPortsAsync(true);
            ((Button)_win.FindName("BtnSkipEsp")).Click += (s, e) => UnlockAndGo(2);
            _cmbPorts.AddHandler(TextBoxBase.TextChangedEvent, new TextChangedEventHandler((s, e) => UpdateFlashButtonState()));
            _cmbPorts.SelectionChanged += (s, e) => UpdateFlashButtonState();
            _btnFlash.Click += async (s, e) => await FlashEspAsync();

            // Step 2
            _btnPing.Click += async (s, e) => await TestPingAsync();
            ((Button)_win.FindName("BtnOpen192")).Click += (s, e) => Process.Start("http://192.168.4.1");

            // Step 3
            ((Button)_win.FindName("BtnSelRec")).Click += (s, e) => SetModSelection(true, true, true, true, true, true, true, true, false);
            ((Button)_win.FindName("BtnSelAndroid")).Click += (s, e) => SetModSelection(true, true, true, true, true, true, true, true, true);
            ((Button)_win.FindName("BtnSelNone")).Click += (s, e) => SetModSelection(false, false, false, false, false, false, false, false, false);
            _btnInstall.Click += async (s, e) => await InstallAsync();
            _btnUninstallSel.Click += async (s, e) => await UninstallSelectedAsync();
            _btnHealth.Click += async (s, e) => await CheckHealthAsync();
            _btnReboot.Click += async (s, e) => await RebootAsync();

            BindModHover(_chkMod03, "12\" Full-Screen CarPlay / AA",
                "Expands CarPlay and Android Auto to true 1760×720 full screen on the DS 7 12-inch display without altering the side climate panels. (44.07 & 44.06)");
            BindModHover(_chkMod05, "49 Hz Smooth UI & Fast Touch",
                "Raises display refresh to 49 Hz, removes touch input lag, enables 60 FPS Android Auto, and unlocks finger-drag panning on CarPlay maps. (44.07 & 44.06)");
            BindModHover(_chkMod06, "Diamond Cluster Map (344×344) & Turn-by-Turn",
                "Projects Apple Maps / Google Maps centered at 344×344 into the digital diamond cluster; shows turn arrows, distance, roundabout exits, and ETA with wireless dongles. Decoded by the video chip on matching 44.07 units. (44.07 & 44.06)");
            BindModHover(_chkMod10, "Left Cluster Media & Live Album Art",
                "Displays the active track/artist and live-updating album artwork in the left cluster dial; unlocks the DS 7 5535/5535 media lock. (44.07 & 44.06)");
            BindModHover(_chkMod07, "System Debloat",
                "Disables 5 unnecessary background telemetry/logging services that consume CPU, helping the head unit run snappier and cooler. (44.07 & 44.06)");
            BindModHover(_chkPhoneBtn, "Physical Phone Button → CarPlay Dashboard",
                "Pressing the physical Phone button on the steering wheel or center console jumps straight to the CarPlay Dashboard. (44.07.33.32)");
            BindModHover(_chkPinch, "CarPlay Pinch-to-Zoom (1760×720)",
                "Adds two-finger pinch-to-zoom on CarPlay maps; custom offset-free port calibrated for the DS 7 1760×720 display. (44.07.33.32)");
            BindModHover(_chkVolume, "DS 7 v2 Smoked Glass & Diamond Volume Bar",
                "Replaces the stock top volume bar with a DS 7 v2 smoked glass & diamond overlay featuring 140 ms smooth animation and source labels. Leaves stock files untouched. (44.07.33.32)");
            BindModHover(_chkAA, "Android Auto Auto-Start & Cluster Text",
                "Automatically launches Android Auto on USB connection and enables track info in the instrument cluster for Android users. (Optional)");
        }

        private void BindModHover(CheckBox chk, string title, string hint)
        {
            chk.MouseEnter += (s, e) =>
            {
                _lblModHintTitle.Text = "Module Details — " + title;
                _lblModHint.Text = hint;
                _lblModHint.Foreground = new SolidColorBrush(Color.FromRgb(22, 27, 38));
            };
            chk.MouseLeave += (s, e) =>
            {
                _lblModHintTitle.Text = "Module Details";
                _lblModHint.Text = DefaultModHint;
                _lblModHint.Foreground = new SolidColorBrush(Color.FromRgb(90, 100, 117));
            };
        }

        private void UnlockStep(int targetStep)
        {
            if (targetStep > _maxUnlockedStep) _maxUnlockedStep = targetStep;
            UpdateStepperVisuals();
        }

        private void UnlockAndGo(int targetStep)
        {
            if (targetStep > _maxUnlockedStep) _maxUnlockedStep = targetStep;
            GoToStep(targetStep);
        }

        private void GoToStep(int index)
        {
            if (index > _maxUnlockedStep) return;
            _step = index;
            UpdateStepperVisuals();
            UpdatePortWatcher();
            if (_step == 1 && !_isBusy) TriggerPortRefresh(true);
        }

        private async void TriggerPortRefresh(bool forceUi)
        {
            try { await RefreshPortsAsync(forceUi); }
            catch { }
        }

        private void UpdatePortWatcher()
        {
            if (_portTimer == null) return;
            if (_step == 1 && !_isBusy)
            {
                if (!_portTimer.IsEnabled) _portTimer.Start();
            }
            else
            {
                if (_portTimer.IsEnabled) _portTimer.Stop();
            }
        }

        private void UpdateFlashButtonState()
        {
            if (_btnFlash == null) return;
            string com = ExtractCom(_cmbPorts.Text);
            bool validCom = Regex.IsMatch(com, @"^COM\d+$");
            _btnFlash.IsEnabled = !_isBusy && validCom;
        }

        private void UpdateStepperVisuals()
        {
            var goldBrush = new SolidColorBrush(Color.FromRgb(158, 118, 54));
            var greenBrush = new SolidColorBrush(Color.FromRgb(34, 154, 82));
            var mutedBg = new SolidColorBrush(Color.FromRgb(235, 231, 222));
            var darkText = new SolidColorBrush(Color.FromRgb(24, 30, 42));
            var mutedText = new SolidColorBrush(Color.FromRgb(120, 128, 142));

            for (int i = 0; i < 4; i++)
            {
                _pages[i].Visibility = (i == _step) ? Visibility.Visible : Visibility.Collapsed;
                var sp = (StackPanel)_win.FindName("StepBtn" + i);
                bool unlocked = (i <= _maxUnlockedStep);
                sp.Cursor = unlocked ? System.Windows.Input.Cursors.Hand : System.Windows.Input.Cursors.Arrow;
                sp.Opacity = unlocked ? 1.0 : 0.48;

                var dotTxt = (TextBlock)_stepDots[i].Child;
                if (i < _step || (i < _maxUnlockedStep && i != _step))
                {
                    _stepDots[i].Background = greenBrush;
                    dotTxt.Text = "✓";
                    dotTxt.Foreground = Brushes.White;
                    _stepLabels[i].Foreground = darkText;
                    _stepLabels[i].FontWeight = FontWeights.SemiBold;
                }
                else if (i == _step)
                {
                    _stepDots[i].Background = goldBrush;
                    dotTxt.Text = (i + 1).ToString();
                    dotTxt.Foreground = Brushes.White;
                    _stepLabels[i].Foreground = goldBrush;
                    _stepLabels[i].FontWeight = FontWeights.Bold;
                }
                else
                {
                    _stepDots[i].Background = mutedBg;
                    dotTxt.Text = (i + 1).ToString();
                    dotTxt.Foreground = mutedText;
                    _stepLabels[i].Foreground = mutedText;
                    _stepLabels[i].FontWeight = FontWeights.Normal;
                }
            }

            _btnBack.Visibility = (_step > 0) ? Visibility.Visible : Visibility.Hidden;
            _btnNext.Visibility = (_step < 3) ? Visibility.Visible : Visibility.Collapsed;
            _btnNext.IsEnabled = !_isBusy && (_step == 0 || _step < _maxUnlockedStep);
        }

        private void ToggleLog()
        {
            _logOpen = !_logOpen;
            _logDrawer.Visibility = _logOpen ? Visibility.Visible : Visibility.Collapsed;
            _btnToggleLog.Content = _logOpen ? "Hide Technical Log ▲" : "Technical Log ▼";
            // Keep the bottom buttons on screen on 768 px high displays
            Rect area = SystemParameters.WorkArea;
            _win.Height = Math.Min(_logOpen ? 865 : 730, area.Height);
            _win.Top = Math.Max(area.Top, Math.Min(_win.Top, area.Bottom - _win.Height));
        }

        private void ValidateUin()
        {
            string clean = Regex.Replace(_txtUin.Text.ToUpper(), "[^A-Z0-9]", "");
            if (clean != _txtUin.Text)
            {
                int pos = _txtUin.CaretIndex;
                _txtUin.Text = clean;
                _txtUin.CaretIndex = Math.Min(pos, clean.Length);
            }
            if (clean.Length == 20)
            {
                _lblUinMsg.Text = "20 characters verified.";
                _lblUinMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
            }
            else
            {
                _lblUinMsg.Text = clean.Length == 0
                    ? "Enter the 20-character code after instkey_ on your USB drive (e.g., 0D0123456789ABCDEF01)"
                    : string.Format("{0}/20 characters entered.", clean.Length);
                _lblUinMsg.Foreground = new SolidColorBrush(Color.FromRgb(100, 110, 125));
            }
            UpdateUsbButtons();
        }

        private static string DesktopDir() { return Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory); }
        private static string DownloadsDir() { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads"); }

        private void ShowUsb(string msg, bool ok, bool reveal = false)
        {
            _win.Dispatcher.Invoke(() =>
            {
                _lblUsbMsg.Text = msg;
                _lblUsbMsg.Foreground = new SolidColorBrush(ok ? Color.FromRgb(21, 128, 61) : Color.FromRgb(185, 28, 28));
                if (reveal) { _lblUsbMsg.UpdateLayout(); _lblUsbMsg.BringIntoView(); }
            });
        }

        private void UpdateUsbButtons()
        {
            bool uinOk = _txtUin.Text.Length == 20;
            _btnUinDownload.IsEnabled = !_isBusy && uinOk;
            var sel = _cmbUsb.SelectedItem as ComboBoxItem;
            _btnUsbPrepare.IsEnabled = !_isBusy && uinOk && sel != null && sel.Tag != null;
        }

        private void RefreshUsbList()
        {
            var cur = _cmbUsb.SelectedItem as ComboBoxItem;
            string keep = cur == null ? null : (string)cur.Tag;
            _cmbUsb.Items.Clear();
            foreach (DriveInfo d in DriveInfo.GetDrives())
            {
                if (!d.IsReady || d.DriveType != DriveType.Removable) continue;
                var item = new ComboBoxItem();
                item.Content = d.Name + "  " + d.VolumeLabel + "  (" + d.DriveFormat + ", " + UsbUpdate.GbText(d.TotalSize) + " GB)";
                item.Tag = d.Name;
                _cmbUsb.Items.Add(item);
                if (d.Name == keep) _cmbUsb.SelectedItem = item;
            }
            if (_cmbUsb.SelectedItem == null && _cmbUsb.Items.Count > 0) _cmbUsb.SelectedIndex = 0;
            if (_cmbUsb.Items.Count == 0)
            {
                _cmbUsb.Items.Add(new ComboBoxItem { Content = "No USB found" });
                _cmbUsb.SelectedIndex = 0;
                ShowUsb("No removable USB found. Insert the stick and click Refresh.", false);
            }
            OnUsbSelected();
        }

        private void OnUsbSelected()
        {
            var item = _cmbUsb.SelectedItem as ComboBoxItem;
            if (item != null && item.Tag != null)
            {
                string uin = null;
                try { uin = UsbUpdate.UinFromNames(Directory.GetFiles((string)item.Tag)); }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
                if (uin != null) _txtUin.Text = uin;
            }
            UpdateUsbButtons();
        }

        private async Task PrepareUsbAsync()
        {
            var item = _cmbUsb.SelectedItem as ComboBoxItem;
            if (item == null || item.Tag == null || _isBusy) return;
            string root = (string)item.Tag;
            string uin = _txtUin.Text;
            var di = new DriveInfo(root);
            string err = di.IsReady
                ? UsbUpdate.CheckDriveRules(di.DriveType == DriveType.Removable, di.DriveFormat, di.AvailableFreeSpace)
                : "The USB stick is not ready; insert it and click Refresh.";
            if (err != null) { ShowUsb(err, false, true); return; }

            SetBusy(true, "Preparing the update USB...");
            ShowUsb("Preparing the update USB...", true, true);
            err = await Task.Run(() => UsbUpdate.Prepare(UsbUpdate.ProdHost, uin, root, DownloadsDir(), DesktopDir(),
                UsbUpdate.FirmwareSize, m => ShowUsb(m, true), Log));
            ShowUsb(err ?? UsbDoneText, err == null, true);
            SetBusy(false, err == null ? "Update USB is ready." : "The update USB could not be prepared.");
        }

        private async Task LicenseOnlyAsync()
        {
            string uin = _txtUin.Text;
            SetBusy(true, "Downloading license...");
            string err = null;
            byte[] key = await Task.Run(() => UsbUpdate.FetchLicense(UsbUpdate.ProdHost, uin, out err));
            if (key != null)
            {
                File.WriteAllBytes(Path.Combine(DesktopDir(), UsbUpdate.KeyFileName(uin)), key);
                ShowUsb("License file saved to the Desktop (.key).", true, true);
            }
            else ShowUsb(err, false, true);
            SetBusy(false, _lblStatus.Text);
        }

        private sealed class PortScanResult
        {
            public List<string> EspPorts = new List<string>();
            public List<string> OtherUsbPorts = new List<string>();
            public int HiddenBluetoothCount = 0;
        }

        private static PortScanResult ScanUsbPorts()
        {
            var res = new PortScanResult();
            var seenComs = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            try
            {
                using (var searcher = new ManagementObjectSearcher("SELECT Name, PNPDeviceID FROM Win32_PnPEntity WHERE Name LIKE '%(COM%'"))
                {
                    foreach (var obj in searcher.Get())
                    {
                        var name = obj["Name"] as string;
                        var pnp = (obj["PNPDeviceID"] as string) ?? "";
                        if (string.IsNullOrEmpty(name)) continue;

                        if (name.IndexOf("Bluetooth", StringComparison.OrdinalIgnoreCase) >= 0 ||
                            pnp.IndexOf("BTHENUM", StringComparison.OrdinalIgnoreCase) >= 0)
                        {
                            res.HiddenBluetoothCount++;
                            continue;
                        }

                        var m = Regex.Match(name.ToUpper(), @"COM\d+");
                        if (m.Success) seenComs.Add(m.Value);

                        string pnpU = pnp.ToUpperInvariant();
                        bool isEspChip =
                            pnpU.Contains("VID_303A") ||
                            pnpU.Contains("VID_10C4") ||
                            pnpU.Contains("VID_1A86") ||
                            pnpU.Contains("VID_0403") ||
                            name.IndexOf("ESP32", StringComparison.OrdinalIgnoreCase) >= 0 ||
                            name.IndexOf("JTAG", StringComparison.OrdinalIgnoreCase) >= 0 ||
                            name.IndexOf("CP210", StringComparison.OrdinalIgnoreCase) >= 0 ||
                            name.IndexOf("CH34", StringComparison.OrdinalIgnoreCase) >= 0 ||
                            name.IndexOf("CH910", StringComparison.OrdinalIgnoreCase) >= 0 ||
                            name.IndexOf("USB Serial", StringComparison.OrdinalIgnoreCase) >= 0;

                        if (isEspChip)
                        {
                            string label = pnpU.Contains("VID_303A") && name.IndexOf("ESP32", StringComparison.OrdinalIgnoreCase) < 0
                                ? "ESP32-S3 USB — " + name
                                : name;
                            res.EspPorts.Add(label);
                        }
                        else
                        {
                            res.OtherUsbPorts.Add(name);
                        }
                    }
                }
            }
            catch
            {
                foreach (var p in SerialPort.GetPortNames())
                {
                    if (!seenComs.Contains(p)) res.OtherUsbPorts.Add(p);
                }
            }

            return res;
        }

        private async Task RefreshPortsAsync(bool forceUi)
        {
            if (_scanningPorts) return;
            _scanningPorts = true;
            try
            {
                var scan = await Task.Run(() => ScanUsbPorts());
                var allUsb = new List<string>();
                allUsb.AddRange(scan.EspPorts);
                allUsb.AddRange(scan.OtherUsbPorts);

                string sig = string.Join("|", allUsb) + "#BT=" + scan.HiddenBluetoothCount;
                if (!forceUi && sig == _lastPortSig) return;
                _lastPortSig = sig;

                _win.Dispatcher.Invoke(() =>
                {
                    if (_cmbPorts.IsDropDownOpen && !forceUi) return;

                    string prevText = _cmbPorts.Text;
                    _cmbPorts.Items.Clear();
                    foreach (var u in allUsb) _cmbPorts.Items.Add(u);

                    if (allUsb.Count > 0)
                    {
                        _hasDetectedUsbPort = true;
                        int keepIdx = allUsb.IndexOf(prevText);
                        _cmbPorts.SelectedIndex = keepIdx >= 0 ? keepIdx : 0;

                        _espBanner.Background = new SolidColorBrush(Color.FromRgb(240, 253, 244));
                        _espBanner.BorderBrush = new SolidColorBrush(Color.FromRgb(187, 247, 208));
                        _lblEspBanner.Foreground = new SolidColorBrush(Color.FromRgb(22, 101, 52));
                        _lblEspBanner.Text = scan.EspPorts.Count > 0
                            ? "✓ ESP32-S3 automatically detected and selected: " + allUsb[0]
                            : "✓ USB serial port automatically detected: " + allUsb[0];

                        _lblFlashMsg.Text = "Board ready — click 'Flash ESP32-S3 Board' to proceed.";
                        _lblFlashMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
                    }
                    else
                    {
                        bool userTypedManual = !_hasDetectedUsbPort && Regex.IsMatch(ExtractCom(prevText), @"^COM\d+$");
                        _hasDetectedUsbPort = false;
                        if (!userTypedManual) _cmbPorts.Text = "";

                        _espBanner.Background = new SolidColorBrush(Color.FromRgb(251, 248, 241));
                        _espBanner.BorderBrush = new SolidColorBrush(Color.FromRgb(227, 212, 183));
                        _lblEspBanner.Foreground = new SolidColorBrush(Color.FromRgb(146, 64, 14));
                        _lblEspBanner.Text = "● Waiting for ESP32-S3 (auto-scanning)... Plug the board in with a data-capable USB cable and it will be detected immediately.";

                        _lblFlashMsg.Text = scan.HiddenBluetoothCount > 0
                            ? string.Format("{0} Bluetooth COM port(s) automatically hidden. Plug in your board via USB and it will be selected here immediately.", scan.HiddenBluetoothCount)
                            : "The port will be selected automatically once plugged in, or you can type a COM port manually.";
                        _lblFlashMsg.Foreground = new SolidColorBrush(Color.FromRgb(100, 110, 125));
                    }

                    UpdateFlashButtonState();
                });
            }
            finally
            {
                _scanningPorts = false;
            }
        }

        private string ExtractCom(string raw)
        {
            var m = Regex.Match((raw ?? "").ToUpper(), @"COM\d+");
            return m.Success ? m.Value : (raw ?? "").Trim().ToUpper();
        }

        private async Task FlashEspAsync()
        {
            if (_isBusy) return;
            string com = ExtractCom(_cmbPorts.Text);
            if (string.IsNullOrEmpty(com))
            {
                MessageBox.Show("Please select a valid COM port.", "Warning", MessageBoxButton.OK, MessageBoxImage.Warning);
                return;
            }

            string openMyNacDir = Path.Combine(_pkgRoot, "open-my-nac");
            if (!File.Exists(Path.Combine(openMyNacDir, "prebuilt", "open-my-nac.bin")))
            {
                MessageBox.Show("open-my-nac\\prebuilt\\open-my-nac.bin was not found!", "Error", MessageBoxButton.OK, MessageBoxImage.Error);
                return;
            }

            SetBusy(true, "Flashing ESP32-S3 board (" + com + ")...");
            _lblFlashMsg.Text = "Flashing in progress, please do not unplug the USB cable...";
            _lblFlashMsg.Foreground = new SolidColorBrush(Color.FromRgb(158, 118, 54));

            try
            {
                if (await RunCmdAsync("python", "--version", _pkgRoot) != 0)
                {
                    _lblFlashMsg.Text = "Python is not installed! Install Python from the opened page (check 'Add to PATH') and try again.";
                    SetStatus("Python was not found.");
                    _lblFlashMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (MessageBox.Show("Python was not found on this PC. Open the official download page?", "Python Required", MessageBoxButton.YesNo, MessageBoxImage.Information) == MessageBoxResult.Yes)
                        Process.Start("https://www.python.org/downloads/");
                    return;
                }

                if (await RunCmdAsync("python", "-m esptool --after watchdog_reset version", _pkgRoot) != 0)
                {
                    SetStatus("Installing esptool automatically...");
                    if (await RunCmdAsync("python", "-m pip install \"esptool>=4.9,<6\"", _pkgRoot) != 0)
                    {
                        _lblFlashMsg.Text = "Failed to install esptool. Please check your internet connection.";
                        SetStatus("Failed to install esptool.");
                        _lblFlashMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                        return;
                    }
                }

                string args = string.Format(
                    "-m esptool --chip esp32s3 -p {0} -b 460800 --before default_reset --after watchdog_reset write_flash " +
                    "0x0 prebuilt/bootloader.bin 0x8000 prebuilt/partition-table.bin 0xf000 prebuilt/ota_data_initial.bin 0x20000 prebuilt/open-my-nac.bin", com);

                int rc = await RunCmdAsync("python", args, openMyNacDir);
                if (rc == 0)
                {
                    _lblFlashMsg.Text = "Success! Your ESP32-S3 board is ready. Click 'Next' to connect to your vehicle.";
                    _lblFlashMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
                    SetStatus("ESP32-S3 flashed successfully.");
                    UnlockStep(2);
                }
                else
                {
                    _lblFlashMsg.Text = "Flashing failed. Check your USB cable or follow the BOOT+RESET tip below and try again.";
                    SetStatus("ESP32-S3 flashing failed.");
                    _lblFlashMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (!_logOpen) ToggleLog();
                }
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        // Only a dotted IPv4 address gets through; the canonical form is what reaches ssh.
        private static string ParseIpv4(string raw)
        {
            IPAddress ip;
            if (IPAddress.TryParse((raw ?? "").Trim(), out ip) && ip.AddressFamily == AddressFamily.InterNetwork)
                return ip.ToString();
            return null;
        }

        private static HashSet<string> GetLocalIpv4s()
        {
            var set = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            try
            {
                foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
                {
                    if (ni.OperationalStatus != OperationalStatus.Up) continue;
                    foreach (var ua in ni.GetIPProperties().UnicastAddresses)
                    {
                        if (ua.Address.AddressFamily == AddressFamily.InterNetwork)
                            set.Add(ua.Address.ToString());
                    }
                }
            }
            catch { }
            return set;
        }

        private static bool ProbeSshBanner(string ip, int timeoutMs)
        {
            try
            {
                using (var client = new TcpClient())
                {
                    var ar = client.BeginConnect(ip, 22, null, null);
                    if (!ar.AsyncWaitHandle.WaitOne(timeoutMs)) return false;
                    client.EndConnect(ar);
                    client.ReceiveTimeout = timeoutMs;
                    var stream = client.GetStream();
                    var buf = new byte[16];
                    int n = stream.Read(buf, 0, buf.Length);
                    if (n >= 4)
                    {
                        string s = Encoding.ASCII.GetString(buf, 0, n);
                        return s.StartsWith("SSH-");
                    }
                }
            }
            catch { }
            return false;
        }

        // Tries the IP in the box, then scans 192.168.4.2-15. The first NAC that accepts an SSH login is written to the box.
        // Returns "TEMIZ" (clean) / "MODLU" (modded), as nac/yedek.sh prints them; null without a connection.
        private async Task<string> ConnectNacAsync()
        {
            string preferred = ParseIpv4(_txtIp.Text);
            List<string> hits = await Task.Run(() =>
            {
                var localIps = GetLocalIpv4s();
                var candidates = new List<string>();
                if (!string.IsNullOrEmpty(preferred)) candidates.Add(preferred);
                for (int i = 2; i <= 15; i++)
                {
                    string ip = "192.168.4." + i;
                    if (!candidates.Contains(ip)) candidates.Add(ip);
                }
                candidates.RemoveAll(c => localIps.Contains(c));

                // Parallel TCP port 22 (SSH banner) scan (~1 s)
                var tasks = new List<Task<string>>();
                foreach (var c in candidates)
                {
                    string target = c;
                    tasks.Add(Task.Run(() => ProbeSshBanner(target, 1100) ? target : null));
                }
                Task.WaitAll(tasks.ToArray());
                var found = new List<string>();
                foreach (var t in tasks) if (!string.IsNullOrEmpty(t.Result)) found.Add(t.Result);
                return found;
            });

            string scriptPath = Path.Combine(_pkgRoot, @"nac\yedek.sh");
            if (!File.Exists(scriptPath))
            {
                MessageBox.Show("nac\\yedek.sh was not found.", "Error", MessageBoxButton.OK, MessageBoxImage.Error);
                return null;
            }
            string script = File.ReadAllText(scriptPath);
            string tmp = Path.GetTempFileName();
            try
            {
                foreach (string ip in hits)
                {
                    Log("Trying SSH login: root@" + ip);
                    if (await RunSshPipeToFileAsync(ip, script, tmp, "sh -s durum") != 0) continue;
                    string state = File.ReadAllText(tmp).Trim();
                    if (state != "TEMIZ" && state != "MODLU") continue;
                    _txtIp.Text = ip;
                    Log("[OK] Logged in to NAC over SSH: " + ip + " (" + state + ")");
                    return state;
                }
            }
            finally
            {
                try { File.Delete(tmp); } catch { }
            }
            return null;
        }

        private async Task TestPingAsync()
        {
            if (_isBusy) return;
            string preferred = _txtIp.Text.Trim();
            SetBusy(true, "Auto-scanning OPEN-MY-NAC network (192.168.4.2–15)...");
            _lblPingMsg.Text = "Finding the vehicle and verifying SSH login (192.168.4.2–15)...";
            _lblPingMsg.Foreground = new SolidColorBrush(Color.FromRgb(158, 118, 54));
            try
            {
                if (await ConnectNacAsync() != null)
                {
                    string ip = _txtIp.Text;
                    _lblPingMsg.Text = ip != preferred
                        ? "✓ Vehicle found at a different IP: " + ip + " (box updated, SSH login verified). Click 'Next'."
                        : "✓ Logged in to the vehicle over SSH (" + ip + "). Click 'Next' to continue.";
                    _lblPingMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
                    SetStatus("Vehicle connection verified: " + ip);
                    UnlockStep(3);
                }
                else
                {
                    _lblPingMsg.Text = "Could not log in over SSH (tried 192.168.4.2–15). Make sure you are on the 'OPEN-MY-NAC' Wi-Fi network and the ESP32 LED is solid green.";
                    _lblPingMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    SetStatus("Vehicle not found.");
                }
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        private string SshOpts()
        {
            return "-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedKeyTypes=+ssh-rsa -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10";
        }

        private void SetModSelection(bool m03, bool m05, bool m06, bool m10, bool m07, bool phoneBtn, bool pinch, bool volume, bool aa)
        {
            _chkMod03.IsChecked = m03;
            _chkMod05.IsChecked = m05;
            _chkMod06.IsChecked = m06;
            _chkMod10.IsChecked = m10;
            _chkMod07.IsChecked = m07;
            _chkPhoneBtn.IsChecked = phoneBtn;
            _chkPinch.IsChecked = pinch;
            _chkVolume.IsChecked = volume;
            _chkAA.IsChecked = aa;
        }

        private List<string> GetSelectedModCodes()
        {
            var list = new List<string>();
            if (_chkAA.IsChecked == true) list.Add("aa");
            if (_chkMod03.IsChecked == true) list.Add("03");
            if (_chkMod05.IsChecked == true) list.Add("05");
            if (_chkMod06.IsChecked == true) list.Add("06");
            if (_chkMod10.IsChecked == true) list.Add("10");
            if (_chkMod07.IsChecked == true) list.Add("07");
            if (_chkPhoneBtn.IsChecked == true) list.Add("phonebtn");
            if (_chkPinch.IsChecked == true) list.Add("pinch");
            if (_chkVolume.IsChecked == true) list.Add("volume");
            return list;
        }

        private List<string> GetSelectedModNames()
        {
            var list = new List<string>();
            if (_chkMod03.IsChecked == true) list.Add("• 12\" Full-Screen CarPlay / AA (1760×720)");
            if (_chkMod05.IsChecked == true) list.Add("• 49 Hz Smooth UI & Fast Touch");
            if (_chkMod06.IsChecked == true) list.Add("• Diamond Cluster Map (344×344) & Turn-by-Turn");
            if (_chkMod10.IsChecked == true) list.Add("• Left Cluster Media & Live Album Art");
            if (_chkMod07.IsChecked == true) list.Add("• System Debloat");
            if (_chkPhoneBtn.IsChecked == true) list.Add("• Physical Phone Button → CarPlay Dashboard");
            if (_chkPinch.IsChecked == true) list.Add("• CarPlay Pinch-to-Zoom (1760×720)");
            if (_chkVolume.IsChecked == true) list.Add("• DS 7 v2 Smoked Glass & Diamond Volume Bar");
            if (_chkAA.IsChecked == true) list.Add("• Android Auto Auto-Start & Cluster Text");
            return list;
        }

        private async Task FullMultimediaBackupAsync()
        {
            if (_isBusy) return;
            if (MessageBox.Show(
                "The vehicle's multimedia system files will be backed up in read-only mode.\n\n" +
                "• No system files are changed on the vehicle.\n" +
                "• Personal data (contacts, GPS, passwords) is NEVER collected.\n" +
                "• Duration: about 1–2 minutes | Output: DS7-Backup-....tar.gz on your Desktop\n\n" +
                "Start now?",
                "Multimedia Backup", MessageBoxButton.YesNo, MessageBoxImage.Question) != MessageBoxResult.Yes) return;

            SetBusy(true, "Connecting to vehicle...");
            if (!_logOpen) ToggleLog();
            try
            {
                string state = await ConnectNacAsync();
                if (state == null) { ShowInstallError("Could not log in to the vehicle over SSH. Check your OPEN-MY-NAC Wi-Fi connection."); return; }
                SetStatus("Taking backup (" + _txtIp.Text + ")...");
                string f = await BackupAsync(state == "TEMIZ" ? "CLEAN" : "MODDED");
                if (f == null) { ShowInstallError("Backup failed. See the Technical Log."); return; }
                _lblInstallMsg.Text = "✓ Backup saved to Desktop: " + Path.GetFileName(f);
                _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
                SetStatus("Backup ready: " + Path.GetFileName(f));
                try { Process.Start("explorer.exe", "/select,\"" + f + "\""); } catch { }
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        private void ShowInstallError(string msg)
        {
            _lblInstallMsg.Text = msg;
            _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
            SetStatus(msg);
            if (!_logOpen) ToggleLog();
        }

        // Saves the backup to the Desktop and verifies the archive to its end. Returns the path, or null on failure.
        private async Task<string> BackupAsync(string label)
        {
            string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            string final = Path.Combine(desktop, "DS7-Backup-" + label + "-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".tar.gz");
            string part = final + ".part";
            string scriptPath = Path.Combine(_pkgRoot, @"nac\yedek.sh");
            if (!File.Exists(scriptPath)) { Log("[ERROR] nac\\yedek.sh was not found."); return null; }
            string script = File.ReadAllText(scriptPath);
            Log("Taking backup: " + Path.GetFileName(final));
            try
            {
                int rc = await RunSshPipeToFileAsync(_txtIp.Text.Trim(), script, part, "sh -s");
                if (rc != 0) { Log("[ERROR] Backup did not finish (code " + rc + ")."); return null; }
                await Task.Run(() =>
                {
                    // .NET accepts a truncated gzip silently: compare the unpacked size with the one in the last 4 bytes
                    using (var fs = File.OpenRead(part))
                    {
                        var tail = new byte[4];
                        fs.Seek(-4, SeekOrigin.End);
                        fs.Read(tail, 0, 4);
                        fs.Position = 0;
                        uint total = 0;
                        var buf = new byte[1 << 20];
                        using (var gz = new GZipStream(fs, CompressionMode.Decompress))
                        {
                            int n;
                            while ((n = gz.Read(buf, 0, buf.Length)) > 0) total = unchecked(total + (uint)n);
                        }
                        if (total != BitConverter.ToUInt32(tail, 0)) throw new InvalidDataException("archive is truncated");
                    }
                    string[] missing = MissingBackupFiles(part);
                    if (missing.Length > 0) throw new InvalidDataException("required files missing: " + string.Join(", ", missing));
                });
                File.Move(part, final);
                Log(string.Format("[DONE] {0} ({1:0.0} MB)", final, new FileInfo(final).Length / 1048576.0));
                return final;
            }
            catch (Exception ex)
            {
                Log("[ERROR] Backup is corrupt or could not be written: " + ex.Message);
                return null;
            }
            finally
            {
                try { File.Delete(part); } catch { }
            }
        }

        private static readonly string[] RequiredBackupFiles =
        {
            "usr/bin/conn_DigitalIPodOut",
            "usr/bin/conn_AndroidAutoProjection.out",
            "usr/bin/ExportController",
            "usr/bin/ExportProtocol",
            "usr/lib/libiap.so",
            "usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0",
            "usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0"
        };

        // Walks the tar inside a .tar.gz (ustar + GNU 'L' long names). Returns the required files that are missing or empty.
        // Throws InvalidDataException on a truncated or malformed archive (.NET gzip does not always report truncation).
        private static string[] MissingBackupFiles(string gzPath)
        {
            var found = new HashSet<string>();
            bool sawEnd = false;
            using (var fs = File.OpenRead(gzPath))
            using (var gz = new GZipStream(fs, CompressionMode.Decompress))
            {
                var hdr = new byte[512];
                string longName = null;
                while (true)
                {
                    int n = ReadFully(gz, hdr, 512);
                    if (n == 0) break;
                    if (n < 512) throw new InvalidDataException("tar header truncated");
                    if (Array.TrueForAll(hdr, b => b == 0)) { sawEnd = true; break; }

                    long size = ParseTarOctal(hdr, 124, 12);
                    byte type = hdr[156];
                    long padded = (size + 511) / 512 * 512;
                    if (type == 'L')
                    {
                        if (padded > 4096) throw new InvalidDataException("tar long name too big");
                        var nameBuf = new byte[(int)padded];
                        if (ReadFully(gz, nameBuf, nameBuf.Length) != nameBuf.Length) throw new InvalidDataException("tar data truncated");
                        longName = ReadTarString(nameBuf, 0, (int)size);
                        continue;
                    }

                    string name = longName;
                    longName = null;
                    if (name == null)
                    {
                        name = ReadTarString(hdr, 0, 100);
                        bool ustar = hdr[257] == 'u' && hdr[258] == 's' && hdr[259] == 't' && hdr[260] == 'a' && hdr[261] == 'r' && hdr[262] == 0;
                        if (ustar && hdr[345] != 0) name = ReadTarString(hdr, 345, 155) + "/" + name;
                    }
                    if (name.StartsWith("./")) name = name.Substring(2);
                    if ((type == '0' || type == 0) && size > 0) found.Add(name);

                    if (SkipFully(gz, padded) != padded) throw new InvalidDataException("tar data truncated");
                }
            }
            if (!sawEnd) throw new InvalidDataException("tar has no end-of-archive block (truncated)");
            var missing = new List<string>();
            foreach (string need in RequiredBackupFiles) if (!found.Contains(need)) missing.Add(need);
            return missing.ToArray();
        }

        private static int ReadFully(Stream s, byte[] buf, int count)
        {
            int total = 0;
            while (total < count)
            {
                int r = s.Read(buf, total, count - total);
                if (r == 0) break;
                total += r;
            }
            return total;
        }

        private static long SkipFully(Stream s, long count)
        {
            var junk = new byte[8192];
            long total = 0;
            while (total < count)
            {
                int r = s.Read(junk, 0, (int)Math.Min(junk.Length, count - total));
                if (r == 0) break;
                total += r;
            }
            return total;
        }

        private static long ParseTarOctal(byte[] b, int off, int len)
        {
            long v = 0;
            for (int i = off; i < off + len; i++)
            {
                byte c = b[i];
                if (c >= '0' && c <= '7') v = v * 8 + (c - '0');
                else if (c == 0 || c == ' ') { if (v > 0) break; }
                else throw new InvalidDataException("bad tar number field");
            }
            return v;
        }

        private static string ReadTarString(byte[] b, int off, int len)
        {
            int end = off;
            while (end < off + len && b[end] != 0) end++;
            return Encoding.UTF8.GetString(b, off, end - off);
        }

        private Task<int> RunSshPipeToFileAsync(string ip, string script, string outFile, string remoteCmd)
        {
            return RunSshPipeToFileAsync(ip, Encoding.UTF8.GetBytes(script), outFile, remoteCmd);
        }

        private Task<int> RunSshPipeToFileAsync(string ip, byte[] stdinBytes, string outFile, string remoteCmd)
        {
            return Task.Run(() =>
            {
                try
                {
                    var psi = new ProcessStartInfo
                    {
                        FileName = "ssh",
                        Arguments = string.Format("{0} -o BatchMode=yes -o ServerAliveInterval=5 root@{1} \"{2}\"", SshOpts(), ip, remoteCmd),
                        WorkingDirectory = _pkgRoot,
                        UseShellExecute = false,
                        RedirectStandardInput = true,
                        RedirectStandardOutput = true,
                        RedirectStandardError = true,
                        CreateNoWindow = true
                    };
                    using (var p = new Process { StartInfo = psi })
                    {
                        p.ErrorDataReceived += (s, e) => { if (!string.IsNullOrEmpty(e.Data)) Log(e.Data); };
                        p.Start();
                        p.BeginErrorReadLine();
                        p.StandardInput.BaseStream.Write(stdinBytes, 0, stdinBytes.Length);
                        p.StandardInput.BaseStream.Flush();
                        p.StandardInput.Close();
                        using (var fs = File.Create(outFile))
                        {
                            p.StandardOutput.BaseStream.CopyTo(fs);
                        }
                        p.WaitForExit();
                        return p.ExitCode;
                    }
                }
                catch (Exception ex)
                {
                    Log("[ERROR] " + ex.Message);
                    return -1;
                }
            });
        }

        private async Task CheckHealthAsync()
        {
            if (_isBusy) return;
            SetBusy(true, "Connecting to vehicle...");
            if (!_logOpen) ToggleLog();
            try
            {
                string durumPath = Path.Combine(_pkgRoot, @"nac\durum.sh");
                if (!File.Exists(durumPath))
                {
                    MessageBox.Show("nac\\durum.sh was not found.", "Error", MessageBoxButton.OK, MessageBoxImage.Error);
                    SetStatus("nac\\durum.sh was not found.");
                    return;
                }

                string state = await ConnectNacAsync();
                if (state == null) { ShowInstallError("Could not log in to the vehicle over SSH. Check your OPEN-MY-NAC Wi-Fi connection."); return; }
                string ip = _txtIp.Text.Trim();
                SetStatus("Running vehicle health & status check (" + ip + ")...");

                // The script goes over stdin (no cmd.exe command line); its output is written to a temp file, then to the log.
                string outFile = Path.GetTempFileName();
                try
                {
                    int rc = await RunSshPipeToFileAsync(ip, File.ReadAllText(durumPath), outFile, "sh -s");
                    if (rc == 0)
                    {
                        foreach (string line in File.ReadAllLines(outFile)) Log(line);
                        _lblInstallMsg.Text = "Health check complete! Detailed summary is shown in the Technical Log below.";
                        _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
                        SetStatus("Health check complete (read-only).");
                    }
                    else
                    {
                        ShowInstallError("Health check failed (ssh code " + rc + "). Technical Log opened for details.");
                    }
                }
                finally
                {
                    try { File.Delete(outFile); } catch { }
                }
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        private async Task InstallAsync()
        {
            if (_isBusy) return;
            var codes = GetSelectedModCodes();
            if (codes.Count == 0)
            {
                MessageBox.Show("Please select at least one module to install.", "Selection Required", MessageBoxButton.OK, MessageBoxImage.Warning);
                return;
            }

            string onlyArg = string.Join(",", codes);
            string phoneArg = _chkAA.IsChecked == true ? "--phone=both" : "--phone=iphone";

            var q = MessageBox.Show(
                "The following selected modules will be installed on your vehicle:\n\n" +
                string.Join("\n", GetSelectedModNames()) + "\n\n" +
                "A backup is saved to your Desktop before and after installation (mandatory, about 2–4 minutes in total).\n" +
                "The car screen restarts by itself when installation finishes.\n" +
                "Proceed with installation?", "Confirm Installation (v2.1)", MessageBoxButton.YesNo, MessageBoxImage.Question);
            if (q != MessageBoxResult.Yes) return;

            SetBusy(true, "Starting installation...");
            _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(158, 118, 54));

            try
            {
                _lblInstallMsg.Text = "1/5 — Connecting (finding the IP, verifying SSH login)...";
                string state = await ConnectNacAsync();
                if (state == null)
                {
                    ShowInstallError("Could not log in to the vehicle over SSH. Check your OPEN-MY-NAC Wi-Fi connection. Nothing was changed on the vehicle.");
                    return;
                }
                string ip = _txtIp.Text.Trim();

                _lblInstallMsg.Text = "2/5 — Taking the pre-install backup (1–2 minutes)...";
                string once = await BackupAsync(state == "TEMIZ" ? "1-CLEAN" : "1-ALREADY-MODDED");
                if (once == null)
                {
                    ShowInstallError("The pre-install backup failed, so installation was not started. Nothing was changed on the vehicle.");
                    return;
                }

                _lblInstallMsg.Text = "3/5 — Uploading package files to vehicle...";
                if (!await UploadNacPackageAsync(ip))
                {
                    _lblInstallMsg.Text = "An error occurred while uploading files to the vehicle.";
                    SetStatus("An error occurred while uploading files to the vehicle.");
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (!_logOpen) ToggleLog();
                    return;
                }

                _lblInstallMsg.Text = "4/5 — Installing selected modules on vehicle (1–2 minutes)...";
                int rc = await RunCmdAsync("ssh", string.Format("{0} root@{1} \"sh /tmp/ds7v2/nac/kur.sh {2} --only={3} --no-reboot\"", SshOpts(), ip, phoneArg, onlyArg), _pkgRoot);
                if (rc == 0)
                {
                    _lblInstallMsg.Text = "5/5 — Taking the post-install backup (1–2 minutes)...";
                    bool postOk = await BackupAsync("2-MODDED") != null;
                    _btnReboot.Visibility = Visibility.Visible;
                    await RebootNacAsync(ip, (postOk ? "Both backups are on your Desktop. " : "WARNING: the post-install backup failed, retry with 'Backup Multimedia'. ") + "Selected modules installed successfully! ");
                }
                else
                {
                    _lblInstallMsg.Text = "An error occurred during installation. Technical Log opened for details.";
                    SetStatus("Installation failed.");
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (!_logOpen) ToggleLog();
                }
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        // Copies nac/ to the vehicle's /tmp/ds7v2. False if either step fails; the remote script must then not run.
        private async Task<bool> UploadNacPackageAsync(string ip)
        {
            // The NAC has no scp and the old scp in Windows 10 cannot use sftp, so the folder goes as a tar like on the Mac. Full path: a GNU tar in PATH would read "C:" as a remote host.
            string tar = Path.Combine(Environment.SystemDirectory, "tar.exe");
            string tmp = Path.GetTempFileName();
            try
            {
                if (await RunCmdAsync(tar, "-czf \"" + tmp + "\" nac", _pkgRoot) != 0) return false;
                return await RunSshPipeToFileAsync(ip, File.ReadAllBytes(tmp), Path.GetTempPath() + "ds7-nac-out.txt",
                    "rm -rf /tmp/ds7v2 && mkdir -p /tmp/ds7v2 && tar -xzf - -C /tmp/ds7v2") == 0;
            }
            finally
            {
                try { File.Delete(tmp); File.Delete(Path.GetTempPath() + "ds7-nac-out.txt"); } catch { }
            }
        }

        private async Task UninstallSelectedAsync()
        {
            if (_isBusy) return;
            var codes = GetSelectedModCodes();
            if (codes.Count == 0)
            {
                MessageBox.Show("Please select at least one module to uninstall (restore to factory).", "Selection Required", MessageBoxButton.OK, MessageBoxImage.Warning);
                return;
            }

            string onlyArg = string.Join(",", codes);
            if (MessageBox.Show(
                "The following selected modules will be removed from your vehicle (" + _txtIp.Text.Trim() + ") and restored to factory defaults:\n\n" +
                string.Join("\n", GetSelectedModNames()) + "\n\nThe car screen restarts by itself when the removal is done. Continue?",
                "Uninstall Selected Modules", MessageBoxButton.YesNo, MessageBoxImage.Warning) != MessageBoxResult.Yes) return;

            SetBusy(true, "Connecting to vehicle...");
            _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(180, 83, 9));
            _lblInstallMsg.Text = "Uninstalling selected modules...";
            try
            {
                string state = await ConnectNacAsync();
                if (state == null) { ShowInstallError("Could not log in to the vehicle over SSH. Check your OPEN-MY-NAC Wi-Fi connection. Nothing was changed on the vehicle."); return; }
                string ip = _txtIp.Text.Trim();
                await RemoveAndRebootAsync(ip, onlyArg);
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        // Sends the reboot, then verifies the unit's SSH port went down (90 s). Returns true on success.
        private async Task<bool> RebootNacAsync(string ip, string prefix)
        {
            SetStatus("Rebooting NAC unit...");
            _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(158, 118, 54));
            _lblInstallMsg.Text = prefix + "Rebooting NAC...";
            // ssh can hang while the NAC shuts down: do not wait for the command to end, watch the port at the same time.
            var cmd = RunCmdAsync("ssh", string.Format("{0} -o ServerAliveInterval=5 root@{1} \"sync; export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/run/dbus/system_bus_socket; /sbin/reboot\"", SshOpts(), ip), _pkgRoot);
            await Task.WhenAny(cmd, Task.Delay(2000));
            int fails = 0;
            bool down = false;
            for (int i = 0; i < 45 && !down; i++)
            {
                // 255 (Windows OpenSSH: -1) = ssh connection dropped, which is normal when the unit reboots during the session.
                int rc = cmd.IsCompleted ? cmd.Result : 0;
                if (rc != 0 && rc != 255 && rc != -1)
                {
                    ShowInstallError(prefix + "Reboot command failed (ssh code " + rc + "). Hold the car's phone button for 10 seconds.");
                    return false;
                }
                await Task.Delay(2000);
                bool up = await Task.Run(() => ProbeSshBanner(ip, 1500));
                fails = up ? 0 : fails + 1;
                down = fails >= 2;
            }
            if (!down)
            {
                ShowInstallError(prefix + "The unit did not restart. Hold the car's phone button for 10 seconds.");
                return false;
            }

            _lblInstallMsg.Text = prefix + "The unit is restarting; when the screen is back unplug the ESP32 board and connect your phone.";
            _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
            SetStatus("NAC restarted.");
            return true;
        }

        private async Task RebootAsync()
        {
            if (_isBusy) return;
            SetBusy(true, "Connecting to vehicle...");
            try
            {
                string state = await ConnectNacAsync();
                if (state == null) { ShowInstallError("Could not log in to the vehicle over SSH. Check your OPEN-MY-NAC Wi-Fi connection. Reboot was not sent."); return; }
                await RebootNacAsync(_txtIp.Text.Trim(), "");
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        // null: okunamadi
        private async Task<List<string>> ReadInstalledAsync(string ip)
        {
            string durumPath = Path.Combine(_pkgRoot, @"nac\durum.sh");
            if (!File.Exists(durumPath)) return null;
            string outFile = Path.GetTempFileName();
            try
            {
                if (await RunSshPipeToFileAsync(ip, File.ReadAllText(durumPath), outFile, "sh -s -- --kod") != 0) return null;
                var installed = new List<string>();
                int seen = 0;
                foreach (string line in File.ReadAllLines(outFile))
                {
                    Match m = Regex.Match(line, @"^MOD (\w+) ([01])$");
                    if (!m.Success) continue;
                    seen++;
                    if (m.Groups[2].Value == "1") installed.Add(m.Groups[1].Value);
                }
                return seen == 9 ? installed : null;
            }
            finally
            {
                try { File.Delete(outFile); } catch { }
            }
        }

        // Secim Tag'e yazilir: "" = tumu, "03,pinch" = secilenler
        private Window BuildResetDialog(ICollection<string> installed)
        {
            var panel = new StackPanel { Margin = new Thickness(24, 20, 24, 20) };
            var dlg = new Window
            {
                Title = "Factory Reset", Width = 540, SizeToContent = SizeToContent.Height, ResizeMode = ResizeMode.NoResize,
                WindowStartupLocation = WindowStartupLocation.CenterOwner, ShowInTaskbar = false,
                Background = _win.Background, FontFamily = _win.FontFamily, Content = panel
            };
            Func<string, double, string, TextBlock> text = (t, size, color) => new TextBlock
            {
                Text = t, FontSize = size, Foreground = (Brush)new BrushConverter().ConvertFromString(color), TextWrapping = TextWrapping.Wrap
            };
            var head = text("Modules installed on the car", 16, "#161B26");
            head.FontWeight = FontWeights.Bold;
            panel.Children.Add(head);
            var intro = text(installed.Count == 0 ? "No installed module was found. 'Remove All' can still clean up any leftovers. The car screen restarts by itself when the removal is done." : "Tick the ones you want to remove. The car screen restarts by itself when the removal is done.", 12.3, "#525B6C");
            intro.Margin = new Thickness(0, 6, 0, 14);
            panel.Children.Add(intro);

            var all = new Button { Name = "BtnFabAll", Content = "Remove All", Style = (Style)_win.FindResource("OutlineBtn"), Foreground = (Brush)new BrushConverter().ConvertFromString("#B91C1C"), BorderBrush = (Brush)new BrushConverter().ConvertFromString("#F1C5C5") };
            var sel = new Button { Name = "BtnFabSel", Content = "Remove Selected", Style = (Style)_win.FindResource("PrimaryBtn"), IsEnabled = false, Margin = new Thickness(8, 0, 0, 0) };
            var cancel = new Button { Name = "BtnFabCancel", Content = "Cancel", Style = (Style)_win.FindResource("OutlineBtn"), IsCancel = true, HorizontalAlignment = HorizontalAlignment.Left };
            foreach (var b in new[] { cancel, all, sel }) { b.Height = 38; b.Padding = new Thickness(18, 0, 18, 0); b.FontSize = 12.5; }

            var boxes = new Dictionary<string, CheckBox>();
            var why = text("Pinch-to-zoom depends on Fullscreen and Fast Touch, so it is removed with them.", 11.5, "#9E7636");
            why.Margin = new Thickness(22, -4, 0, 10);
            why.Visibility = Visibility.Collapsed;
            string[] codes = { "03", "05", "06", "10", "07", "phonebtn", "pinch", "volume", "aa" };
            CheckBox[] src = { _chkMod03, _chkMod05, _chkMod06, _chkMod10, _chkMod07, _chkPhoneBtn, _chkPinch, _chkVolume, _chkAA };
            bool ownPinch = false;
            RoutedEventHandler sync = (s, e) =>
            {
                CheckBox pinch;
                if (boxes.TryGetValue("pinch", out pinch))
                {
                    bool dep = (boxes.ContainsKey("03") && boxes["03"].IsChecked == true) || (boxes.ContainsKey("05") && boxes["05"].IsChecked == true);
                    if (dep && pinch.IsEnabled) { ownPinch = pinch.IsChecked == true; pinch.IsEnabled = false; pinch.IsChecked = true; }
                    else if (!dep && !pinch.IsEnabled) { pinch.IsEnabled = true; pinch.IsChecked = ownPinch; }
                    why.Visibility = dep ? Visibility.Visible : Visibility.Collapsed;
                }
                bool any = false;
                foreach (var b in boxes.Values) any |= b.IsChecked == true;
                sel.IsEnabled = any;
            };
            for (int i = 0; i < codes.Length; i++)
            {
                if (!installed.Contains(codes[i])) continue;
                var box = new CheckBox { Name = "Fab" + codes[i], Content = src[i].Content, FontSize = 12.5, FontWeight = FontWeights.SemiBold, Foreground = src[i].Foreground, Cursor = src[i].Cursor, Margin = new Thickness(0, 0, 0, 9) };
                box.Checked += sync;
                box.Unchecked += sync;
                boxes[codes[i]] = box;
                panel.Children.Add(box);
                if (codes[i] == "pinch") panel.Children.Add(why);
            }

            var right = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
            right.Children.Add(all);
            if (installed.Count > 0) right.Children.Add(sel);
            var bar = new Grid { Margin = new Thickness(0, 12, 0, 0) };
            bar.Children.Add(cancel);
            bar.Children.Add(right);
            panel.Children.Add(bar);

            sel.Click += (s, e) =>
            {
                var ticked = new List<string>();
                foreach (var kv in boxes) if (kv.Value.IsChecked == true) ticked.Add(kv.Key);
                dlg.Tag = string.Join(",", ticked);
                dlg.DialogResult = true;
            };
            all.Click += (s, e) =>
            {
                if (MessageBox.Show(dlg, "All DS 7 CarPlay & Cluster enhancements will be removed and the vehicle (" + _txtIp.Text.Trim() + ") will be restored to 100% factory state. The car screen restarts by itself.\n\nContinue?", "Factory Reset", MessageBoxButton.YesNo, MessageBoxImage.Warning) != MessageBoxResult.Yes) return;
                dlg.Tag = "";
                dlg.DialogResult = true;
            };
            return dlg;
        }

        private async Task UninstallAsync()
        {
            if (_isBusy) return;
            SetBusy(true, "Connecting to vehicle...");
            try
            {
                string state = await ConnectNacAsync();
                if (state == null) { ShowInstallError("Could not log in to the vehicle over SSH. Check your OPEN-MY-NAC Wi-Fi connection. Nothing was changed on the vehicle."); return; }
                string ip = _txtIp.Text.Trim();
                SetStatus("Reading installed modules (read-only)...");
                List<string> installed = await ReadInstalledAsync(ip);
                if (installed == null)
                {
                    ShowInstallError("Could not read the installed modules. Nothing was changed on the vehicle.");
                    MessageBox.Show("Could not read the installed modules. Nothing was changed on the vehicle.", "Error", MessageBoxButton.OK, MessageBoxImage.Error);
                    return;
                }
                SetStatus("Choose the modules to remove.");
                Window dlg = BuildResetDialog(installed);
                dlg.Owner = _win;
                if (dlg.ShowDialog() != true) { SetStatus("Cancelled. Nothing was changed on the vehicle."); return; }
                await RemoveAndRebootAsync(ip, (string)dlg.Tag);
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        // only "" = tumu. Kaldirma basarisizsa yeniden baslatma gonderilmez.
        private async Task RemoveAndRebootAsync(string ip, string only)
        {
            SetStatus("Removing modules...");
            _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(180, 83, 9));
            _lblInstallMsg.Text = "Removing modules...";
            if (!await UploadNacPackageAsync(ip))
            {
                ShowInstallError("Could not upload files to the vehicle (" + ip + "). The removal was not started.");
                return;
            }

            string arg = only.Length == 0 ? "" : "--only=" + only + " ";
            int rc = await RunCmdAsync("ssh", string.Format("{0} root@{1} \"sh /tmp/ds7v2/nac/kaldir.sh {2}--no-reboot\"", SshOpts(), ip, arg), _pkgRoot);
            if (rc != 0)
            {
                MessageBox.Show("Removal failed (kaldir.sh returned code " + rc + ").\nSee the Technical Log for details.", "Error", MessageBoxButton.OK, MessageBoxImage.Error);
                ShowInstallError("An error occurred during removal. Technical Log opened.");
                return;
            }
            if (await RebootNacAsync(ip, only.Length == 0 ? "All enhancements have been removed. " : "Selected modules restored to factory defaults. "))
                SetStatus(only.Length == 0 ? "Restored to factory state." : "Selected modules uninstalled.");
            else _btnReboot.Visibility = Visibility.Visible;
        }

        private void OpenLocal(string rel)
        {
            string full = Path.Combine(_pkgRoot, rel);
            if (File.Exists(full)) Process.Start(full);
            else MessageBox.Show("File not found:\n" + full, "Info", MessageBoxButton.OK, MessageBoxImage.Information);
        }

        private void SetBusy(bool busy, string msg)
        {
            _isBusy = busy;
            _win.Dispatcher.Invoke(() =>
            {
                _progress.Visibility = busy ? Visibility.Visible : Visibility.Collapsed;
                _lblStatus.Text = msg;
                UpdateFlashButtonState();
                _btnPing.IsEnabled = !busy;
                _btnInstall.IsEnabled = !busy;
                _btnUninstallSel.IsEnabled = !busy;
                ((Button)_win.FindName("BtnUninstallTop")).IsEnabled = !busy;
                _btnReboot.IsEnabled = !busy;
                _btnHealth.IsEnabled = !busy;
                _btnBackupFullTop.IsEnabled = !busy;
                _cmbUsb.IsEnabled = !busy;
                _btnUsbRefresh.IsEnabled = !busy;
                UpdateUsbButtons();
                _btnBack.IsEnabled = !busy;
                _btnNext.IsEnabled = !busy && (_step == 0 || _step < _maxUnlockedStep);
                UpdatePortWatcher();
            });
        }

        private void SetStatus(string msg)
        {
            _win.Dispatcher.Invoke(() => _lblStatus.Text = msg);
        }

        private void Log(string text)
        {
            if (string.IsNullOrEmpty(text)) return;
            _win.Dispatcher.Invoke(() =>
            {
                _txtLog.AppendText("[" + DateTime.Now.ToString("HH:mm:ss") + "] " + text + Environment.NewLine);
                _txtLog.ScrollToEnd();
            });
        }

        private Task<int> RunCmdAsync(string exe, string args, string workDir)
        {
            return Task.Run(() =>
            {
                Log("> " + exe + " " + args);
                try
                {
                    var psi = new ProcessStartInfo
                    {
                        FileName = exe,
                        Arguments = args,
                        WorkingDirectory = workDir,
                        UseShellExecute = false,
                        RedirectStandardOutput = true,
                        RedirectStandardError = true,
                        CreateNoWindow = true,
                        StandardOutputEncoding = Encoding.UTF8,
                        StandardErrorEncoding = Encoding.UTF8
                    };
                    using (var p = new Process { StartInfo = psi })
                    {
                        p.OutputDataReceived += (s, e) => { if (e.Data != null) Log(e.Data); };
                        p.ErrorDataReceived += (s, e) => { if (e.Data != null) Log(e.Data); };
                        p.Start();
                        p.BeginOutputReadLine();
                        p.BeginErrorReadLine();
                        p.WaitForExit();
                        return p.ExitCode;
                    }
                }
                catch (Exception ex)
                {
                    Log("[ERROR] " + ex.Message);
                    return -1;
                }
            });
        }

        private static string GetXaml()
        {
            return @"
<Window xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'
        xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'
        Title='DS 7 Crossback — CarPlay, AA &amp; Cluster Setup Wizard v2.1 (by ONEY)'
        Width='980' Height='735' MinWidth='940' MinHeight='705'
        WindowStartupLocation='CenterScreen'
        Background='#F6F4EF' FontFamily='Segoe UI'>
  <Window.Resources>
    <Style x:Key='PrimaryBtn' TargetType='Button'>
      <Setter Property='Background' Value='#9E7636'/>
      <Setter Property='Foreground' Value='White'/>
      <Setter Property='FontWeight' Value='SemiBold'/>
      <Setter Property='FontSize' Value='13.5'/>
      <Setter Property='Padding' Value='20,10'/>
      <Setter Property='Cursor' Value='Hand'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='Button'>
            <Border x:Name='bd' Background='{TemplateBinding Background}' CornerRadius='9' Padding='{TemplateBinding Padding}'>
              <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='bd' Property='Background' Value='#856129'/></Trigger>
              <Trigger Property='IsEnabled' Value='False'><Setter TargetName='bd' Property='Opacity' Value='0.45'/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key='OutlineBtn' TargetType='Button'>
      <Setter Property='Background' Value='White'/>
      <Setter Property='Foreground' Value='#7C5B26'/>
      <Setter Property='BorderBrush' Value='#D8CCB8'/>
      <Setter Property='FontWeight' Value='SemiBold'/>
      <Setter Property='FontSize' Value='12.5'/>
      <Setter Property='Padding' Value='14,8'/>
      <Setter Property='Cursor' Value='Hand'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='Button'>
            <Border x:Name='bd' Background='{TemplateBinding Background}' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='1' CornerRadius='8' Padding='{TemplateBinding Padding}'>
              <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='bd' Property='Background' Value='#FBF6EC'/></Trigger>
              <Trigger Property='IsEnabled' Value='False'><Setter TargetName='bd' Property='Opacity' Value='0.45'/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key='GhostBtn' TargetType='Button'>
      <Setter Property='Background' Value='Transparent'/>
      <Setter Property='Foreground' Value='#5A6475'/>
      <Setter Property='FontSize' Value='12'/>
      <Setter Property='Padding' Value='10,6'/>
      <Setter Property='Cursor' Value='Hand'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='Button'>
            <Border x:Name='bd' Background='{TemplateBinding Background}' CornerRadius='6' Padding='{TemplateBinding Padding}'>
              <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='bd' Property='Background' Value='#ECE8DF'/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <DockPanel>
    <!-- TOP HEADER -->
    <Border DockPanel.Dock='Top' Background='White' BorderBrush='#E6E1D6' BorderThickness='0,0,0,1' Padding='22,13'>
      <Grid>
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width='*'/>
          <ColumnDefinition Width='Auto'/>
        </Grid.ColumnDefinitions>
        <StackPanel Grid.Column='0' Orientation='Horizontal' VerticalAlignment='Center' Margin='0,0,16,0'>
          <!-- Vector DS Diamond Icon -->
          <Canvas Width='32' Height='32' Margin='0,0,12,0'>
            <Polygon Points='16,2 30,16 16,30 2,16' Fill='#FBF6EC' Stroke='#9E7636' StrokeThickness='2'/>
            <Polygon Points='16,8 24,16 16,24 8,16' Fill='#9E7636' Opacity='0.22'/>
          </Canvas>
          <StackPanel VerticalAlignment='Center'>
            <TextBlock Text='DS 7 Crossback — Setup Wizard v2.1' FontSize='15.5' FontWeight='Bold' Foreground='#161B26' TextTrimming='CharacterEllipsis'/>
            <TextBlock Text='By ONEY (Türkiye)  •  NAC Wave 4 (44.07.33.32)' FontSize='11.2' Foreground='#6B7280' Margin='0,2,0,0' TextTrimming='CharacterEllipsis'/>
          </StackPanel>
        </StackPanel>
        <StackPanel Grid.Column='1' Orientation='Horizontal' VerticalAlignment='Center'>
          <Button x:Name='BtnHealthTop' Content='Health Check' Style='{StaticResource OutlineBtn}' Padding='11,7' FontSize='11.8' Foreground='#15803D' BorderBrush='#BBF7D0' Margin='0,0,6,0'/>
          <Button x:Name='BtnBackupTop' Content='Backup Multimedia' Style='{StaticResource OutlineBtn}' Padding='11,7' FontSize='11.8' Margin='0,0,6,0' ToolTip='Saves a read-only backup of vehicle multimedia system/QML files to your Desktop'/>
          <Button x:Name='BtnPdf' Content='Guide' Style='{StaticResource OutlineBtn}' Padding='11,7' FontSize='11.8' Margin='0,0,6,0'/>
          <Button x:Name='BtnUninstallTop' Content='Factory Reset' Style='{StaticResource OutlineBtn}' Padding='11,7' FontSize='11.8' Foreground='#B91C1C' BorderBrush='#F1C5C5'/>
        </StackPanel>
      </Grid>
    </Border>

    <!-- STEPPER -->
    <Border DockPanel.Dock='Top' Background='#FAF8F4' BorderBrush='#E6E1D6' BorderThickness='0,0,0,1' Padding='28,12'>
      <Grid>
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width='*'/>
          <ColumnDefinition Width='*'/>
          <ColumnDefinition Width='*'/>
          <ColumnDefinition Width='*'/>
        </Grid.ColumnDefinitions>
        <StackPanel x:Name='StepBtn0' Grid.Column='0' Orientation='Horizontal' HorizontalAlignment='Center' Cursor='Hand'>
          <Border x:Name='Dot0' Width='26' Height='26' CornerRadius='13' Background='#9E7636' Margin='0,0,8,0'>
            <TextBlock Text='1' Foreground='White' FontWeight='Bold' FontSize='12' HorizontalAlignment='Center' VerticalAlignment='Center'/>
          </Border>
          <TextBlock x:Name='StepLbl0' Text='Firmware Check' VerticalAlignment='Center' FontSize='12.5'/>
        </StackPanel>
        <StackPanel x:Name='StepBtn1' Grid.Column='1' Orientation='Horizontal' HorizontalAlignment='Center' Cursor='Hand'>
          <Border x:Name='Dot1' Width='26' Height='26' CornerRadius='13' Background='#EBE7DE' Margin='0,0,8,0'>
            <TextBlock Text='2' Foreground='#78808E' FontWeight='Bold' FontSize='12' HorizontalAlignment='Center' VerticalAlignment='Center'/>
          </Border>
          <TextBlock x:Name='StepLbl1' Text='Prepare ESP32-S3' VerticalAlignment='Center' FontSize='12.5'/>
        </StackPanel>
        <StackPanel x:Name='StepBtn2' Grid.Column='2' Orientation='Horizontal' HorizontalAlignment='Center' Cursor='Hand'>
          <Border x:Name='Dot2' Width='26' Height='26' CornerRadius='13' Background='#EBE7DE' Margin='0,0,8,0'>
            <TextBlock Text='3' Foreground='#78808E' FontWeight='Bold' FontSize='12' HorizontalAlignment='Center' VerticalAlignment='Center'/>
          </Border>
          <TextBlock x:Name='StepLbl2' Text='Vehicle Connection' VerticalAlignment='Center' FontSize='12.5'/>
        </StackPanel>
        <StackPanel x:Name='StepBtn3' Grid.Column='3' Orientation='Horizontal' HorizontalAlignment='Center' Cursor='Hand'>
          <Border x:Name='Dot3' Width='26' Height='26' CornerRadius='13' Background='#EBE7DE' Margin='0,0,8,0'>
            <TextBlock Text='4' Foreground='#78808E' FontWeight='Bold' FontSize='12' HorizontalAlignment='Center' VerticalAlignment='Center'/>
          </Border>
          <TextBlock x:Name='StepLbl3' Text='Install' VerticalAlignment='Center' FontSize='12.5'/>
        </StackPanel>
      </Grid>
    </Border>

    <!-- BOTTOM BAR + COLLAPSIBLE TECHNICAL LOG -->
    <StackPanel DockPanel.Dock='Bottom'>
      <Border x:Name='LogDrawer' Visibility='Collapsed' Background='#181C24' Padding='14,10' Height='145'>
        <DockPanel>
          <DockPanel DockPanel.Dock='Top' Margin='0,0,0,6'>
            <TextBlock Text='Technical Operation Log' Foreground='#9CA3AF' FontSize='11' FontWeight='SemiBold' VerticalAlignment='Center'/>
            <Button x:Name='BtnCopyLog' Content='Copy' HorizontalAlignment='Right' Background='#2A303C' Foreground='#E5E7EB' BorderThickness='0' Padding='10,3' FontSize='11' Cursor='Hand'/>
          </DockPanel>
          <TextBox x:Name='TxtLog' Background='Transparent' Foreground='#E2E8F0' BorderThickness='0' IsReadOnly='True'
                   FontFamily='Consolas' FontSize='11.5' VerticalScrollBarVisibility='Auto' TextWrapping='Wrap'/>
        </DockPanel>
      </Border>
      <Border Background='White' BorderBrush='#E6E1D6' BorderThickness='0,1,0,0' Padding='22,12'>
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width='*'/>
            <ColumnDefinition Width='Auto'/>
          </Grid.ColumnDefinitions>
          <StackPanel Orientation='Horizontal' VerticalAlignment='Center'>
            <ProgressBar x:Name='MainProgress' Width='95' Height='8' IsIndeterminate='True' Visibility='Collapsed' Foreground='#9E7636' Margin='0,0,12,0'/>
            <TextBlock x:Name='LblStatus' Text='Ready — Follow the steps in order.' Foreground='#525B6C' FontSize='12' VerticalAlignment='Center'/>
            <Button x:Name='BtnToggleLog' Content='Technical Log ▼' Style='{StaticResource GhostBtn}' Margin='12,0,0,0'/>
          </StackPanel>
          <StackPanel Grid.Column='1' Orientation='Horizontal'>
            <Button x:Name='BtnBack' Content='← Back' Style='{StaticResource OutlineBtn}' Margin='0,0,10,0' Visibility='Hidden'/>
            <Button x:Name='BtnNext' Content='Next →' Style='{StaticResource PrimaryBtn}' Padding='24,9'/>
          </StackPanel>
        </Grid>
      </Border>
    </StackPanel>

    <!-- MAIN CONTENT AREA -->
    <Grid Margin='28,22'>
      <!-- PAGE 0: FIRMWARE CHECK -->
      <Grid x:Name='Page0'>
        <Border Background='White' BorderBrush='#E6E1D6' BorderThickness='1' CornerRadius='14' Padding='28,14,14,14'>
          <ScrollViewer VerticalScrollBarVisibility='Auto' Padding='0,0,14,0'>
          <StackPanel>
            <TextBlock Text='Before You Begin: NAC Firmware Version' FontSize='18' FontWeight='Bold' Foreground='#161B26'/>
            <TextBlock Text='Check your firmware version on the car screen under Settings → System Settings → System Configuration → View.'
                       Foreground='#525B6C' FontSize='13' TextWrapping='Wrap' Margin='0,4,0,10'/>

            <Grid>
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width='*'/>
                <ColumnDefinition Width='16'/>
                <ColumnDefinition Width='*'/>
              </Grid.ColumnDefinitions>

              <!-- Supported 44.x -->
              <Border Grid.Column='0' Background='#F0FDF4' BorderBrush='#BBF7D0' BorderThickness='1.2' CornerRadius='12' Padding='20,12'>
                <StackPanel>
                  <TextBlock Text='My version is 44.07.33.32' FontSize='14.2' FontWeight='Bold' Foreground='#166534'/>
                  <TextBlock Text='You can start right away. The full suite is installed.'
                             Foreground='#15803D' FontSize='11.8' TextWrapping='Wrap' Margin='0,4,0,8'/>
                  <Button x:Name='BtnVersionOk' Content='Start Setup →' Style='{StaticResource PrimaryBtn}' Background='#15803D'/>
                </StackPanel>
              </Border>

              <!-- Older 42.x -->
              <Border Grid.Column='2' Background='#FDFBF7' BorderBrush='#E6DFD1' BorderThickness='1.2' CornerRadius='12' Padding='20,12'>
                <StackPanel>
                  <TextBlock Text='My version is older (44.06, 42.x, etc.)' FontSize='14.2' FontWeight='Bold' Foreground='#161B26'/>
                  <TextBlock Text='First update to 44.07.33.32; the wizard prepares the update USB stick for you.'
                             Foreground='#525B6C' FontSize='11.8' TextWrapping='Wrap' Margin='0,4,0,8'/>
                  <StackPanel Orientation='Horizontal'>
                    <Button x:Name='BtnOpenNacPdf' Content='Update Guide' Style='{StaticResource OutlineBtn}' Margin='0,0,8,0'/>
                    <Button x:Name='BtnVersionOld' Content='Prepare Update USB' Style='{StaticResource OutlineBtn}'/>
                  </StackPanel>
                </StackPanel>
              </Border>
            </Grid>

            <!-- Collapsible update USB panel -->
            <Border x:Name='UinPanel' Visibility='Collapsed' Background='#FBF8F1' BorderBrush='#E3D4B7' BorderThickness='1' CornerRadius='10' Padding='16,8' Margin='0,8,0,0'>
              <StackPanel>
                <DockPanel>
                  <TextBlock Text='44.07.33.32_NAC-r0 Update USB' FontWeight='Bold' Foreground='#7C5B26' FontSize='13' VerticalAlignment='Center'/>
                  <Button x:Name='BtnOpenNacSite' Content='Download 44.07.33.32 Firmware' Style='{StaticResource GhostBtn}' HorizontalAlignment='Right' Foreground='#9E7636'/>
                </DockPanel>
                <TextBlock Text='1. In the car, System Configuration → View: export the information to an empty FAT32 (MBR) USB stick (16-32 GB), then plug it in here.'
                           FontSize='11.3' Foreground='#525B6C' TextWrapping='Wrap' Margin='0,4,0,2'/>
                <TextBlock Text='2. Select the USB drive. The UIN fills in from the instkey_ file; if not, type it by hand.'
                           FontSize='11.3' Foreground='#525B6C' TextWrapping='Wrap' Margin='0,0,0,4'/>
                <StackPanel Orientation='Horizontal' Margin='0,0,0,3'>
                  <StackPanel>
                  <TextBlock Text='USB drive' FontSize='11' Foreground='#525B6C' Margin='0,0,0,2'/>
                  <ComboBox x:Name='CmbUsb' Width='330' Height='34' VerticalContentAlignment='Center' BorderBrush='#D8CCB8'/>
                  </StackPanel>
                  <Button x:Name='BtnUsbRefresh' Content='Refresh' Style='{StaticResource OutlineBtn}' Margin='8,0,0,0' VerticalAlignment='Bottom'/>
                  <StackPanel Margin='10,0,0,0'>
                  <TextBlock Text='UIN (20 characters)' FontSize='11' Foreground='#525B6C' Margin='0,0,0,2'/>
                  <TextBox x:Name='TxtUin' Width='250' Height='34' FontFamily='Consolas' FontSize='13.5' FontWeight='Bold' VerticalContentAlignment='Center' Padding='10,0' MaxLength='20' BorderBrush='#D8CCB8'/>
                  </StackPanel>
                </StackPanel>
                <TextBlock x:Name='LblUinMsg' Text='Enter the 20-character code after instkey_ on your USB drive (e.g., 0D0123456789ABCDEF01)' FontSize='11.2' Foreground='#64748B'/>
                <TextBlock Text='3. Click &quot;Prepare USB&quot;: the firmware is downloaded and extracted, then the license is written.'
                           FontSize='11.3' Foreground='#525B6C' TextWrapping='Wrap' Margin='0,4,0,4'/>
                <StackPanel Orientation='Horizontal'>
                  <Button x:Name='BtnUsbPrepare' Content='Prepare USB' Style='{StaticResource PrimaryBtn}' IsEnabled='False' Padding='16,6'/>
                  <Button x:Name='BtnUinDownload' Content='Download License Only (.key, Desktop)' Style='{StaticResource OutlineBtn}' IsEnabled='False' Margin='10,0,0,0'/>
                </StackPanel>
                <TextBlock x:Name='LblUsbMsg' Text='' FontSize='12' TextWrapping='Wrap' Foreground='#334155' Margin='0,4,0,0'/>
              </StackPanel>
            </Border>
          </StackPanel>
          </ScrollViewer>
        </Border>
      </Grid>

      <!-- PAGE 1: PREPARE ESP32-S3 -->
      <Grid x:Name='Page1' Visibility='Collapsed'>
        <Border Background='White' BorderBrush='#E6E1D6' BorderThickness='1' CornerRadius='14' Padding='28,24'>
          <StackPanel>
            <DockPanel>
              <TextBlock Text='Prepare ESP32-S3 Board (One-Time)' FontSize='18' FontWeight='Bold' Foreground='#161B26'/>
              <Button x:Name='BtnSkipEsp' Content='SSH is already enabled, skip this step →' Style='{StaticResource GhostBtn}' HorizontalAlignment='Right' Foreground='#9E7636'/>
            </DockPanel>
            <TextBlock Text='Connect your 16 MB flash ESP32-S3 board to your PC using a data-capable USB cable — the board is detected automatically, then flash it with one click.'
                       Foreground='#525B6C' FontSize='13' TextWrapping='Wrap' Margin='0,6,0,16'/>

            <Border x:Name='EspBanner' Background='#FBF8F1' BorderBrush='#E3D4B7' BorderThickness='1' CornerRadius='10' Padding='14,10' Margin='0,0,0,16'>
              <TextBlock x:Name='LblEspBanner' Text='● Waiting for ESP32-S3 (auto-scanning)... Plug the board in with a data-capable USB cable and it will be detected immediately.'
                         Foreground='#92400E' FontSize='12.5' FontWeight='SemiBold' TextWrapping='Wrap'/>
            </Border>

            <TextBlock Text='Detected ESP32-S3 USB Port (Auto-Updated)' FontWeight='SemiBold' FontSize='12.5' Foreground='#374151' Margin='0,0,0,6'/>
            <StackPanel Orientation='Horizontal' Margin='0,0,0,16'>
              <ComboBox x:Name='CmbPorts' Width='470' Height='38' IsEditable='True' VerticalContentAlignment='Center' FontSize='13' BorderBrush='#D8CCB8'/>
              <Button x:Name='BtnRefreshPorts' Content='Manual Refresh' Style='{StaticResource OutlineBtn}' Margin='10,0,0,0'/>
            </StackPanel>

            <StackPanel Orientation='Horizontal' Margin='0,0,0,12'>
              <Button x:Name='BtnFlash' Content='Flash ESP32-S3 Board' Style='{StaticResource PrimaryBtn}' Padding='28,12' IsEnabled='False'/>
            </StackPanel>
            <TextBlock x:Name='LblFlashMsg' Text='' FontSize='12.2' TextWrapping='Wrap' Margin='0,2,0,14'/>

            <Border Background='#FBF8F1' BorderBrush='#E8DCC6' BorderThickness='1' CornerRadius='10' Padding='14'>
              <TextBlock Text='Tip: If flashing stalls at &quot;Connecting...&quot;, hold down the BOOT button on the board, tap and release RESET once, then release BOOT and try again.'
                         Foreground='#6B5430' FontSize='12' TextWrapping='Wrap'/>
            </Border>
          </StackPanel>
        </Border>
      </Grid>

      <!-- PAGE 2: VEHICLE WI-FI CONNECTION -->
      <Grid x:Name='Page2' Visibility='Collapsed'>
        <Border Background='White' BorderBrush='#E6E1D6' BorderThickness='1' CornerRadius='14' Padding='28,24'>
          <StackPanel>
            <TextBlock Text='Plug Board into Vehicle &amp; Connect to Wi-Fi' FontSize='18' FontWeight='Bold' Foreground='#161B26'/>
            <TextBlock Text='This step is fully automatic — just connect both the vehicle and your PC to the hotspot.' Foreground='#525B6C' FontSize='13' Margin='0,6,0,18'/>

            <Grid Margin='0,0,0,20'>
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width='*'/>
                <ColumnDefinition Width='12'/>
                <ColumnDefinition Width='*'/>
                <ColumnDefinition Width='12'/>
                <ColumnDefinition Width='*'/>
              </Grid.ColumnDefinitions>
              <Border Grid.Column='0' Background='#FAF8F4' BorderBrush='#E6E1D6' BorderThickness='1' CornerRadius='10' Padding='14'>
                <StackPanel>
                  <TextBlock Text='1. Plug into Car' FontWeight='Bold' Foreground='#9E7636' FontSize='13.5'/>
                  <TextBlock Text='Plug the ESP32-S3 board into the car&#39;s CarPlay USB port and turn the ignition on (wait ~10 sec).' Foreground='#4B5563' FontSize='12' TextWrapping='Wrap' Margin='0,6,0,0'/>
                </StackPanel>
              </Border>
              <Border Grid.Column='2' Background='#FAF8F4' BorderBrush='#E6E1D6' BorderThickness='1' CornerRadius='10' Padding='14'>
                <StackPanel>
                  <TextBlock Text='2. Connect Car Wi-Fi' FontWeight='Bold' Foreground='#9E7636' FontSize='13.5'/>
                  <TextBlock Text='In the car&#39;s Wi-Fi settings, join OPEN-MY-NAC with password openmynac. Wait until the LED turns solid green.' Foreground='#4B5563' FontSize='12' TextWrapping='Wrap' Margin='0,6,0,0'/>
                </StackPanel>
              </Border>
              <Border Grid.Column='4' Background='#FAF8F4' BorderBrush='#E6E1D6' BorderThickness='1' CornerRadius='10' Padding='14'>
                <StackPanel>
                  <TextBlock Text='3. Connect PC Wi-Fi' FontWeight='Bold' Foreground='#9E7636' FontSize='13.5'/>
                  <TextBlock Text='Now connect this PC&#39;s Wi-Fi to OPEN-MY-NAC (openmynac) as well, then click the test button below.' Foreground='#4B5563' FontSize='12' TextWrapping='Wrap' Margin='0,6,0,0'/>
                </StackPanel>
              </Border>
            </Grid>

            <TextBlock Text='NAC IP Address (Auto-Discovered — scans 192.168.4.2–15)' FontWeight='SemiBold' FontSize='12.5' Foreground='#374151' Margin='0,0,0,6'/>
            <StackPanel Orientation='Horizontal' Margin='0,0,0,12'>
              <TextBox x:Name='TxtIp' Text='192.168.4.4' Width='180' Height='38' FontFamily='Consolas' FontSize='14' FontWeight='Bold' VerticalContentAlignment='Center' Padding='10,0' BorderBrush='#D8CCB8'/>
              <Button x:Name='BtnPing' Content='Auto-Discover &amp; Verify Vehicle' Style='{StaticResource PrimaryBtn}' Margin='10,0,0,0'/>
              <Button x:Name='BtnOpen192' Content='192.168.4.1 Status Page' Style='{StaticResource OutlineBtn}' Margin='10,0,0,0'/>
            </StackPanel>
            <TextBlock x:Name='LblPingMsg' Text='' FontSize='12.5' TextWrapping='Wrap'/>
          </StackPanel>
        </Border>
      </Grid>

      <!-- PAGE 3: SELECTIVE INSTALL & FACTORY RESET -->
      <Grid x:Name='Page3' Visibility='Collapsed'>
        <Border Background='White' BorderBrush='#E6E1D6' BorderThickness='1' CornerRadius='14' Padding='26,20'>
          <StackPanel>
            <DockPanel>
              <TextBlock Text='Module Selection — Install, Health Check &amp; Factory Reset' FontSize='17' FontWeight='Bold' Foreground='#161B26' VerticalAlignment='Center'/>
              <StackPanel Orientation='Horizontal' HorizontalAlignment='Right'>
                <Button x:Name='BtnSelRec' Content='iPhone Recommended' Style='{StaticResource GhostBtn}' Foreground='#9E7636'/>
                <Button x:Name='BtnSelAndroid' Content='Include Android' Style='{StaticResource GhostBtn}' Foreground='#15803D'/>
                <Button x:Name='BtnSelNone' Content='Clear' Style='{StaticResource GhostBtn}'/>
              </StackPanel>
            </DockPanel>
            <TextBlock Text='Includes only live-verified, stable DS 7 enhancements (factory camera and audio settings are never touched):' Foreground='#525B6C' FontSize='12.3' Margin='0,4,0,12'/>

            <Border Background='#FAF8F4' BorderBrush='#E6E1D6' BorderThickness='1' CornerRadius='10' Padding='16,12' Margin='0,0,0,10'>
              <Grid>
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width='*'/>
                  <ColumnDefinition Width='14'/>
                  <ColumnDefinition Width='*'/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column='0'>
                  <CheckBox x:Name='ChkMod03' IsChecked='True' Cursor='Hand' Content='12&quot; Full-Screen CarPlay / AA (1760×720)' FontSize='12.2' FontWeight='SemiBold' Foreground='#161B26' Margin='0,0,0,7' ToolTip='Expands CarPlay and Android Auto to true 1760×720 full screen on the DS 7 12-inch display without altering the side climate panels. (44.07 &amp; 44.06)'/>
                  <CheckBox x:Name='ChkMod05' IsChecked='True' Cursor='Hand' Content='49 Hz Smooth UI &amp; Fast Touch' FontSize='12.2' FontWeight='SemiBold' Foreground='#161B26' Margin='0,0,0,7' ToolTip='Raises display refresh to 49 Hz, removes touch input lag, enables 60 FPS Android Auto, and unlocks finger-drag panning on CarPlay maps. (44.07 &amp; 44.06)'/>
                  <CheckBox x:Name='ChkMod06' IsChecked='True' Cursor='Hand' Content='Diamond Cluster Map (344×344) &amp; Turn-by-Turn' FontSize='12.2' FontWeight='SemiBold' Foreground='#161B26' Margin='0,0,0,7' ToolTip='Projects Apple Maps / Google Maps centered at 344×344 into the digital diamond cluster; shows turn arrows, distance, roundabout exits, and ETA with wireless dongles. (44.07 &amp; 44.06)'/>
                  <CheckBox x:Name='ChkMod10' IsChecked='True' Cursor='Hand' Content='Left Cluster Media &amp; Live Album Art' FontSize='12.2' FontWeight='SemiBold' Foreground='#161B26' Margin='0,0,0,7' ToolTip='Displays the active track/artist and live-updating album artwork in the left cluster dial; unlocks the DS 7 5535/5535 media lock. (44.07 &amp; 44.06)'/>
                  <CheckBox x:Name='ChkMod07' IsChecked='True' Cursor='Hand' Content='System Debloat' FontSize='12.2' FontWeight='SemiBold' Foreground='#161B26' ToolTip='Disables 5 unnecessary background telemetry/logging services that consume CPU, helping the head unit run snappier and cooler. (44.07 &amp; 44.06)'/>
                </StackPanel>
                <StackPanel Grid.Column='2'>
                  <CheckBox x:Name='ChkPhoneBtn' IsChecked='True' Cursor='Hand' Content='Physical Phone Button → CarPlay Dashboard' FontSize='12.2' FontWeight='SemiBold' Foreground='#161B26' Margin='0,0,0,7' ToolTip='Pressing the physical Phone button on the steering wheel or center console jumps straight to the CarPlay Dashboard. (44.07.33.32)'/>
                  <CheckBox x:Name='ChkPinch' IsChecked='True' Cursor='Hand' Content='CarPlay Pinch-to-Zoom (1760×720)' FontSize='12.2' FontWeight='SemiBold' Foreground='#161B26' Margin='0,0,0,7' ToolTip='Adds two-finger pinch-to-zoom on CarPlay maps; custom offset-free port calibrated for the DS 7 1760×720 display. (44.07.33.32)'/>
                  <CheckBox x:Name='ChkVolume' IsChecked='True' Cursor='Hand' Content='DS 7 v2 Smoked Glass &amp; Diamond Volume Bar' FontSize='12.2' FontWeight='SemiBold' Foreground='#161B26' Margin='0,0,0,7' ToolTip='Replaces the stock top volume bar with a DS 7 v2 smoked glass &amp; diamond overlay featuring 140 ms smooth animation and source labels. Leaves stock files untouched. (44.07.33.32)'/>
                  <CheckBox x:Name='ChkAA' IsChecked='False' Cursor='Hand' Content='Android Auto Auto-Start &amp; Cluster Text' FontSize='12.2' FontWeight='SemiBold' Foreground='#374151' ToolTip='Automatically launches Android Auto on USB connection and enables track info in the instrument cluster for Android users. (Optional)'/>
                </StackPanel>
              </Grid>
            </Border>

            <Border Background='#FBF8F1' BorderBrush='#DFC99B' BorderThickness='1' CornerRadius='9' Padding='12,8' Margin='0,0,0,10' Height='60'>
              <StackPanel VerticalAlignment='Center'>
                <TextBlock x:Name='LblModHintTitle' Text='Module Details' FontSize='11' FontWeight='Bold' Foreground='#9E7636' Margin='0,0,0,2'/>
                <TextBlock x:Name='LblModHint' Text='Hover over any module to see its full description.' FontSize='11.6' Foreground='#5A6475' TextWrapping='Wrap'/>
              </StackPanel>
            </Border>

            <TextBlock Text='🔒 Mandatory backup: a clean copy before and a modded copy after installation are saved to your Desktop. Without the clean backup, installation does not start.' TextWrapping='Wrap' FontSize='12.2' Foreground='#374151' Margin='2,0,0,12'/>

            <StackPanel Orientation='Horizontal' Margin='0,0,0,12'>
              <Button x:Name='BtnInstall' Content='Install Selected Modules' Style='{StaticResource PrimaryBtn}' Padding='22,11' FontSize='13'/>
              <Button x:Name='BtnHealth' Content='Health Check' Style='{StaticResource OutlineBtn}' Foreground='#15803D' BorderBrush='#BBF7D0' Margin='8,0,0,0' Padding='15,11' FontSize='12.5'/>
              <Button x:Name='BtnUninstallSel' Content='Uninstall Selected' Style='{StaticResource OutlineBtn}' Foreground='#B91C1C' BorderBrush='#F1C5C5' Margin='8,0,0,0' Padding='15,11' FontSize='12.5'/>
              <Button x:Name='BtnReboot' Content='Reboot Vehicle' Style='{StaticResource PrimaryBtn}' Background='#15803D' Visibility='Collapsed' Margin='8,0,0,0' Padding='18,11' FontSize='12.5'/>
            </StackPanel>

            <TextBlock x:Name='LblInstallMsg' Text='Select any modules to install them, or restore only the selected modules back to factory defaults.' FontSize='12' Foreground='#525B6C' TextWrapping='Wrap'/>
          </StackPanel>
        </Border>
      </Grid>
    </Grid>
  </DockPanel>
</Window>";
        }
    }
}
