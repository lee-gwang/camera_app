using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;
using NotifyIcon = System.Windows.Forms.NotifyIcon;
using ContextMenuStrip = System.Windows.Forms.ContextMenuStrip;

namespace CatCamDesktop
{
    public class CatCamApplication
    {
        private AppConfig _cfg;
        private FirebaseHomeClient _fb;
        private FloatingCatWindow _catWin;
        private DashboardWindow _dashWin;
        private LiveCameraHost _camHost;
        private NotifyIcon _tray;
        private DispatcherTimer _syncTimer;
        private HomeSnapshot _latestSnap;

        [STAThread]
        public static void Main(string[] args)
        {
            bool createdNew;
            using (var mutex = new Mutex(true, "CatCamDesktopSingleInstanceMutex", out createdNew))
            {
                if (!createdNew)
                {
                    MessageBox.Show(
                        "냥캠 데스크톱이 이미 실행 중이에요!\n바탕화면의 고양이 또는 오른쪽 아래 트레이 아이콘을 확인해 주세요.",
                        "냥캠 데스크톱",
                        MessageBoxButton.OK,
                        MessageBoxImage.Information);
                    return;
                }

                var app = new Application();
                app.ShutdownMode = ShutdownMode.OnExplicitShutdown;

                AppDomain.CurrentDomain.UnhandledException += delegate(object s, UnhandledExceptionEventArgs ue)
                {
                    LogCrash("AppDomain", ue.ExceptionObject as Exception);
                };
                app.DispatcherUnhandledException += delegate(object s, System.Windows.Threading.DispatcherUnhandledExceptionEventArgs de)
                {
                    LogCrash("Dispatcher", de.Exception);
                };

                var controller = new CatCamApplication();
                controller.Start(app);
                app.Run();
            }
        }

        private static void LogCrash(string tag, Exception ex)
        {
            try
            {
                string path = Path.Combine(ConfigStore.DataDir, "error.log");
                File.AppendAllText(path, DateTime.Now.ToString("s") + " [" + tag + "] " + (ex != null ? ex.ToString() : "null") + Environment.NewLine);
            }
            catch { }
        }

        private void Start(Application app)
        {
            string exeDir = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location) ?? AppDomain.CurrentDomain.BaseDirectory;
            EnvConfig.Load(exeDir);
            _cfg = ConfigStore.Load();
            _fb = new FirebaseHomeClient(_cfg);
            _camHost = new LiveCameraHost(_fb);

            _catWin = new FloatingCatWindow(_cfg);
            _dashWin = new DashboardWindow(_cfg, _fb, _catWin, _camHost);

            _catWin.OpenDashboardRequested += ShowDashboard;
            _catWin.OpenCameraRequested += OpenPrimaryCamera;
            _catWin.ManualModeSelected += delegate(CatAnimMode mode)
            {
                _cfg.ManualMode = mode.ToString().ToLowerInvariant();
                ConfigStore.Save(_cfg);
                _catWin.SetDisplayStatus(mode, CatStatusHelper.ShortLabel(mode));
                _dashWin.UpdateSnapshot(_latestSnap, mode, CatStatusHelper.DisplayTitle(_cfg.ManualMode, mode));
            };
            _catWin.ExitRequested += delegate { ShutdownAll(app); };
            _dashWin.RefreshHomeRequested += delegate { Task unused = PollHomeOnceAsync(); };

            SetupTray(app);
            _catWin.Show();

            // 아직 폰/집이 연결 안 된 상태면 첫 실행 때 대시보드(QR 화면)도 같이 띄운다.
            if (string.IsNullOrEmpty(_cfg.HomeId))
            {
                CatAnimMode initMode = CatStatusHelper.FromPetStatus(_cfg.ManualMode);
                _dashWin.UpdateSnapshot(null, initMode, CatStatusHelper.DisplayTitle(_cfg.ManualMode, initMode));
                ShowDashboard();
            }
            else
            {
                Task unused = PollHomeOnceAsync();
            }

            _syncTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(4) };
            _syncTimer.Tick += delegate { Task unused = PollHomeOnceAsync(); };
            _syncTimer.Start();
        }

        private async Task PollHomeOnceAsync()
        {
            if (string.IsNullOrEmpty(_cfg.HomeId) || !_fb.IsConfigured) return;
            try
            {
                HomeSnapshot snap = await _fb.GetHomeAsync(_cfg.HomeId);
                if (snap == null) return;
                if (string.IsNullOrEmpty(snap.HomeId))
                {
                    // 폰에서 이 PC 연결을 해제했음 → 로컬 집 정보 정리 및 미리보기 전환
                    _latestSnap = null;
                    _cfg.HomeId = "";
                    ConfigStore.Save(_cfg);
                    CatAnimMode m = CatStatusHelper.FromPetStatus(_cfg.ManualMode);
                    _catWin.SetDisplayStatus(m, CatStatusHelper.ShortLabel(m));
                    _dashWin.OnRemoteDisconnected();
                    return;
                }
                _latestSnap = snap;
                CatAnimMode mode = CatStatusHelper.FromPetStatus(snap.StatusKey);
                string title = CatStatusHelper.DisplayTitle(snap.StatusKey, mode);
                _catWin.SetDisplayStatus(mode, CatStatusHelper.ShortLabel(mode));
                _dashWin.UpdateSnapshot(snap, mode, title);
            }
            catch { }
        }

        private void ShowDashboard()
        {
            if (!_dashWin.IsVisible) _dashWin.Show();
            if (_dashWin.WindowState == WindowState.Minimized) _dashWin.WindowState = WindowState.Normal;
            _dashWin.Activate();
        }

        private void OpenPrimaryCamera()
        {
            PairCameraInfo target = null;
            if (_latestSnap != null && _latestSnap.Cameras != null && _latestSnap.Cameras.Count > 0)
            {
                target = _latestSnap.Cameras[0];
            }
            else if (_cfg.LocalCameraUris.Count > 0)
            {
                var p = InviteParser.Parse(_cfg.LocalCameraUris[0]);
                if (p != null) target = p.Camera;
            }

            if (target == null)
            {
                ShowDashboard();
                MessageBox.Show("먼저 대시보드 QR을 폰 냥캠 앱으로 찍어서 연결해 주세요!", "냥캠 데스크톱", MessageBoxButton.OK, MessageBoxImage.Information);
                return;
            }
            _camHost.OpenViewer(target, _cfg.PcName);
        }

        private void SetupTray(Application app)
        {
            var menu = new ContextMenuStrip();
            menu.Items.Add("냥캠 대시보드 / QR 연결", null, delegate { ShowDashboard(); });
            menu.Items.Add("실시간 카메라 보기", null, delegate { OpenPrimaryCamera(); });
            menu.Items.Add("-");
            menu.Items.Add("고양이 위치 초기화", null, delegate { _catWin.ResetPosition(); });
            menu.Items.Add("끝내기", null, delegate { ShutdownAll(app); });

            _tray = new NotifyIcon
            {
                Text = "냥캠 데스크톱",
                Icon = CreateCheeseCatIcon(),
                ContextMenuStrip = menu,
                Visible = true
            };
            _tray.DoubleClick += delegate { ShowDashboard(); };
        }

        private void ShutdownAll(Application app)
        {
            try { if (_syncTimer != null) _syncTimer.Stop(); } catch { }
            try { if (_tray != null) { _tray.Visible = false; _tray.Dispose(); } } catch { }
            try { if (_camHost != null) _camHost.Dispose(); } catch { }
            try { if (_catWin != null) _catWin.Close(); } catch { }
            app.Shutdown();
        }

        public static Icon CreateCheeseCatIcon()
        {
            using (var bmp = new Bitmap(32, 32))
            using (var g = Graphics.FromImage(bmp))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.Clear(Color.Transparent);

                using (var fur = new SolidBrush(Color.FromArgb(255, 169, 64)))
                using (var pink = new SolidBrush(Color.FromArgb(255, 149, 168)))
                using (var eye = new SolidBrush(Color.FromArgb(21, 27, 36)))
                {
                    g.FillPolygon(fur, new[] { new System.Drawing.Point(5, 14), new System.Drawing.Point(7, 3), new System.Drawing.Point(14, 10) });
                    g.FillPolygon(fur, new[] { new System.Drawing.Point(27, 14), new System.Drawing.Point(25, 3), new System.Drawing.Point(18, 10) });
                    g.FillEllipse(fur, 4, 8, 24, 21);
                    g.FillEllipse(eye, 10, 15, 3, 4);
                    g.FillEllipse(eye, 19, 15, 3, 4);
                    g.FillEllipse(pink, 14, 20, 4, 3);
                }

                IntPtr hIcon = bmp.GetHicon();
                return Icon.FromHandle(hIcon);
            }
        }
    }
}
