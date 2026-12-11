using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Threading;
using NotifyIcon = System.Windows.Forms.NotifyIcon;
using ContextMenuStrip = System.Windows.Forms.ContextMenuStrip;
using ToolTipIcon = System.Windows.Forms.ToolTipIcon;

namespace CatCamDesktop
{
    public class CatCamApplication
    {
        private const string MutexName = "CatCamDesktopSingleInstanceMutex";
        private const string ActivateEventName = "CatCamDesktopActivateEvent";
        private const string AckEventName = "CatCamDesktopAckEvent";

        [DllImport("user32.dll")]
        private static extern bool IsWindowVisible(IntPtr hWnd);

        [DllImport("user32.dll")]
        private static extern bool SetForegroundWindow(IntPtr hWnd);

        private AppConfig _cfg;
        private FirebaseHomeClient _fb;
        private FloatingCatWindow _catWin;
        private DashboardWindow _dashWin;
        private LiveCameraHost _camHost;
        private NotifyIcon _tray;
        private DispatcherTimer _syncTimer;
        private DispatcherTimer _aiExpireTimer;
        private HomeSnapshot _latestSnap;
        private bool _dcAiDetected;
        private string _dcAiMode = "walk";
        private string _dcAiSummary = "";
        private long _dcAiAtMs;
        private string _dcAiCamName = "";
        private EventWaitHandle _activateEvent;
        private EventWaitHandle _ackEvent;
        private RegisteredWaitHandle _activateWait;
        private bool _closingHintShown;

        [STAThread]
        public static void Main(string[] args)
        {
            bool startMinimized = false;
            if (args != null)
            {
                for (int i = 0; i < args.Length; i++)
                {
                    if (string.Equals(args[i], "--background", StringComparison.OrdinalIgnoreCase))
                    {
                        startMinimized = true;
                    }
                }
            }

            bool createdNew;
            Mutex mutex = new Mutex(true, MutexName, out createdNew);
            if (!createdNew)
            {
                // 이미 켜진 프로세스에게 창 띄우기 요청 → 600ms 안에 실제 창 표시 응답(Ack)이 오면 종료,
                // 응답이 없거나 먹통/격리 상태면 기존 프로세스를 정리하고 내가 새로 켜진다.
                bool acked = TryActivateExistingInstance();
                if (acked)
                {
                    mutex.Dispose();
                    return;
                }

                KillOtherInstances();
                mutex.Dispose();
                mutex = new Mutex(true, MutexName, out createdNew);
            }

            try
            {
                var app = new Application();
                app.ShutdownMode = ShutdownMode.OnExplicitShutdown;

                AppDomain.CurrentDomain.UnhandledException += delegate(object s, UnhandledExceptionEventArgs ue)
                {
                    LogCrash("AppDomain", ue.ExceptionObject as Exception);
                };
                AppDomain.CurrentDomain.ProcessExit += delegate(object s, EventArgs pe)
                {
                    LogTrace("ProcessExit");
                };
                app.DispatcherUnhandledException += delegate(object s, System.Windows.Threading.DispatcherUnhandledExceptionEventArgs de)
                {
                    LogCrash("Dispatcher", de.Exception);
                };
                app.Exit += delegate(object s, ExitEventArgs ee)
                {
                    LogTrace("AppExit code=" + ee.ApplicationExitCode);
                };

                LogTrace("Main start bg=" + startMinimized);
                var controller = new CatCamApplication();
                controller.Start(app, startMinimized);
                LogTrace("Entering app.Run");
                app.Run();
                LogTrace("Left app.Run");
            }
            finally
            {
                try { mutex.ReleaseMutex(); } catch { }
                mutex.Dispose();
            }
        }

        private static bool TryActivateExistingInstance()
        {
            try
            {
                EventWaitHandle ack = null;
                try { ack = EventWaitHandle.OpenExisting(AckEventName); }
                catch { ack = new EventWaitHandle(false, EventResetMode.AutoReset, AckEventName); }

                using (ack)
                {
                    ack.Reset();
                    using (EventWaitHandle ev = EventWaitHandle.OpenExisting(ActivateEventName))
                    {
                        ev.Set();
                    }
                    return ack.WaitOne(650);
                }
            }
            catch
            {
                return false;
            }
        }

        private static void KillOtherInstances()
        {
            int me = Process.GetCurrentProcess().Id;
            string myName = Process.GetCurrentProcess().ProcessName;
            Process[] list = Process.GetProcessesByName(myName);
            for (int i = 0; i < list.Length; i++)
            {
                Process p = list[i];
                if (p.Id == me) continue;
                try
                {
                    p.Kill();
                    p.WaitForExit(2000);
                }
                catch { }
            }
            Thread.Sleep(150);
        }

        private static void LogTrace(string msg)
        {
            try
            {
                string path = Path.Combine(ConfigStore.DataDir, "trace.log");
                File.AppendAllText(path, DateTime.Now.ToString("HH:mm:ss.fff") + " [pid=" + System.Diagnostics.Process.GetCurrentProcess().Id + "] " + msg + Environment.NewLine);
            }
            catch { }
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

        private void Start(Application app, bool startMinimized)
        {
            string exeDir = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location) ?? AppDomain.CurrentDomain.BaseDirectory;
            EnvConfig.Load(exeDir);
            _cfg = ConfigStore.Load();
            if (!EnvConfig.ShowDevTools && _cfg.AiDeveloperMode)
            {
                _cfg.AiDeveloperMode = false;
                ConfigStore.Save(_cfg);
            }
            _fb = new FirebaseHomeClient(_cfg);
            _camHost = new LiveCameraHost(_fb);

            _catWin = new FloatingCatWindow(_cfg);
            _dashWin = new DashboardWindow(_cfg, _fb, _catWin, _camHost);

            _catWin.OpenDashboardRequested += ShowDashboard;
            _catWin.OpenCameraRequested += OpenPrimaryCamera;
            _catWin.ManualModeSelected += delegate(CatAnimMode mode)
            {
                if (_cfg.AiDeveloperMode) return;
                _cfg.ManualMode = mode.ToString().ToLowerInvariant();
                ConfigStore.Save(_cfg);
                _catWin.SetDisplayStatus(mode, CatStatusHelper.ShortLabel(mode));
                _dashWin.UpdateSnapshot(_latestSnap, mode, CatStatusHelper.DisplayTitle(_cfg.ManualMode, mode));
                _dashWin.SyncPreviewMode(mode);
            };
            _dashWin.AiDeveloperModeChanged += delegate
            {
                ApplyCurrentDisplayState();
            };
            Action<CatSkin> applySkin = delegate(CatSkin skin)
            {
                _cfg.CatSkin = CatSkinHelper.Key(skin);
                ConfigStore.Save(_cfg);
                _catWin.SetSkin(skin);
                _dashWin.ApplySkinUi(skin);
            };
            Action<string> applyBreed = delegate(string breedId)
            {
                _cfg.CatBreed = breedId;
                ConfigStore.Save(_cfg);
                CatSkin curSkin = CatSkinHelper.Parse(_cfg.CatSkin);
                _catWin.SetBreed(breedId);
                _dashWin.ApplySkinUi(curSkin);
            };
            _catWin.SkinSelected += applySkin;
            _dashWin.SkinSelected += applySkin;
            _catWin.BreedSelected += applyBreed;
            _dashWin.BreedSelected += applyBreed;
            _catWin.ExitRequested += delegate { ShutdownAll(app); };
            _dashWin.RefreshHomeRequested += delegate { Task unused = PollHomeOnceAsync(); };
            _dashWin.HiddenToTray += delegate
            {
                if (!_closingHintShown && _tray != null)
                {
                    _closingHintShown = true;
                    _tray.ShowBalloonTip(2500, "냥캠 데스크톱", "고양이는 바탕화면에 계속 떠 있어요. 아이콘을 다시 누르면 창이 열립니다.", ToolTipIcon.Info);
                }
            };

            // 다른 프로세스가 실행되면 이 이벤트를 신호해 기존 창을 앞으로 띄우고 Ack로 응답한다.
            _activateEvent = new EventWaitHandle(false, EventResetMode.AutoReset, ActivateEventName);
            _ackEvent = new EventWaitHandle(false, EventResetMode.AutoReset, AckEventName);
            _activateWait = ThreadPool.RegisterWaitForSingleObject(
                _activateEvent,
                delegate(object state, bool timedOut)
                {
                    if (timedOut) return;
                    try
                    {
                        app.Dispatcher.BeginInvoke(new Action(delegate
                        {
                            EnsureCatVisible();
                            ShowDashboard();
                            IntPtr dh = new WindowInteropHelper(_dashWin).Handle;
                            IntPtr ch = new WindowInteropHelper(_catWin).Handle;
                            if (dh != IntPtr.Zero && IsWindowVisible(dh) && ch != IntPtr.Zero && IsWindowVisible(ch))
                            {
                                try { _ackEvent.Set(); } catch { }
                            }
                        }));
                    }
                    catch { }
                },
                null,
                -1,
                false);

            SetupTray(app);
            _catWin.Show();
            LogTrace("CatWin shown at " + _catWin.Left + "," + _catWin.Top + " size=" + _catWin.Width + "x" + _catWin.Height);

            ApplyCurrentDisplayState();

            if (!string.IsNullOrEmpty(_cfg.HomeId))
            {
                Task unused = PollHomeOnceAsync();
            }

            // 자동 실행(--background)이 아니라 사용자가 직접 켰으면 대시보드 창도 바로 보여준다.
            if (!startMinimized || string.IsNullOrEmpty(_cfg.HomeId))
            {
                ShowDashboard();
            }

            _camHost.DataChannelStateChanged += delegate(bool connected)
            {
                app.Dispatcher.BeginInvoke(new Action(delegate
                {
                    LogTrace("WebRTC DataChannel state=" + (connected ? "CONNECTED" : "DISCONNECTED"));
                }));
            };
            _camHost.AiEventReceived += delegate(bool detected, string mode, string summary, string camName, long atMs)
            {
                app.Dispatcher.BeginInvoke(new Action(delegate
                {
                    _dcAiDetected = detected && !string.IsNullOrEmpty(mode) && mode != "none";
                    _dcAiMode = _dcAiDetected ? mode : "walk";
                    _dcAiSummary = _dcAiDetected ? (summary ?? "") : "";
                    _dcAiAtMs = atMs;
                    _dcAiCamName = camName ?? "";
                    if (_latestSnap != null)
                    {
                        _latestSnap.AiLiveDetected = _dcAiDetected;
                        _latestSnap.AiLiveMode = _dcAiMode;
                        _latestSnap.AiLiveAtMs = _dcAiAtMs;
                        _latestSnap.AiLiveCameraName = _dcAiCamName;
                    }
                    ApplyCurrentDisplayState();
                    LogTrace("DataChannel AI event detected=" + _dcAiDetected + " mode=" + _dcAiMode + " summary=" + _dcAiSummary);
                }));
            };

            // AI 상태 폴링은 하지 않으며, 집 메타(카메라/가족/수동 상태)만 10분마다 동기화한다.
            _syncTimer = new DispatcherTimer { Interval = TimeSpan.FromMinutes(10) };
            _syncTimer.Tick += delegate { Task unused = PollHomeOnceAsync(); };
            _syncTimer.Start();

            // 일반 행동은 3분(180초) 경과 시 기본 상태로 복귀, 낮잠(sleep)은 깨어날 때까지 유지
            _aiExpireTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(5) };
            _aiExpireTimer.Tick += delegate
            {
                if (_latestSnap == null || !_latestSnap.AiLiveDetected || _latestSnap.AiLiveAtMs <= 0) return;
                if (string.Equals(_latestSnap.AiLiveMode, "sleep", StringComparison.OrdinalIgnoreCase)) return;
                long nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                if (nowMs - _latestSnap.AiLiveAtMs >= 180000)
                {
                    _dcAiDetected = false;
                    _dcAiMode = "walk";
                    _dcAiSummary = "";
                    _latestSnap.AiLiveDetected = false;
                    _latestSnap.AiLiveMode = "walk";
                    ApplyCurrentDisplayState();
                }
            };
            _aiExpireTimer.Start();
        }

        private void EnsureCatVisible()
        {
            if (!_catWin.IsVisible) _catWin.Show();
            _catWin.EnsureOnScreen();
            _catWin.Topmost = _cfg.Topmost;
        }

        private async Task PollHomeOnceAsync()
        {
            if (string.IsNullOrEmpty(_cfg.HomeId) || !_fb.IsConfigured) return;
            try
            {
                // PC는 AI 상태를 Firestore로 폴링하지 않고 WebRTC DataChannel로만 수신한다.
                HomeSnapshot snap = await _fb.GetHomeAsync(_cfg.HomeId, includeAiState: false);
                if (snap == null) return;
                if (string.IsNullOrEmpty(snap.HomeId))
                {
                    if (_camHost != null) _camHost.StopBackgroundDataChannel();
                    _latestSnap = null;
                    _cfg.HomeId = "";
                    ConfigStore.Save(_cfg);
                    CatAnimMode m = CatStatusHelper.FromPetStatus(_cfg.ManualMode);
                    _catWin.SetDisplayStatus(m, CatStatusHelper.ShortLabel(m));
                    _dashWin.OnRemoteDisconnected();
                    return;
                }
                if (_dcAiAtMs > 0)
                {
                    long nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                    bool fresh = _dcAiDetected &&
                        (string.Equals(_dcAiMode, "sleep", StringComparison.OrdinalIgnoreCase) || (nowMs - _dcAiAtMs) < 180000);
                    snap.AiLiveDetected = fresh;
                    snap.AiLiveMode = fresh ? _dcAiMode : "walk";
                    snap.AiLiveAtMs = _dcAiAtMs;
                    snap.AiLiveCameraName = _dcAiCamName;
                }
                _latestSnap = snap;
                if (_camHost != null)
                {
                    if (snap.Cameras.Count > 0)
                    {
                        _camHost.StartBackgroundDataChannel(snap.Cameras[0], _cfg.PcName);
                    }
                    else
                    {
                        _camHost.StopBackgroundDataChannel();
                    }
                }
                ApplyCurrentDisplayState();
                LogTrace("PollHome ok status=" + snap.StatusKey + " cams=" + snap.Cameras.Count + " catSize=" + _catWin.ActualWidth + "x" + _catWin.ActualHeight + " dashVis=" + _dashWin.IsVisible);
            }
            catch (Exception ex) { LogTrace("PollHome err=" + ex.Message); }
        }

        private void ApplyCurrentDisplayState()
        {
            if (_cfg.AiDeveloperMode)
            {
                bool aiActive = _latestSnap != null && _latestSnap.AiLiveDetected;
                CatAnimMode mode = aiActive
                    ? CatStatusHelper.FromPetStatus(_latestSnap.AiLiveMode)
                    : CatAnimMode.Walk;
                string bubbleText = (aiActive && !string.IsNullOrWhiteSpace(_dcAiSummary))
                    ? _dcAiSummary
                    : "";
                string title = aiActive
                    ? "AI 감지: " + (!string.IsNullOrWhiteSpace(_dcAiSummary)
                        ? _dcAiSummary
                        : CatStatusHelper.DisplayTitle(_latestSnap.AiLiveMode, mode))
                    : "산책 중 (AI 대기 기본값)";
                _catWin.SetDisplayStatus(mode, CatStatusHelper.ShortLabel(mode), bubbleText);
                _dashWin.UpdateSnapshot(_latestSnap, mode, title);
                return;
            }

            if (_latestSnap != null && !string.IsNullOrEmpty(_latestSnap.HomeId))
            {
                bool aiActive = _latestSnap.AiLiveDetected;
                CatAnimMode mode = aiActive
                    ? CatStatusHelper.FromPetStatus(_latestSnap.AiLiveMode)
                    : CatStatusHelper.FromPetStatus(_latestSnap.StatusKey);
                string bubbleText = (aiActive && !string.IsNullOrWhiteSpace(_dcAiSummary))
                    ? _dcAiSummary
                    : "";
                string title = aiActive && !string.IsNullOrWhiteSpace(_dcAiSummary)
                    ? _dcAiSummary
                    : CatStatusHelper.DisplayTitle(aiActive ? _latestSnap.AiLiveMode : _latestSnap.StatusKey, mode);
                _catWin.SetDisplayStatus(mode, CatStatusHelper.ShortLabel(mode), bubbleText);
                _dashWin.UpdateSnapshot(_latestSnap, mode, title);
            }
            else
            {
                CatAnimMode initMode = CatStatusHelper.FromPetStatus(_cfg.ManualMode);
                _catWin.SetDisplayStatus(initMode, CatStatusHelper.ShortLabel(initMode));
                _dashWin.UpdateSnapshot(null, initMode, CatStatusHelper.DisplayTitle(_cfg.ManualMode, initMode));
            }
        }

        private void ShowDashboard()
        {
            if (!_dashWin.IsVisible) _dashWin.Show();
            if (_dashWin.WindowState == WindowState.Minimized) _dashWin.WindowState = WindowState.Normal;
            _dashWin.Topmost = true;
            _dashWin.Activate();
            _dashWin.Topmost = false;
            IntPtr ch = new WindowInteropHelper(_catWin).Handle;
            IntPtr dh = new WindowInteropHelper(_dashWin).Handle;
            if (dh != IntPtr.Zero) SetForegroundWindow(dh);
            LogTrace("ShowDashboard visible=" + _dashWin.IsVisible + " pos=" + _dashWin.Left + "," + _dashWin.Top + " state=" + _dashWin.WindowState + " catHwnd=" + ch + " dashHwnd=" + dh);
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
            menu.Items.Add("냥캠 창 열기", null, delegate { EnsureCatVisible(); ShowDashboard(); });
            menu.Items.Add("실시간 카메라 보기", null, delegate { OpenPrimaryCamera(); });
            menu.Items.Add("-");
            menu.Items.Add("고양이 위치 초기화", null, delegate { _catWin.ResetPosition(); });
            menu.Items.Add("완전히 끝내기", null, delegate { ShutdownAll(app); });

            _tray = new NotifyIcon
            {
                Text = "냥캠 데스크톱",
                Icon = CreateCheeseCatIcon(),
                ContextMenuStrip = menu,
                Visible = true
            };
            _tray.DoubleClick += delegate { EnsureCatVisible(); ShowDashboard(); };
        }

        private void ShutdownAll(Application app)
        {
            LogTrace("ShutdownAll called");
            try { if (_syncTimer != null) _syncTimer.Stop(); } catch { }
            try { if (_aiExpireTimer != null) _aiExpireTimer.Stop(); } catch { }
            try { if (_activateWait != null) _activateWait.Unregister(null); } catch { }
            try { if (_activateEvent != null) _activateEvent.Dispose(); } catch { }
            try { if (_ackEvent != null) _ackEvent.Dispose(); } catch { }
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
