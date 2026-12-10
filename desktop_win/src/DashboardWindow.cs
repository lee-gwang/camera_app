using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using AForge.Video;
using AForge.Video.DirectShow;
using Microsoft.Win32;
using ZXing;
using Color = System.Windows.Media.Color;
using Brushes = System.Windows.Media.Brushes;
using FontFamily = System.Windows.Media.FontFamily;
using HorizontalAlignment = System.Windows.HorizontalAlignment;
using Orientation = System.Windows.Controls.Orientation;

namespace CatCamDesktop
{
    public class DashboardWindow : Window
    {
        private static readonly Color BgPage = Color.FromRgb(0xF5, 0xF6, 0xF8);
        private static readonly Color BgCard = Colors.White;
        private static readonly Color BgTile = Color.FromRgb(0xF2, 0xF4, 0xF6);
        private static readonly Color TossBlue = Color.FromRgb(0x31, 0x82, 0xF6);
        private static readonly Color TossBlueSoft = Color.FromRgb(0xE8, 0xF3, 0xFF);
        private static readonly Color TossBlueText = Color.FromRgb(0x1B, 0x64, 0xDA);
        private static readonly Color Ink900 = Color.FromRgb(0x19, 0x1F, 0x28);
        private static readonly Color Ink700 = Color.FromRgb(0x33, 0x3D, 0x4B);
        private static readonly Color Ink500 = Color.FromRgb(0x8B, 0x95, 0xA1);
        private static readonly Color GreenMain = Color.FromRgb(0x2E, 0xB8, 0x75);
        private static readonly Color GreenSoft = Color.FromRgb(0xE6, 0xF7, 0xEE);
        private static readonly Color RedMain = Color.FromRgb(0xF0, 0x44, 0x52);

        private readonly AppConfig _cfg;
        private readonly FirebaseHomeClient _fb;
        private readonly FloatingCatWindow _catWin;
        private readonly LiveCameraHost _camHost;

        private CatVisualCanvas _previewCat;
        private TextBlock _connBadgeText;
        private Border _connBadge;
        private TextBlock _statusHeadline;
        private TextBlock _statusSub;
        private TextBlock _membersText;
        private TextBox _pcNameBox;
        private TextBox _linkBox;
        private TextBlock _pairFeedback;
        private Border _pairFeedbackBox;
        private StackPanel _camerasPanel;
        private CheckBox _chkTopmost;
        private CheckBox _chkAutoStart;
        private Slider _sizeSlider;

        // 웹캠 QR 스캔용
        private Border _webcamBox;
        private System.Windows.Controls.Image _webcamImage;
        private Button _webcamBtn;
        private ComboBox _camSelect;
        private FilterInfoCollection _videoDevices;
        private VideoCaptureDevice _captureDevice;
        private bool _webcamRunning;
        private DateTime _lastScanAttempt = DateTime.MinValue;
        private bool _qrHandling;
        private HomeSnapshot _lastSnap;

        public event Action RefreshHomeRequested;

        public DashboardWindow(AppConfig cfg, FirebaseHomeClient fb, FloatingCatWindow catWin, LiveCameraHost camHost)
        {
            _cfg = cfg;
            _fb = fb;
            _catWin = catWin;
            _camHost = camHost;

            Title = "냥캠 데스크톱";
            Width = 540;
            Height = 760;
            MinWidth = 480;
            MinHeight = 620;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Background = new SolidColorBrush(BgPage);
            FontFamily = new FontFamily("Malgun Gothic");

            KeyDown += OnKeyDownHandler;
            Closing += OnWindowClosing;

            BuildUi();
        }

        private void OnKeyDownHandler(object sender, KeyEventArgs e)
        {
            if (e.Key == Key.V && (Keyboard.Modifiers & ModifierKeys.Control) == ModifierKeys.Control)
            {
                if (!(_linkBox != null && _linkBox.IsFocused))
                {
                    PasteQrFromClipboard();
                }
            }
        }

        private void OnWindowClosing(object sender, System.ComponentModel.CancelEventArgs e)
        {
            StopWebcam();
            e.Cancel = true;
            Hide();
        }

        public void UpdateSnapshot(HomeSnapshot snap, CatAnimMode activeMode, string statusTitle)
        {
            _lastSnap = snap;
            _previewCat.Mode = activeMode;
            _statusHeadline.Text = statusTitle;

            if (!string.IsNullOrEmpty(_cfg.HomeId) && snap != null)
            {
                _connBadge.Background = new SolidColorBrush(GreenSoft);
                _connBadgeText.Foreground = new SolidColorBrush(GreenMain);
                _connBadgeText.Text = "폰과 연결됨";

                string byTxt = string.IsNullOrEmpty(snap.StatusByName) ? "가족" : snap.StatusByName;
                string aiTag = snap.StatusByAi ? " (AI)" : "";
                _statusSub.Text = string.Format("{0}{1}님이 마지막으로 기록했어요", byTxt, aiTag);
                _membersText.Text = snap.MemberNames.Count > 0
                    ? "함께 보는 가족: " + string.Join(", ", snap.MemberNames.ToArray())
                    : "집 연결 완료";
            }
            else
            {
                _connBadge.Background = new SolidColorBrush(TossBlueSoft);
                _connBadgeText.Foreground = new SolidColorBrush(TossBlueText);
                _connBadgeText.Text = "QR 연결 전";
                _statusSub.Text = "아래에서 QR을 찍거나 초대 링크를 붙여넣으면 폰 상태가 그대로 동기화됩니다.";
                _membersText.Text = "현재 바탕화면 미리보기 모드";
            }

            RebuildCameraList(snap);
        }

        private void BuildUi()
        {
            var scroll = new ScrollViewer
            {
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                Padding = new Thickness(20, 18, 20, 24)
            };

            var root = new StackPanel();
            scroll.Content = root;
            Content = scroll;

            // ---- 헤더 ----
            var header = new Grid { Margin = new Thickness(0, 0, 0, 14) };
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var titleStack = new StackPanel();
            titleStack.Children.Add(new TextBlock
            {
                Text = "냥캠 데스크톱",
                FontSize = 22,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(Ink900)
            });
            titleStack.Children.Add(new TextBlock
            {
                Text = "바탕화면에 떠 있는 내 고양이",
                FontSize = 12.5,
                Foreground = new SolidColorBrush(Ink500),
                Margin = new Thickness(0, 2, 0, 0)
            });
            Grid.SetColumn(titleStack, 0);
            header.Children.Add(titleStack);

            _connBadgeText = new TextBlock
            {
                Text = "QR 연결 전",
                FontSize = 12,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(TossBlueText)
            };
            _connBadge = new Border
            {
                Background = new SolidColorBrush(TossBlueSoft),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(12, 6, 12, 6),
                VerticalAlignment = VerticalAlignment.Center,
                Child = _connBadgeText
            };
            Grid.SetColumn(_connBadge, 1);
            header.Children.Add(_connBadge);
            root.Children.Add(header);

            // ---- 1. 고양이 현재 상태 카드 ----
            var statusCard = MakeCard();
            var statusGrid = new Grid();
            statusGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(120) });
            statusGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            _previewCat = new CatVisualCanvas { Width = 112, Height = 112, Mode = CatStatusHelper.FromPetStatus(_cfg.ManualMode) };
            var catFrame = new Border
            {
                Background = new SolidColorBrush(BgTile),
                CornerRadius = new CornerRadius(16),
                Padding = new Thickness(4),
                Child = _previewCat
            };
            Grid.SetColumn(catFrame, 0);
            statusGrid.Children.Add(catFrame);

            var infoStack = new StackPanel { Margin = new Thickness(16, 2, 0, 0), VerticalAlignment = VerticalAlignment.Center };
            _statusHeadline = new TextBlock
            {
                Text = "집에서 노는 중",
                FontSize = 18,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(Ink900)
            };
            _statusSub = new TextBlock
            {
                Text = "폰 냥캠과 연결해 상태를 실시간으로 동기화할 수 있어요.",
                FontSize = 12.5,
                Foreground = new SolidColorBrush(Ink500),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 4, 0, 0)
            };
            _membersText = new TextBlock
            {
                Text = "",
                FontSize = 12,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(TossBlueText),
                Margin = new Thickness(0, 6, 0, 0)
            };
            infoStack.Children.Add(_statusHeadline);
            infoStack.Children.Add(_statusSub);
            infoStack.Children.Add(_membersText);
            Grid.SetColumn(infoStack, 1);
            statusGrid.Children.Add(infoStack);

            var statusOuter = new StackPanel();
            statusOuter.Children.Add(statusGrid);

            statusOuter.Children.Add(new TextBlock
            {
                Text = "바탕화면 고양이 모습 미리 바꾸기",
                FontSize = 12,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(Ink500),
                Margin = new Thickness(0, 14, 0, 8)
            });

            var poseGrid = new Grid();
            for (int i = 0; i < 4; i++) poseGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            AddPoseBtn(poseGrid, 0, "놀고 있음", CatAnimMode.Play);
            AddPoseBtn(poseGrid, 1, "자는 중", CatAnimMode.Sleep);
            AddPoseBtn(poseGrid, 2, "산책 중", CatAnimMode.Walk);
            AddPoseBtn(poseGrid, 3, "병원", CatAnimMode.Hospital);
            statusOuter.Children.Add(poseGrid);

            statusCard.Child = statusOuter;
            root.Children.Add(statusCard);

            // ---- 2. QR / 초대 링크로 내 폰 캐릭터 옮겨오기 카드 ----
            var pairCard = MakeCard();
            var pairStack = new StackPanel();

            pairStack.Children.Add(new TextBlock
            {
                Text = "내 폰 캐릭터 · 집 QR로 옮겨오기",
                FontSize = 16,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(Ink900)
            });
            pairStack.Children.Add(new TextBlock
            {
                Text = "폰 냥캠 앱 → [설정] → [가족 초대하기]에서 '초대 코드(QR)' 또는 '카톡 링크'를 열어 PC와 연결하세요.",
                FontSize = 12.5,
                Foreground = new SolidColorBrush(Ink500),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 4, 0, 12)
            });

            // PC 이름 입력
            var nameRow = new Grid { Margin = new Thickness(0, 0, 0, 10) };
            nameRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(95) });
            nameRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            nameRow.Children.Add(new TextBlock
            {
                Text = "이 PC 이름",
                FontSize = 13,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(Ink700),
                VerticalAlignment = VerticalAlignment.Center
            });
            _pcNameBox = new TextBox
            {
                Text = _cfg.PcName,
                Padding = new Thickness(10, 7, 10, 7),
                FontSize = 13,
                Background = new SolidColorBrush(BgTile),
                BorderThickness = new Thickness(0)
            };
            Grid.SetColumn(_pcNameBox, 1);
            nameRow.Children.Add(_pcNameBox);
            pairStack.Children.Add(nameRow);

            // QR 스캔 버튼 3개
            var qrBtnRow = new Grid { Margin = new Thickness(0, 0, 0, 10) };
            qrBtnRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            qrBtnRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            qrBtnRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            qrBtnRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            qrBtnRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            _webcamBtn = MakePrimaryBtn("웹캠으로 QR 찍기", delegate { ToggleWebcam(); });
            Grid.SetColumn(_webcamBtn, 0);
            qrBtnRow.Children.Add(_webcamBtn);

            var pasteImgBtn = MakeSoftBtn("이미지 붙여넣기", delegate { PasteQrFromClipboard(); });
            Grid.SetColumn(pasteImgBtn, 2);
            qrBtnRow.Children.Add(pasteImgBtn);

            var fileImgBtn = MakeSoftBtn("QR 사진 열기", delegate { OpenQrImageFile(); });
            Grid.SetColumn(fileImgBtn, 4);
            qrBtnRow.Children.Add(fileImgBtn);

            pairStack.Children.Add(qrBtnRow);

            // 웹캠 미리보기 박스 (평소엔 접혀있다가 누르면 펼쳐짐)
            _webcamBox = new Border
            {
                Background = new SolidColorBrush(Color.FromRgb(0x15, 0x1B, 0x24)),
                CornerRadius = new CornerRadius(14),
                Margin = new Thickness(0, 0, 0, 10),
                Padding = new Thickness(8),
                Visibility = Visibility.Collapsed
            };
            var wcStack = new StackPanel();
            _camSelect = new ComboBox { Margin = new Thickness(0, 0, 0, 6), FontSize = 12 };
            _camSelect.SelectionChanged += delegate { if (_webcamRunning) RestartSelectedWebcam(); };
            wcStack.Children.Add(_camSelect);
            _webcamImage = new System.Windows.Controls.Image { Height = 220, Stretch = Stretch.Uniform };
            wcStack.Children.Add(_webcamImage);
            wcStack.Children.Add(new TextBlock
            {
                Text = "폰 화면의 QR 코드를 카메라에 비추면 자동으로 인식합니다.",
                Foreground = Brushes.White,
                FontSize = 12,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 6, 0, 2)
            });
            _webcamBox.Child = wcStack;
            pairStack.Children.Add(_webcamBox);

            // 초대 링크 / URI 직접 붙여넣기
            var linkRow = new Grid();
            linkRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            linkRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            linkRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            _linkBox = new TextBox
            {
                Padding = new Thickness(10, 8, 10, 8),
                FontSize = 12.5,
                Background = new SolidColorBrush(BgTile),
                BorderThickness = new Thickness(0),
                ToolTip = "카톡 초대 링크(https://catcam-f6d62.web.app/join?...)나 catcam:// 주소를 붙여넣으세요"
            };
            Grid.SetColumn(_linkBox, 0);
            linkRow.Children.Add(_linkBox);

            var joinLinkBtn = MakePrimaryBtn("링크 연결", delegate
            {
                Task unused = HandleQrOrUriAsync(_linkBox.Text);
            });
            joinLinkBtn.Padding = new Thickness(14, 8, 14, 8);
            Grid.SetColumn(joinLinkBtn, 2);
            linkRow.Children.Add(joinLinkBtn);

            pairStack.Children.Add(new TextBlock
            {
                Text = "또는 카톡 초대 링크 · catcam:// 코드 붙여넣기",
                FontSize = 12,
                Foreground = new SolidColorBrush(Ink500),
                Margin = new Thickness(0, 2, 0, 6)
            });
            pairStack.Children.Add(linkRow);

            // 결과 피드백 배너
            _pairFeedback = new TextBlock
            {
                Text = "",
                FontSize = 12.5,
                TextWrapping = TextWrapping.Wrap,
                Foreground = new SolidColorBrush(TossBlueText)
            };
            _pairFeedbackBox = new Border
            {
                Background = new SolidColorBrush(TossBlueSoft),
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(12, 9, 12, 9),
                Margin = new Thickness(0, 10, 0, 0),
                Visibility = Visibility.Collapsed,
                Child = _pairFeedback
            };
            pairStack.Children.Add(_pairFeedbackBox);

            pairCard.Child = pairStack;
            root.Children.Add(pairCard);

            // ---- 3. 실시간 카메라 보기 카드 ----
            var camCard = MakeCard();
            var camOuter = new StackPanel();
            camOuter.Children.Add(new TextBlock
            {
                Text = "연결된 고양이 카메라",
                FontSize = 16,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(Ink900)
            });
            camOuter.Children.Add(new TextBlock
            {
                Text = "집에 등록된 카메라나 카메라 QR(catcam://pair)을 스캔하면 PC에서 바로 라이브 영상을 볼 수 있어요.",
                FontSize = 12.5,
                Foreground = new SolidColorBrush(Ink500),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 4, 0, 10)
            });
            _camerasPanel = new StackPanel();
            camOuter.Children.Add(_camerasPanel);
            camCard.Child = camOuter;
            root.Children.Add(camCard);

            // ---- 4. 데스크톱 설정 카드 ----
            var setCard = MakeCard();
            var setStack = new StackPanel();
            setStack.Children.Add(new TextBlock
            {
                Text = "바탕화면 설정",
                FontSize = 16,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(Ink900),
                Margin = new Thickness(0, 0, 0, 10)
            });

            _chkTopmost = new CheckBox
            {
                Content = "항상 다른 창 위에 고양이 띄우기",
                IsChecked = _cfg.Topmost,
                FontSize = 13.5,
                Foreground = new SolidColorBrush(Ink700),
                Margin = new Thickness(0, 0, 0, 10)
            };
            _chkTopmost.Checked += delegate { SetTopmost(true); };
            _chkTopmost.Unchecked += delegate { SetTopmost(false); };
            setStack.Children.Add(_chkTopmost);

            _chkAutoStart = new CheckBox
            {
                Content = "윈도우 켤 때 냥캠 자동 실행",
                IsChecked = IsAutoStartRegistered(),
                FontSize = 13.5,
                Foreground = new SolidColorBrush(Ink700),
                Margin = new Thickness(0, 0, 0, 12)
            };
            _chkAutoStart.Checked += delegate { SetAutoStart(true); };
            _chkAutoStart.Unchecked += delegate { SetAutoStart(false); };
            setStack.Children.Add(_chkAutoStart);

            var sliderHeader = new DockPanel { Margin = new Thickness(0, 0, 0, 4) };
            sliderHeader.Children.Add(new TextBlock
            {
                Text = "바탕화면 고양이 크기",
                FontSize = 13,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(Ink700)
            });
            setStack.Children.Add(sliderHeader);

            _sizeSlider = new Slider
            {
                Minimum = 0.7,
                Maximum = 1.6,
                Value = _cfg.CatScale,
                TickFrequency = 0.1,
                IsSnapToTickEnabled = true,
                Margin = new Thickness(0, 0, 0, 12)
            };
            _sizeSlider.ValueChanged += delegate
            {
                _cfg.CatScale = _sizeSlider.Value;
                _catWin.ApplyScale(_cfg.CatScale);
                ConfigStore.Save(_cfg);
            };
            setStack.Children.Add(_sizeSlider);

            var bottomRow = new Grid();
            bottomRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            bottomRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            bottomRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            var resetPosBtn = MakeSoftBtn("위치 초기화", delegate { _catWin.ResetPosition(); });
            Grid.SetColumn(resetPosBtn, 0);
            bottomRow.Children.Add(resetPosBtn);

            var disconnectBtn = MakeSoftBtn("집 연결 끊기", delegate { DisconnectHome(); });
            Grid.SetColumn(disconnectBtn, 2);
            bottomRow.Children.Add(disconnectBtn);

            setStack.Children.Add(bottomRow);
            setCard.Child = setStack;
            root.Children.Add(setCard);
        }

        private void AddPoseBtn(Grid grid, int col, string label, CatAnimMode mode)
        {
            var btn = new Button
            {
                Content = label,
                Margin = new Thickness(col == 0 ? 0 : 4, 0, col == 3 ? 0 : 4, 0),
                Padding = new Thickness(4, 8, 4, 8),
                Background = new SolidColorBrush(BgTile),
                Foreground = new SolidColorBrush(Ink700),
                BorderThickness = new Thickness(0),
                FontSize = 12.5,
                FontWeight = FontWeights.SemiBold,
                Cursor = Cursors.Hand
            };
            btn.Click += delegate
            {
                _cfg.ManualMode = mode.ToString().ToLowerInvariant();
                ConfigStore.Save(_cfg);
                _catWin.SetDisplayStatus(mode, CatStatusHelper.ShortLabel(mode));
                _previewCat.Mode = mode;
                _statusHeadline.Text = CatStatusHelper.DisplayTitle(_cfg.ManualMode, mode);
            };
            Grid.SetColumn(btn, col);
            grid.Children.Add(btn);
        }

        private void RebuildCameraList(HomeSnapshot snap)
        {
            _camerasPanel.Children.Clear();
            var list = new List<PairCameraInfo>();
            if (snap != null && snap.Cameras != null) list.AddRange(snap.Cameras);
            foreach (string raw in _cfg.LocalCameraUris)
            {
                var p = InviteParser.Parse(raw);
                if (p != null && p.Camera != null)
                {
                    bool dup = false;
                    foreach (var c in list) { if (c.Id == p.Camera.Id) { dup = true; break; } }
                    if (!dup) list.Add(p.Camera);
                }
            }

            if (list.Count == 0)
            {
                _camerasPanel.Children.Add(new TextBlock
                {
                    Text = "아직 등록된 카메라가 없습니다.",
                    FontSize = 12.5,
                    Foreground = new SolidColorBrush(Ink500)
                });
                return;
            }

            foreach (var cam in list)
            {
                var row = new Border
                {
                    Background = new SolidColorBrush(BgTile),
                    CornerRadius = new CornerRadius(12),
                    Padding = new Thickness(12, 9, 12, 9),
                    Margin = new Thickness(0, 0, 0, 6)
                };
                var g = new Grid();
                g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

                var txt = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
                txt.Children.Add(new TextBlock
                {
                    Text = string.IsNullOrEmpty(cam.Name) ? "냥캠 카메라" : cam.Name,
                    FontSize = 13.5,
                    FontWeight = FontWeights.Bold,
                    Foreground = new SolidColorBrush(Ink900)
                });
                if (!string.IsNullOrEmpty(cam.Ip))
                {
                    txt.Children.Add(new TextBlock
                    {
                        Text = "IP: " + cam.Ip,
                        FontSize = 11.5,
                        Foreground = new SolidColorBrush(Ink500)
                    });
                }
                Grid.SetColumn(txt, 0);
                g.Children.Add(txt);

                PairCameraInfo captured = cam;
                var watchBtn = MakePrimaryBtn("라이브 보기", delegate
                {
                    _camHost.OpenViewer(captured, _cfg.PcName);
                });
                watchBtn.Padding = new Thickness(12, 6, 12, 6);
                Grid.SetColumn(watchBtn, 1);
                g.Children.Add(watchBtn);

                row.Child = g;
                _camerasPanel.Children.Add(row);
            }
        }

        // ---- QR / 링크 처리 ----

        private async Task HandleQrOrUriAsync(string raw)
        {
            if (_qrHandling) return;
            ParsedQrResult parsed = InviteParser.Parse(raw);
            if (parsed == null)
            {
                ShowFeedback("인식할 수 있는 냥캠 QR 또는 초대 링크가 아닙니다.", true);
                return;
            }

            _qrHandling = true;
            try
            {
                _cfg.PcName = string.IsNullOrWhiteSpace(_pcNameBox.Text) ? "윈도우 PC" : _pcNameBox.Text.Trim();
                ConfigStore.Save(_cfg);

                if (parsed.Camera != null)
                {
                    string uri = parsed.Camera.ToUri();
                    if (!_cfg.LocalCameraUris.Contains(uri)) _cfg.LocalCameraUris.Add(uri);
                    ConfigStore.Save(_cfg);
                    ShowFeedback("카메라 '" + parsed.Camera.Name + "'를 등록했습니다! 아래 '라이브 보기'를 눌러보세요.", false);
                    RebuildCameraList(_lastSnap);
                    return;
                }

                if (parsed.Invite != null)
                {
                    if (!_fb.IsConfigured)
                    {
                        ShowFeedback("Firebase 설정 파일(catcam.env)이 없어 서버 연결을 할 수 없습니다.", true);
                        return;
                    }

                    var inv = parsed.Invite;
                    if (!inv.IsLinkRequest)
                    {
                        ShowFeedback("QR로 가족 집에 합류하는 중...", false);
                        await _fb.JoinByQrAsync(inv.HomeId, inv.Code, _cfg.PcName);
                        ShowFeedback("연결 완료! 폰의 고양이 캐릭터와 상태를 가져왔습니다.", false);
                        if (RefreshHomeRequested != null) RefreshHomeRequested();
                    }
                    else
                    {
                        ShowFeedback("폰으로 연결 요청을 보냈어요. 폰 냥캠 앱에서 '수락'을 눌러주세요...", false);
                        await _fb.RequestJoinByLinkAsync(inv.HomeId, inv.Code, _cfg.PcName);

                        for (int i = 0; i < 45; i++)
                        {
                            await Task.Delay(2000);
                            string state = await _fb.PollLinkRequestStateAsync(inv.HomeId);
                            if (state == "ok")
                            {
                                _cfg.HomeId = inv.HomeId;
                                ConfigStore.Save(_cfg);
                                ShowFeedback("수락 완료! 폰의 고양이 캐릭터와 상태를 가져왔습니다.", false);
                                if (RefreshHomeRequested != null) RefreshHomeRequested();
                                return;
                            }
                            if (state == "no")
                            {
                                ShowFeedback("폰에서 연결 요청이 거절되었어요.", true);
                                return;
                            }
                        }
                        ShowFeedback("수락 대기 시간(90초)이 지났습니다. 다시 요청해 주세요.", true);
                    }
                }
            }
            catch (Exception ex)
            {
                ShowFeedback(ex.Message, true);
            }
            finally
            {
                _qrHandling = false;
            }
        }

        private void ShowFeedback(string msg, bool isError)
        {
            _pairFeedbackBox.Visibility = Visibility.Visible;
            _pairFeedbackBox.Background = new SolidColorBrush(isError ? Color.FromRgb(0xFF, 0xEC, 0xEE) : TossBlueSoft);
            _pairFeedback.Foreground = new SolidColorBrush(isError ? RedMain : TossBlueText);
            _pairFeedback.Text = msg;
        }

        // ---- 웹캠 QR 스캔 (AForge + ZXing) ----

        private void ToggleWebcam()
        {
            if (_webcamRunning)
            {
                StopWebcam();
                return;
            }

            try
            {
                _videoDevices = new FilterInfoCollection(FilterCategory.VideoInputDevice);
                if (_videoDevices == null || _videoDevices.Count == 0)
                {
                    ShowFeedback("연결된 웹캠을 찾지 못했어요. 폰 QR을 캡처해서 '이미지 붙여넣기'나 '링크 연결'을 이용하세요!", true);
                    return;
                }

                _camSelect.Items.Clear();
                for (int i = 0; i < _videoDevices.Count; i++)
                {
                    _camSelect.Items.Add(_videoDevices[i].Name);
                }
                _camSelect.SelectedIndex = 0;

                _webcamBox.Visibility = Visibility.Visible;
                _webcamBtn.Content = "웹캠 끄기";
                _webcamRunning = true;
                StartWebcamIndex(0);
            }
            catch (Exception ex)
            {
                ShowFeedback("웹캠을 열 수 없습니다: " + ex.Message, true);
                StopWebcam();
            }
        }

        private void RestartSelectedWebcam()
        {
            int idx = _camSelect.SelectedIndex;
            if (idx < 0) return;
            if (_captureDevice != null)
            {
                try { _captureDevice.SignalToStop(); _captureDevice.WaitForStop(); } catch { }
                _captureDevice = null;
            }
            StartWebcamIndex(idx);
        }

        private void StartWebcamIndex(int index)
        {
            if (_videoDevices == null || index < 0 || index >= _videoDevices.Count) return;
            _captureDevice = new VideoCaptureDevice(_videoDevices[index].MonikerString);
            _captureDevice.NewFrame += OnWebcamFrame;
            _captureDevice.Start();
        }

        private void OnWebcamFrame(object sender, NewFrameEventArgs eventArgs)
        {
            Bitmap bmpCopy = null;
            try
            {
                bmpCopy = (Bitmap)eventArgs.Frame.Clone();
            }
            catch
            {
                return;
            }

            string decoded = null;
            DateTime now = DateTime.UtcNow;
            if ((now - _lastScanAttempt).TotalMilliseconds > 250 && !_qrHandling)
            {
                _lastScanAttempt = now;
                try
                {
                    var reader = new BarcodeReader { AutoRotate = true };
                    reader.Options.TryHarder = true;
                    Result res = reader.Decode(bmpCopy);
                    if (res != null && !string.IsNullOrEmpty(res.Text))
                    {
                        decoded = res.Text;
                    }
                }
                catch { }
            }

            try
            {
                BitmapImage imgSource = ToBitmapImage(bmpCopy);
                bmpCopy.Dispose();
                Dispatcher.BeginInvoke(new Action(delegate
                {
                    if (_webcamRunning) _webcamImage.Source = imgSource;
                    if (!string.IsNullOrEmpty(decoded))
                    {
                        ParsedQrResult check = InviteParser.Parse(decoded);
                        if (check != null)
                        {
                            StopWebcam();
                            _linkBox.Text = decoded;
                            Task unused = HandleQrOrUriAsync(decoded);
                        }
                    }
                }));
            }
            catch
            {
                bmpCopy.Dispose();
            }
        }

        private void StopWebcam()
        {
            _webcamRunning = false;
            if (_captureDevice != null)
            {
                try
                {
                    _captureDevice.NewFrame -= OnWebcamFrame;
                    _captureDevice.SignalToStop();
                }
                catch { }
                _captureDevice = null;
            }
            if (_webcamBtn != null) _webcamBtn.Content = "웹캠으로 QR 찍기";
            if (_webcamBox != null) _webcamBox.Visibility = Visibility.Collapsed;
        }

        private void PasteQrFromClipboard()
        {
            try
            {
                if (Clipboard.ContainsImage())
                {
                    BitmapSource src = Clipboard.GetImage();
                    using (Bitmap bmp = BitmapFromSource(src))
                    {
                        DecodeBitmapQr(bmp);
                    }
                    return;
                }
                if (Clipboard.ContainsText())
                {
                    string txt = Clipboard.GetText();
                    _linkBox.Text = txt;
                    Task unused = HandleQrOrUriAsync(txt);
                    return;
                }
                ShowFeedback("클립보드에 QR 이미지나 초대 링크가 없어요.", true);
            }
            catch (Exception ex)
            {
                ShowFeedback("클립보드 읽기 실패: " + ex.Message, true);
            }
        }

        private void OpenQrImageFile()
        {
            var dlg = new OpenFileDialog
            {
                Title = "QR 코드 이미지 선택",
                Filter = "이미지 파일|*.png;*.jpg;*.jpeg;*.bmp;*.webp"
            };
            if (dlg.ShowDialog() != true) return;
            try
            {
                using (var bmp = new Bitmap(dlg.FileName))
                {
                    DecodeBitmapQr(bmp);
                }
            }
            catch (Exception ex)
            {
                ShowFeedback("이미지를 열 수 없습니다: " + ex.Message, true);
            }
        }

        private void DecodeBitmapQr(Bitmap bmp)
        {
            var reader = new BarcodeReader { AutoRotate = true };
            reader.Options.TryHarder = true;
            Result res = reader.Decode(bmp);
            if (res == null || string.IsNullOrEmpty(res.Text))
            {
                ShowFeedback("이미지에서 QR 코드를 찾지 못했어요. QR 부분이 선명하게 잘린 사진으로 다시 시도해 주세요.", true);
                return;
            }
            _linkBox.Text = res.Text;
            Task unused = HandleQrOrUriAsync(res.Text);
        }

        private static BitmapImage ToBitmapImage(Bitmap bmp)
        {
            using (var ms = new MemoryStream())
            {
                bmp.Save(ms, System.Drawing.Imaging.ImageFormat.Bmp);
                ms.Position = 0;
                var bi = new BitmapImage();
                bi.BeginInit();
                bi.StreamSource = ms;
                bi.CacheOption = BitmapCacheOption.OnLoad;
                bi.EndInit();
                bi.Freeze();
                return bi;
            }
        }

        private static Bitmap BitmapFromSource(BitmapSource src)
        {
            using (var ms = new MemoryStream())
            {
                var enc = new BmpBitmapEncoder();
                enc.Frames.Add(BitmapFrame.Create(src));
                enc.Save(ms);
                ms.Position = 0;
                return new Bitmap(ms);
            }
        }

        // ---- 설정 헬퍼 ----

        private void SetTopmost(bool on)
        {
            _cfg.Topmost = on;
            _catWin.Topmost = on;
            ConfigStore.Save(_cfg);
        }

        private void DisconnectHome()
        {
            _cfg.HomeId = "";
            ConfigStore.Save(_cfg);
            ShowFeedback("집 연결을 해제했어요.", false);
            UpdateSnapshot(null, CatStatusHelper.FromPetStatus(_cfg.ManualMode), "미리보기 모드");
        }

        private static bool IsAutoStartRegistered()
        {
            try
            {
                using (RegistryKey key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", false))
                {
                    return key != null && key.GetValue("CatCamDesktop") != null;
                }
            }
            catch { return false; }
        }

        private void SetAutoStart(bool on)
        {
            try
            {
                using (RegistryKey key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", true))
                {
                    if (key == null) return;
                    if (on)
                    {
                        string exe = Assembly.GetExecutingAssembly().Location;
                        key.SetValue("CatCamDesktop", "\"" + exe + "\"");
                    }
                    else
                    {
                        key.DeleteValue("CatCamDesktop", false);
                    }
                }
                _cfg.AutoStart = on;
                ConfigStore.Save(_cfg);
            }
            catch { }
        }

        // ---- UI 스타일 헬퍼 ----

        private static Border MakeCard()
        {
            return new Border
            {
                Background = new SolidColorBrush(BgCard),
                CornerRadius = new CornerRadius(20),
                Padding = new Thickness(18),
                Margin = new Thickness(0, 0, 0, 14)
            };
        }

        private static Button MakePrimaryBtn(string text, RoutedEventHandler onClick)
        {
            var b = new Button
            {
                Content = text,
                Background = new SolidColorBrush(TossBlue),
                Foreground = Brushes.White,
                BorderThickness = new Thickness(0),
                Padding = new Thickness(10, 9, 10, 9),
                FontSize = 12.5,
                FontWeight = FontWeights.Bold,
                Cursor = Cursors.Hand
            };
            b.Click += onClick;
            return b;
        }

        private static Button MakeSoftBtn(string text, RoutedEventHandler onClick)
        {
            var b = new Button
            {
                Content = text,
                Background = new SolidColorBrush(TossBlueSoft),
                Foreground = new SolidColorBrush(TossBlueText),
                BorderThickness = new Thickness(0),
                Padding = new Thickness(10, 9, 10, 9),
                FontSize = 12.5,
                FontWeight = FontWeights.SemiBold,
                Cursor = Cursors.Hand
            };
            b.Click += onClick;
            return b;
        }
    }
}
