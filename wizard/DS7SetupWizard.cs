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

        // Step 3 (Install, Health Check & Selective Factory Reset — v2.0)
        private readonly CheckBox _chkBackup;
        private readonly CheckBox _chkMod03;
        private readonly CheckBox _chkMod05;
        private readonly CheckBox _chkMod06;
        private readonly CheckBox _chkMod10;
        private readonly CheckBox _chkMod07;
        private readonly CheckBox _chkPhoneBtn;
        private readonly CheckBox _chkPinch;
        private readonly CheckBox _chkVolume;
        private readonly CheckBox _chkStandby;
        private readonly CheckBox _chkRadio;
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

            _chkBackup = (CheckBox)_win.FindName("ChkBackup");
            _chkMod03 = (CheckBox)_win.FindName("ChkMod03");
            _chkMod05 = (CheckBox)_win.FindName("ChkMod05");
            _chkMod06 = (CheckBox)_win.FindName("ChkMod06");
            _chkMod10 = (CheckBox)_win.FindName("ChkMod10");
            _chkMod07 = (CheckBox)_win.FindName("ChkMod07");
            _chkPhoneBtn = (CheckBox)_win.FindName("ChkPhoneBtn");
            _chkPinch = (CheckBox)_win.FindName("ChkPinch");
            _chkVolume = (CheckBox)_win.FindName("ChkVolume");
            _chkStandby = (CheckBox)_win.FindName("ChkStandby");
            _chkRadio = (CheckBox)_win.FindName("ChkRadio");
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
            };
            ((Button)_win.FindName("BtnOpenNacPdf")).Click += (s, e) => OpenLocal(@"docs\NAC-44.06.44.22-Update-Guide.pdf");
            ((Button)_win.FindName("BtnOpenNacSite")).Click += (s, e) => Process.Start("https://ds4emloty3shq.cloudfront.net/CONTINENTAL/NAC_EU/ovip-int-firmware-version/PSA_ovip-int-firmware-version_44-06-44-22_NAC-r0_NAC_EUR_WAVE4.tar");
            _txtUin.TextChanged += (s, e) => ValidateUin();
            _btnUinDownload.Click += (s, e) =>
            {
                string uin = _txtUin.Text.Trim().ToUpper();
                string url = "https://majestic-web.mpsa.com/mjf00-web/rest/LicenseDownload?mediaVersion=001315031671116172&uin=" + uin;
                Log("Opening 44.06.44.22 license download URL: " + url);
                Process.Start(url);
            };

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
            ((Button)_win.FindName("BtnSelRec")).Click += (s, e) => SetModSelection(true, true, true, true, true, true, true, true, true, false, false);
            ((Button)_win.FindName("BtnSelAndroid")).Click += (s, e) => SetModSelection(true, true, true, true, true, true, true, true, true, false, true);
            ((Button)_win.FindName("BtnSelNone")).Click += (s, e) => SetModSelection(false, false, false, false, false, false, false, false, false, false, false);
            _btnInstall.Click += async (s, e) => await InstallAsync();
            _btnUninstallSel.Click += async (s, e) => await UninstallSelectedAsync();
            _btnHealth.Click += async (s, e) => await CheckHealthAsync();
            _btnReboot.Click += async (s, e) => await RebootAsync();

            BindModHover(_chkMod03, "12\" Full-Screen CarPlay / AA",
                "Expands CarPlay and Android Auto to true 1760×720 full screen on the DS 7 12-inch display without altering the side climate panels. (44.07 & 44.06)");
            BindModHover(_chkMod05, "49 Hz Smooth UI & Fast Touch",
                "Raises display refresh to 49 Hz, removes touch input lag, enables 60 FPS Android Auto, and unlocks finger-drag panning on CarPlay maps. (44.07 & 44.06)");
            BindModHover(_chkMod06, "Diamond Cluster Map (344×344) & Turn-by-Turn",
                "Projects Apple Maps / Google Maps centered at 344×344 into the digital diamond cluster; shows turn arrows, distance, roundabout exits, and ETA with wireless dongles. (44.07 & 44.06)");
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
            BindModHover(_chkStandby, "DS 7 B.R.M. Night Standby Screen (Dark)",
                "Displays a DS 7 B.R.M.-inspired Clous de Paris live analog + digital clock in Dark mode while keeping the top climate bar and tap-to-wake intact. (44.07.33.32)");
            BindModHover(_chkRadio, "Turkey FM Radio Extra Station Logos",
                "Adds Kral Pop, Metro FM, TRT Radyo 3, Radyo Fenomen, and Power FM (30CA) station logos without touching the 23 stock Turkey radio logos. (Optional)");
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
            _win.Height = _logOpen ? 865 : 730;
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
                _btnUinDownload.IsEnabled = true;
                _lblUinMsg.Text = "20 characters verified — ready to download your license file.";
                _lblUinMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
            }
            else
            {
                _btnUinDownload.IsEnabled = false;
                _lblUinMsg.Text = clean.Length == 0
                    ? "Enter the 20-character code after instkey_ on your USB drive (e.g., 0D0123456789ABCDEF01)"
                    : string.Format("{0}/20 characters entered.", clean.Length);
                _lblUinMsg.Foreground = new SolidColorBrush(Color.FromRgb(100, 110, 125));
            }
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
                    _lblFlashMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (MessageBox.Show("Python was not found on this PC. Open the official download page?", "Python Required", MessageBoxButton.YesNo, MessageBoxImage.Information) == MessageBoxResult.Yes)
                        Process.Start("https://www.python.org/downloads/");
                    return;
                }

                if (await RunCmdAsync("python", "-m esptool version", _pkgRoot) != 0)
                {
                    SetStatus("Installing esptool automatically...");
                    if (await RunCmdAsync("python", "-m pip install esptool", _pkgRoot) != 0)
                    {
                        _lblFlashMsg.Text = "Failed to install esptool. Please check your internet connection.";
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
                    _lblFlashMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (!_logOpen) ToggleLog();
                }
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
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

        private async Task TestPingAsync()
        {
            if (_isBusy) return;
            string preferred = _txtIp.Text.Trim();
            SetBusy(true, "Scanning OPEN-MY-NAC network for vehicle (192.168.4.2–15)...");
            _lblPingMsg.Text = "Auto-discovering vehicle (SSH / 192.168.4.2–15)...";
            _lblPingMsg.Foreground = new SolidColorBrush(Color.FromRgb(158, 118, 54));
            try
            {
                string foundIp = await Task.Run(() =>
                {
                    var localIps = GetLocalIpv4s();
                    var candidates = new List<string>();
                    if (!string.IsNullOrEmpty(preferred) && !localIps.Contains(preferred))
                        candidates.Add(preferred);
                    for (int i = 2; i <= 15; i++)
                    {
                        string ip = "192.168.4." + i;
                        if (!localIps.Contains(ip) && !candidates.Contains(ip))
                            candidates.Add(ip);
                    }

                    // 1) Parallel TCP Port 22 (SSH banner) scan (~1s)
                    var tasks = new List<Task<string>>();
                    foreach (var c in candidates)
                    {
                        string target = c;
                        tasks.Add(Task.Run(() => ProbeSshBanner(target, 1100) ? target : null));
                    }
                    Task.WaitAll(tasks.ToArray());
                    foreach (var t in tasks)
                    {
                        if (!string.IsNullOrEmpty(t.Result)) return t.Result;
                    }

                    // 2) Fallback: ICMP ping check for manually entered IP
                    if (!string.IsNullOrEmpty(preferred))
                    {
                        try
                        {
                            using (var p = new Ping())
                            {
                                var r = p.Send(preferred, 1500);
                                if (r != null && r.Status == IPStatus.Success) return preferred;
                            }
                        }
                        catch { }
                    }
                    return null;
                });

                if (!string.IsNullOrEmpty(foundIp))
                {
                    _txtIp.Text = foundIp;
                    bool changed = !string.Equals(foundIp, preferred, StringComparison.OrdinalIgnoreCase);
                    _lblPingMsg.Text = changed
                        ? "✓ Vehicle auto-discovered at a different IP: " + foundIp + " (field updated). Click 'Next' to proceed to installation."
                        : "✓ Connection successful! Vehicle verified (" + foundIp + "). Click 'Next' to proceed to installation.";
                    _lblPingMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
                    SetStatus("Vehicle auto-discovered: " + foundIp);
                    Log("NAC auto-verified: " + foundIp);
                    UnlockStep(3);
                }
                else
                {
                    _lblPingMsg.Text = "Vehicle not found (scanned 192.168.4.2–15). Make sure this PC is connected to the 'OPEN-MY-NAC' Wi-Fi network and the ESP32 LED is solid green.";
                    _lblPingMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    SetStatus("Vehicle connection not found.");
                }
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        private string SshOpts()
        {
            return "-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10";
        }

        private void SetModSelection(bool m03, bool m05, bool m06, bool m10, bool m07, bool phoneBtn, bool pinch, bool volume, bool standby, bool radio, bool aa)
        {
            _chkMod03.IsChecked = m03;
            _chkMod05.IsChecked = m05;
            _chkMod06.IsChecked = m06;
            _chkMod10.IsChecked = m10;
            _chkMod07.IsChecked = m07;
            _chkPhoneBtn.IsChecked = phoneBtn;
            _chkPinch.IsChecked = pinch;
            _chkVolume.IsChecked = volume;
            _chkStandby.IsChecked = standby;
            _chkRadio.IsChecked = radio;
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
            if (_chkStandby.IsChecked == true) list.Add("standby");
            if (_chkRadio.IsChecked == true) list.Add("radio");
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
            if (_chkStandby.IsChecked == true) list.Add("• DS 7 B.R.M. Clous de Paris Night Standby Screen");
            if (_chkRadio.IsChecked == true) list.Add("• Turkey FM Radio Extra Station Logos");
            if (_chkAA.IsChecked == true) list.Add("• Android Auto Auto-Start & Cluster Text");
            return list;
        }

        private async Task FullMultimediaBackupAsync()
        {
            if (_isBusy) return;
            string ip = _txtIp.Text.Trim();
            if (MessageBox.Show(
                "Multimedia system files, QML UI files, /etc configuration, and TUR radio logos will be backed up from the vehicle (" + ip + ") in 100% read-only mode.\n\n" +
                "• No files on the vehicle are modified.\n" +
                "• No personal data (contacts, GPS, passwords) is collected.\n" +
                "• Duration: ~30–45 sec | Output: DS7-Multimedia-Backup.zip on Desktop\n\n" +
                "Start backup?",
                "Full Multimedia Backup", MessageBoxButton.YesNo, MessageBoxImage.Question) != MessageBoxResult.Yes) return;

            SetBusy(true, "Creating multimedia backup (" + ip + ")...");
            if (!_logOpen) ToggleLog();

            string workDir = Path.Combine(Path.GetTempPath(), "ds7_backup_" + Guid.NewGuid().ToString("N").Substring(0, 8));
            string outDir = Path.Combine(workDir, "DS7-Multimedia-Backup");
            string critDir = Path.Combine(outDir, "02_critical_files");
            Directory.CreateDirectory(critDir);

            try
            {
                Log("[1/5] Collecting system status and MD5/SHA-256 hashes...");
                string sh1 =
                    "echo '=== OS-RELEASE ==='; cat /etc/os-release 2>/dev/null || true; " +
                    "echo '=== MOUNTS ==='; mount 2>/dev/null || true; " +
                    "echo '=== DF ==='; df -h / /opt /Data/mnt-wt /mnt/mmc_ovip 2>/dev/null || true; " +
                    "echo '=== MD5SUM ==='; " +
                    "for f in /usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 /usr/bin/conn_DigitalIPodOut " +
                    "/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 /usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0 " +
                    "/usr/lib/cinemo/libNmeCarPlay.so " +
                    "/mnt/mmc_ovip/media/datastore/ui/HMIApplications/Audio/qml/AudioHMILib/AUDIO_0008SkinLogic.qml " +
                    "/mnt/mmc_ovip/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StandByPanel/HMI_StandByPanel_DS.qml; " +
                    "do [ -f \"$f\" ] && md5sum \"$f\" || echo \"MISSING: $f\"; done; " +
                    "echo '=== SHA256SUM ==='; " +
                    "for f in /usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 /usr/bin/conn_DigitalIPodOut " +
                    "/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 /usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0; " +
                    "do [ -f \"$f\" ] && /usr/bin/sha256sum \"$f\" || echo \"MISSING: $f\"; done\n";

                if (await RunSshPipeToFileAsync(ip, sh1, Path.Combine(outDir, "01_system_status_and_hashes.txt")) != 0)
                {
                    SetStatus("Could not connect to vehicle (" + ip + "). Check your OPEN-MY-NAC Wi-Fi connection.");
                    MessageBox.Show("Could not connect to vehicle (" + ip + ").\nConnect to the OPEN-MY-NAC Wi-Fi network first and verify the vehicle in Step 3.", "Connection Error", MessageBoxButton.OK, MessageBoxImage.Warning);
                    return;
                }

                SetStatus("Multimedia backup (2/5) — Copying critical files...");
                Log("[2/5] Copying 6 critical system files...");
                string scpArgs = string.Format(
                    "{0} root@{1}:/usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 " +
                    "root@{1}:/usr/bin/conn_DigitalIPodOut " +
                    "root@{1}:/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 " +
                    "root@{1}:/usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0 " +
                    "root@{1}:/mnt/mmc_ovip/media/datastore/ui/HMIApplications/Audio/qml/AudioHMILib/AUDIO_0008SkinLogic.qml " +
                    "root@{1}:/mnt/mmc_ovip/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StandByPanel/HMI_StandByPanel_DS.qml " +
                    "\"{2}\"", SshOpts(), ip, critDir);
                await RunCmdAsync("scp", scpArgs, _pkgRoot);

                SetStatus("Multimedia backup (3/5) — Downloading QML UI and TUR radio logos...");
                Log("[3/5] Downloading all UI QML/JS/INI files and TUR radio logos (~2 MB)...");
                string sh3 =
                    "{ find /mnt/mmc_ovip/media/datastore/ui -type f \\( -name '*.qml' -o -name '*.js' -o -name '*.ini' -o -name '*.json' \\) 2>/dev/null; " +
                    "echo /mnt/mmc_ovip/media/datastore/radio/PI_Code_List.csv; " +
                    "find /mnt/mmc_ovip/media/datastore/radio/stationLogos/TUR -type f 2>/dev/null; } | tar -czf - -T - 2>/dev/null\n";
                await RunSshPipeToFileAsync(ip, sh3, Path.Combine(outDir, "03_mmc_qml_and_radio_tur.tar.gz"));

                SetStatus("Multimedia backup (4/5) — Downloading /etc and critical libraries (~25 sec)...");
                Log("[4/5] Downloading /etc and critical libraries (~13 MB, 20–30 sec)...");
                string sh4 =
                    "{ find /etc -type f ! -name 'shadow*' ! -name 'wpa_supplicant*' 2>/dev/null; " +
                    "find /usr/share/ovip /usr/lib/ovip/Conn /usr/lib/ovip/Audio /usr/lib/ovip/Radio /usr/lib/ovip/Media /usr/lib/ovip/Vehicle /usr/lib/ovip/AAuto /usr/lib/ovip/Android -type f 2>/dev/null; " +
                    "for f in /usr/lib/cinemo/libNmeCarPlay.so /usr/bin/conn_DigitalIPodOut /usr/bin/conn_AndroidAutoProjection.out /usr/bin/ExportController /usr/bin/ExportProtocol /usr/lib/libiap.so; do [ -f \"$f\" ] && echo \"$f\"; done; " +
                    "} | tar -czf - -T - 2>/dev/null || true\n";
                await RunSshPipeToFileAsync(ip, sh4, Path.Combine(outDir, "04_etc_and_critical_libs.tar.gz"));

                SetStatus("Multimedia backup (5/5) — Collecting file tree and building ZIP...");
                Log("[5/5] Collecting file tree and saving ZIP to Desktop...");
                string sh5 = "find /bin /etc /lib /sbin /usr -maxdepth 4 2>/dev/null | sort\n";
                await RunSshPipeToFileAsync(ip, sh5, Path.Combine(outDir, "05_rootfs_file_list.txt"));

                string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                string outZip = Path.Combine(desktop, "DS7-Multimedia-Backup.zip");
                if (File.Exists(outZip)) File.Delete(outZip);
                await Task.Run(() => ZipFile.CreateFromDirectory(outDir, outZip, CompressionLevel.Optimal, true));

                double mb = new FileInfo(outZip).Length / (1024.0 * 1024.0);
                Log(string.Format("[DONE] Backup saved to Desktop: {0} ({1:0.00} MB)", outZip, mb));
                SetStatus(string.Format("Multimedia backup ready: DS7-Multimedia-Backup.zip ({0:0.0} MB)", mb));
                try { Process.Start("explorer.exe", "/select,\"" + outZip + "\""); } catch { }
                MessageBox.Show(
                    string.Format("Multimedia backup completed successfully!\n\nFile: {0}\nSize: {1:0.00} MB", outZip, mb),
                    "Backup Complete", MessageBoxButton.OK, MessageBoxImage.Information);
            }
            catch (Exception ex)
            {
                Log("[ERROR] Backup error: " + ex.Message);
                SetStatus("An error occurred during multimedia backup.");
            }
            finally
            {
                try { if (Directory.Exists(workDir)) Directory.Delete(workDir, true); } catch { }
                SetBusy(false, _lblStatus.Text);
            }
        }

        private Task<int> RunSshPipeToFileAsync(string ip, string script, string outFile)
        {
            return Task.Run(() =>
            {
                try
                {
                    var psi = new ProcessStartInfo
                    {
                        FileName = "ssh",
                        Arguments = string.Format("{0} root@{1} \"sh -s\"", SshOpts(), ip),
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
                        byte[] stdinBytes = Encoding.UTF8.GetBytes(script);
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
            string ip = _txtIp.Text.Trim();
            SetBusy(true, "Running vehicle health & status check (" + ip + ")...");
            if (!_logOpen) ToggleLog();
            try
            {
                string durumPath = Path.Combine(_pkgRoot, @"nac\durum.sh");
                if (!File.Exists(durumPath))
                {
                    MessageBox.Show("nac\\durum.sh was not found.", "Error", MessageBoxButton.OK, MessageBoxImage.Error);
                    return;
                }
                int rc = await RunCmdAsync("cmd.exe",
                    string.Format("/c ssh {0} root@{1} \"sh -s\" < \"{2}\"", SshOpts(), ip, durumPath), _pkgRoot);
                if (rc == 0)
                {
                    _lblInstallMsg.Text = "Health check complete! Detailed summary is shown in the Technical Log below.";
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
                    SetStatus("Health check complete (read-only).");
                }
                else
                {
                    _lblInstallMsg.Text = "Could not connect to vehicle (" + ip + "). Check your OPEN-MY-NAC Wi-Fi connection.";
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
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

            string ip = _txtIp.Text.Trim();
            bool doBackup = _chkBackup.IsChecked == true;
            string onlyArg = string.Join(",", codes);
            string phoneArg = _chkAA.IsChecked == true ? "--phone=both" : "--phone=iphone";

            var q = MessageBox.Show(
                "The following selected modules will be installed on your vehicle (" + ip + "):\n\n" +
                string.Join("\n", GetSelectedModNames()) + "\n\n" +
                (doBackup ? "Original factory files will be backed up automatically before installation.\n" : "") +
                "Proceed with installation?", "Confirm Installation (v2.0)", MessageBoxButton.YesNo, MessageBoxImage.Question);
            if (q != MessageBoxResult.Yes) return;

            SetBusy(true, "Starting installation...");
            _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(158, 118, 54));

            try
            {
                if (doBackup)
                {
                    _lblInstallMsg.Text = "1/3 — Backing up original factory files...";
                    string bdir = Path.Combine(_pkgRoot, "ds7-nac-backup");
                    Directory.CreateDirectory(bdir);
                    string bArgs = string.Format(
                        "{0} root@{1}:/usr/bin/ExportController root@{1}:/usr/bin/ExportProtocol " +
                        "root@{1}:/usr/lib/libiap.so root@{1}:/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 " +
                        "root@{1}:/usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0 " +
                        "root@{1}:/usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 root@{1}:/usr/bin/conn_DigitalIPodOut \"{2}\"",
                        SshOpts(), ip, bdir);
                    if (await RunCmdAsync("scp", bArgs, _pkgRoot) != 0)
                    {
                        _lblInstallMsg.Text = "Could not connect to vehicle (" + ip + "). Check your OPEN-MY-NAC Wi-Fi connection.";
                        _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                        if (!_logOpen) ToggleLog();
                        return;
                    }
                }

                _lblInstallMsg.Text = "2/3 — Uploading package files to vehicle...";
                if (await RunCmdAsync("ssh", string.Format("{0} root@{1} \"rm -rf /tmp/ds7v2 && mkdir -p /tmp/ds7v2\"", SshOpts(), ip), _pkgRoot) != 0 ||
                    await RunCmdAsync("scp", string.Format("{0} -r nac root@{1}:/tmp/ds7v2/", SshOpts(), ip), _pkgRoot) != 0)
                {
                    _lblInstallMsg.Text = "An error occurred while uploading files to the vehicle.";
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (!_logOpen) ToggleLog();
                    return;
                }

                _lblInstallMsg.Text = "3/3 — Installing selected modules on vehicle (1–2 minutes)...";
                int rc = await RunCmdAsync("ssh", string.Format("{0} root@{1} \"sh /tmp/ds7v2/nac/kur.sh {2} --only={3} --no-reboot\"", SshOpts(), ip, phoneArg, onlyArg), _pkgRoot);
                if (rc == 0)
                {
                    _lblInstallMsg.Text = "Selected modules installed successfully! Click 'Reboot Vehicle' and unplug the ESP32 board once the screen restarts.";
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
                    _btnReboot.Visibility = Visibility.Visible;
                    SetStatus("Installation completed successfully.");
                }
                else
                {
                    _lblInstallMsg.Text = "An error occurred during installation. Technical Log opened for details.";
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (!_logOpen) ToggleLog();
                }
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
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

            string ip = _txtIp.Text.Trim();
            string onlyArg = string.Join(",", codes);
            if (MessageBox.Show(
                "The following selected modules will be removed from your vehicle (" + ip + ") and restored to factory defaults:\n\n" +
                string.Join("\n", GetSelectedModNames()) + "\n\nContinue?",
                "Uninstall Selected Modules", MessageBoxButton.YesNo, MessageBoxImage.Warning) != MessageBoxResult.Yes) return;

            SetBusy(true, "Uninstalling selected modules...");
            _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(180, 83, 9));
            _lblInstallMsg.Text = "Uninstalling selected modules...";
            try
            {
                if (await RunCmdAsync("ssh", string.Format("{0} root@{1} \"rm -rf /tmp/ds7v2 && mkdir -p /tmp/ds7v2\"", SshOpts(), ip), _pkgRoot) != 0 ||
                    await RunCmdAsync("scp", string.Format("{0} -r nac root@{1}:/tmp/ds7v2/", SshOpts(), ip), _pkgRoot) != 0)
                {
                    _lblInstallMsg.Text = "Could not connect to vehicle (" + ip + "). Check your OPEN-MY-NAC Wi-Fi connection.";
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (!_logOpen) ToggleLog();
                    return;
                }

                int rc = await RunCmdAsync("ssh", string.Format("{0} root@{1} \"sh /tmp/ds7v2/nac/kaldir.sh --only={2} --no-reboot\"", SshOpts(), ip, onlyArg), _pkgRoot);
                if (rc == 0)
                {
                    _lblInstallMsg.Text = "Selected modules restored to factory defaults! Click 'Reboot Vehicle' to apply changes.";
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(21, 128, 61));
                    _btnReboot.Visibility = Visibility.Visible;
                    SetStatus("Selected modules uninstalled.");
                }
                else
                {
                    _lblInstallMsg.Text = "An error occurred during uninstall. Technical Log opened.";
                    _lblInstallMsg.Foreground = new SolidColorBrush(Color.FromRgb(185, 28, 28));
                    if (!_logOpen) ToggleLog();
                }
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        private async Task RebootAsync()
        {
            if (_isBusy) return;
            string ip = _txtIp.Text.Trim();
            SetBusy(true, "Rebooting NAC unit...");
            try
            {
                await RunCmdAsync("ssh", string.Format("{0} root@{1} \"sync; export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/run/dbus/system_bus_socket; /sbin/reboot\"", SshOpts(), ip), _pkgRoot);
                MessageBox.Show("Reboot command sent!\n\nOnce the screen turns off and restarts, unplug the ESP32-S3 board from USB and connect your phone.", "Complete", MessageBoxButton.OK, MessageBoxImage.Information);
                SetStatus("Reboot command sent.");
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
        }

        private async Task UninstallAsync()
        {
            if (_isBusy) return;
            string ip = _txtIp.Text.Trim();
            if (MessageBox.Show("All DS 7 CarPlay & Cluster enhancements will be removed and the vehicle (" + ip + ") will be restored to 100% factory state.\n\nContinue?",
                "Factory Reset", MessageBoxButton.YesNo, MessageBoxImage.Warning) != MessageBoxResult.Yes) return;

            SetBusy(true, "Removing all enhancements...");
            try
            {
                await RunCmdAsync("ssh", string.Format("{0} root@{1} \"rm -rf /tmp/ds7v2 && mkdir -p /tmp/ds7v2\"", SshOpts(), ip), _pkgRoot);
                await RunCmdAsync("scp", string.Format("{0} -r nac root@{1}:/tmp/ds7v2/", SshOpts(), ip), _pkgRoot);
                int rc = await RunCmdAsync("ssh", string.Format("{0} root@{1} \"sh /tmp/ds7v2/nac/kaldir.sh --no-reboot\"", SshOpts(), ip), _pkgRoot);
                if (rc == 0)
                {
                    if (MessageBox.Show("All enhancements have been removed. Reboot the NAC unit now?", "Factory Reset Complete", MessageBoxButton.YesNo, MessageBoxImage.Information) == MessageBoxResult.Yes)
                        await RunCmdAsync("ssh", string.Format("{0} root@{1} \"sync; export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/run/dbus/system_bus_socket; /sbin/reboot\"", SshOpts(), ip), _pkgRoot);
                    SetStatus("Restored to factory state.");
                }
                else if (!_logOpen) ToggleLog();
            }
            finally
            {
                SetBusy(false, _lblStatus.Text);
            }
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
                _btnHealth.IsEnabled = !busy;
                _btnBackupFullTop.IsEnabled = !busy;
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
        Title='DS 7 Crossback — CarPlay, AA &amp; Cluster Setup Wizard v2.0 (by ONEY)'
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
            <TextBlock Text='DS 7 Crossback — Setup Wizard v2.0' FontSize='15.5' FontWeight='Bold' Foreground='#161B26' TextTrimming='CharacterEllipsis'/>
            <TextBlock Text='By ONEY (Türkiye)  •  NAC Wave 4 (44.07 &amp; 44.06)' FontSize='11.2' Foreground='#6B7280' Margin='0,2,0,0' TextTrimming='CharacterEllipsis'/>
          </StackPanel>
        </StackPanel>
        <StackPanel Grid.Column='1' Orientation='Horizontal' VerticalAlignment='Center'>
          <Button x:Name='BtnHealthTop' Content='Health Check' Style='{StaticResource OutlineBtn}' Padding='11,7' FontSize='11.8' Foreground='#15803D' BorderBrush='#BBF7D0' Margin='0,0,6,0'/>
          <Button x:Name='BtnBackupTop' Content='Backup Multimedia' Style='{StaticResource OutlineBtn}' Padding='11,7' FontSize='11.8' Margin='0,0,6,0' ToolTip='Saves a read-only ZIP backup of vehicle multimedia system/QML files to your Desktop'/>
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
        <Border Background='White' BorderBrush='#E6E1D6' BorderThickness='1' CornerRadius='14' Padding='28,24'>
          <StackPanel>
            <TextBlock Text='Before You Begin: NAC Firmware Version' FontSize='18' FontWeight='Bold' Foreground='#161B26'/>
            <TextBlock Text='Check your firmware version on the car screen under Settings → System Settings → System Configuration → View.'
                       Foreground='#525B6C' FontSize='13' TextWrapping='Wrap' Margin='0,6,0,20'/>

            <Grid>
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width='*'/>
                <ColumnDefinition Width='16'/>
                <ColumnDefinition Width='*'/>
              </Grid.ColumnDefinitions>

              <!-- Supported 44.x -->
              <Border Grid.Column='0' Background='#F0FDF4' BorderBrush='#BBF7D0' BorderThickness='1.2' CornerRadius='12' Padding='20'>
                <StackPanel>
                  <TextBlock Text='My version is 44.07.33.32 or 44.06.44.22' FontSize='14.2' FontWeight='Bold' Foreground='#166534'/>
                  <TextBlock Text='You can start right away. 44.07.33.32 supports the full suite; 44.06.44.22 automatically installs Core Features (Full Screen, 49 Hz, Cluster Map, Media).'
                             Foreground='#15803D' FontSize='11.8' TextWrapping='Wrap' Margin='0,8,0,16'/>
                  <Button x:Name='BtnVersionOk' Content='Start Setup →' Style='{StaticResource PrimaryBtn}' Background='#15803D'/>
                </StackPanel>
              </Border>

              <!-- Older 42.x -->
              <Border Grid.Column='2' Background='#FDFBF7' BorderBrush='#E6DFD1' BorderThickness='1.2' CornerRadius='12' Padding='20'>
                <StackPanel>
                  <TextBlock Text='My version is older than 44 (42.x, etc.)' FontSize='14.2' FontWeight='Bold' Foreground='#161B26'/>
                  <TextBlock Text='42.x firmware is not supported. Update to 44.06.44.22_NAC-r0 first; use the tools below to download the 44.06.44.22 firmware and license file.'
                             Foreground='#525B6C' FontSize='11.8' TextWrapping='Wrap' Margin='0,8,0,16'/>
                  <StackPanel Orientation='Horizontal'>
                    <Button x:Name='BtnOpenNacPdf' Content='Update Guide' Style='{StaticResource OutlineBtn}' Margin='0,0,8,0'/>
                    <Button x:Name='BtnVersionOld' Content='44.06.44.22 License Tool' Style='{StaticResource OutlineBtn}'/>
                  </StackPanel>
                </StackPanel>
              </Border>
            </Grid>

            <!-- Collapsible UIN & Update Helper Box -->
            <Border x:Name='UinPanel' Visibility='Collapsed' Background='#FBF8F1' BorderBrush='#E3D4B7' BorderThickness='1' CornerRadius='10' Padding='16' Margin='0,14,0,0'>
              <StackPanel>
                <DockPanel>
                  <TextBlock Text='44.06.44.22_NAC-r0 License Downloader (via UIN Code)' FontWeight='Bold' Foreground='#7C5B26' FontSize='13' VerticalAlignment='Center'/>
                  <Button x:Name='BtnOpenNacSite' Content='Download 44.06.44.22 Firmware' Style='{StaticResource GhostBtn}' HorizontalAlignment='Right' Foreground='#9E7636'/>
                </DockPanel>
                <TextBlock Text='Copy SWL + UpdateInfo.xml to a FAT32 (MBR) USB drive; place the downloaded .key file inside the license/ folder on the USB root and plug it into the car (or try without a license folder using a phone Wi-Fi Hotspot).'
                           FontSize='11.3' Foreground='#525B6C' TextWrapping='Wrap' Margin='0,6,0,8'/>
                <StackPanel Orientation='Horizontal' Margin='0,2,0,6'>
                  <TextBox x:Name='TxtUin' Width='290' Height='34' FontFamily='Consolas' FontSize='13.5' FontWeight='Bold' VerticalContentAlignment='Center' Padding='10,0' MaxLength='20' BorderBrush='#D8CCB8'/>
                  <Button x:Name='BtnUinDownload' Content='Download 44.06.44.22 License' Style='{StaticResource PrimaryBtn}' IsEnabled='False' Margin='10,0,0,0' Padding='16,6'/>
                </StackPanel>
                <TextBlock x:Name='LblUinMsg' Text='Enter the 20-character code after instkey_ on your USB drive (e.g., 0D0123456789ABCDEF01)' FontSize='11.2' Foreground='#64748B'/>
              </StackPanel>
            </Border>
          </StackPanel>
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
                  <CheckBox x:Name='ChkStandby' IsChecked='True' Cursor='Hand' Content='DS 7 B.R.M. Night Standby Screen (Dark)' FontSize='12.2' FontWeight='SemiBold' Foreground='#161B26' Margin='0,0,0,7' ToolTip='Displays a DS 7 B.R.M.-inspired Clous de Paris live analog + digital clock in Dark mode while keeping the top climate bar and tap-to-wake intact. (44.07.33.32)'/>
                  <CheckBox x:Name='ChkRadio' IsChecked='False' Cursor='Hand' Content='Turkey FM Radio Extra Station Logos (Optional)' FontSize='12.2' FontWeight='SemiBold' Foreground='#374151' Margin='0,0,0,7' ToolTip='Adds Kral Pop, Metro FM, TRT Radyo 3, Radyo Fenomen, and Power FM (30CA) station logos without touching the 23 stock Turkey radio logos. (Optional)'/>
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

            <CheckBox x:Name='ChkBackup' IsChecked='True' Content='Automatically back up original factory files before installing (recommended)' FontSize='12.2' Foreground='#374151' Margin='2,0,0,12'/>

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
