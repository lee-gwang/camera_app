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
using Microsoft.Win32;
using ZXing;
using ZXing.Common;
using Color = System.Windows.Media.Color;
using Brushes = System.Windows.Media.Brushes;
using FontFamily = System.Windows.Media.FontFamily;
using HorizontalAlignment = System.Windows.HorizontalAlignment;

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

        // PC QR 발급 (메인 연결 방식)
        private Border _pairCard;
        private System.Windows.Controls.Image _qrDisplayImage;
        private TextBlock _qrTimerText;
        private Button _refreshQrBtn;
        private TextBox _linkBox;
        private TextBlock _pairFeedback;
        private Border _pairFeedbackBox;
        private StackPanel _camerasPanel;
        private CheckBox _chkTopmost;
        private CheckBox _chkAutoStart;
        private CheckBox _chkAiDevMode;
        private Slider _sizeSlider;

        private PcPairingSession _activeQrSession;
        private DispatcherTimer _qrPollTimer;
        private bool _qrPollBusy;
        private bool _qrHandling;
        private HomeSnapshot _lastSnap;

        // 상단 탭 및 스킨 전환 UI
        private Button _tabHomeBtn;
        private Button _tabSkinBtn;
        private StackPanel _homeTabPanel;
        private StackPanel _skinTabPanel;
        private Border _skinCardClassic;
        private Border _skinCardNano;
        private TextBlock _skinBadgeClassic;
        private TextBlock _skinBadgeNano;
        private CatVisualCanvas _skinPreviewClassic;
        private CatVisualCanvas _skinPreviewNano;
        private TextBlock _skinClassicTitle;
        private TextBlock _skinClassicDesc;
        private readonly List<CatVisualCanvas> _breedCanvases = new List<CatVisualCanvas>();
        private readonly Dictionary<string, Border> _breedCards = new Dictionary<string, Border>();
        private readonly Dictionary<CatBreedGroup, Button> _groupBtns = new Dictionary<CatBreedGroup, Button>();
        private Grid _breedGrid;
        private CatBreedGroup _selectedGroup = CatBreedGroup.Tabby;

        public event Action RefreshHomeRequested;
        public event Action HiddenToTray;
        public event Action<CatSkin> SkinSelected;
        public event Action<string> BreedSelected;
        public event Action<bool> AiDeveloperModeChanged;

        public DashboardWindow(AppConfig cfg, FirebaseHomeClient fb, FloatingCatWindow catWin, LiveCameraHost camHost)
        {
            _cfg = cfg;
            _fb = fb;
            _catWin = catWin;
            _camHost = camHost;

            Title = "냥캠 데스크톱";
            Width = 540;
            Height = 790;
            MinWidth = 480;
            MinHeight = 620;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Background = new SolidColorBrush(BgPage);
            FontFamily = new FontFamily("Malgun Gothic");

            KeyDown += OnKeyDownHandler;
            Closing += OnWindowClosing;
            IsVisibleChanged += OnVisibleChangedHandler;

            BuildUi();
        }

        private void OnKeyDownHandler(object sender, KeyEventArgs e)
        {
            if (e.Key == Key.V && (Keyboard.Modifiers & ModifierKeys.Control) == ModifierKeys.Control)
            {
                if (!(_linkBox != null && _linkBox.IsFocused) && !(_pcNameBox != null && _pcNameBox.IsFocused))
                {
                    PasteQrFromClipboard();
                }
            }
        }

        private void OnVisibleChangedHandler(object sender, DependencyPropertyChangedEventArgs e)
        {
            if (IsVisible && string.IsNullOrEmpty(_cfg.HomeId))
            {
                if (_activeQrSession == null || DateTime.UtcNow >= _activeQrSession.ExpiresAtUtc)
                {
                    Task unused = GeneratePcQrSessionAsync();
                }
                StartQrPolling();
            }
            else if (!IsVisible)
            {
                StopQrPolling();
            }
        }

        private void OnWindowClosing(object sender, System.ComponentModel.CancelEventArgs e)
        {
            StopQrPolling();
            e.Cancel = true;
            Hide();
            if (HiddenToTray != null) HiddenToTray();
        }

        public void OnRemoteDisconnected()
        {
            UpdateSnapshot(null, CatStatusHelper.FromPetStatus(_cfg.ManualMode), "미리보기 모드");
            ShowFeedback("폰에서 이 PC의 연결을 해제했어요. 다시 연결하려면 아래 QR을 폰으로 찍어 주세요.", true);
            if (IsVisible)
            {
                Task unused = GeneratePcQrSessionAsync();
                StartQrPolling();
            }
        }

        public void SyncPreviewMode(CatAnimMode mode)
        {
            if (_previewCat != null) _previewCat.Mode = mode;
            if (_skinPreviewClassic != null) _skinPreviewClassic.Mode = mode;
            if (_skinPreviewNano != null) _skinPreviewNano.Mode = mode;
            for (int i = 0; i < _breedCanvases.Count; i++)
            {
                _breedCanvases[i].Mode = mode;
            }
        }

        public void ApplySkinUi(CatSkin skin)
        {
            string activeBreed = string.IsNullOrEmpty(_cfg.CatBreed) ? "cheese_tabby" : _cfg.CatBreed;
            CatBreedSpec bSpec = CatBreeds.ById(activeBreed);
            if (_previewCat != null)
            {
                _previewCat.Skin = skin;
                _previewCat.BreedId = activeBreed;
            }
            if (_skinPreviewClassic != null) _skinPreviewClassic.BreedId = activeBreed;
            if (_skinPreviewNano != null) _skinPreviewNano.BreedId = activeBreed;
            if (_skinClassicTitle != null) _skinClassicTitle.Text = "코드 벡터 · " + bSpec.Name;
            if (_skinClassicDesc != null) _skinClassicDesc.Text = bSpec.Tagline;

            for (int i = 0; i < _breedCanvases.Count; i++)
            {
                _breedCanvases[i].Skin = skin;
            }

            if (_skinCardClassic != null)
            {
                bool isClassic = (skin == CatSkin.Classic);
                _skinCardClassic.BorderBrush = new SolidColorBrush(isClassic ? TossBlue : Color.FromRgb(0xE5, 0xE8, 0xEB));
                _skinCardClassic.BorderThickness = new Thickness(isClassic ? 2 : 1);
                if (_skinBadgeClassic != null)
                {
                    _skinBadgeClassic.Text = isClassic ? "적용 중" : "이 스킨 쓰기";
                    _skinBadgeClassic.Foreground = new SolidColorBrush(isClassic ? TossBlueText : Ink500);
                }
            }
            if (_skinCardNano != null)
            {
                bool isNano = (skin == CatSkin.NanoBanana);
                _skinCardNano.BorderBrush = new SolidColorBrush(isNano ? TossBlue : Color.FromRgb(0xE5, 0xE8, 0xEB));
                _skinCardNano.BorderThickness = new Thickness(isNano ? 2 : 1);
                if (_skinBadgeNano != null)
                {
                    _skinBadgeNano.Text = isNano ? "적용 중" : "이 스킨 쓰기";
                    _skinBadgeNano.Foreground = new SolidColorBrush(isNano ? TossBlueText : Ink500);
                }
            }
            foreach (KeyValuePair<string, Border> kv in _breedCards)
            {
                bool picked = string.Equals(kv.Key, bSpec.Id, StringComparison.OrdinalIgnoreCase);
                kv.Value.BorderBrush = new SolidColorBrush(picked ? TossBlue : Color.FromRgb(0xE5, 0xE8, 0xEB));
                kv.Value.BorderThickness = new Thickness(picked ? 2 : 1);
            }
        }

        public void UpdateSnapshot(HomeSnapshot snap, CatAnimMode activeMode, string statusTitle)
        {
            _lastSnap = snap;
            SyncPreviewMode(activeMode);
            _statusHeadline.Text = statusTitle;

            bool connected = !string.IsNullOrEmpty(_cfg.HomeId) && snap != null && !string.IsNullOrEmpty(snap.HomeId);
            if (connected)
            {
                _connBadge.Background = new SolidColorBrush(GreenSoft);
                _connBadgeText.Foreground = new SolidColorBrush(GreenMain);
                _connBadgeText.Text = "폰과 연결됨";

                string byTxt = string.IsNullOrEmpty(snap.StatusByName) ? "가족" : snap.StatusByName;
                string aiTag = snap.StatusByAi ? " (AI)" : "";
                if (_cfg.AiDeveloperMode)
                {
                    _statusSub.Text = snap.AiLiveDetected
                        ? string.Format("개발자 AI 모드 · {0}에서 실시간 인식 중", string.IsNullOrEmpty(snap.AiLiveCameraName) ? "카메라" : snap.AiLiveCameraName)
                        : "개발자 AI 모드 · 미감지 대기 중 (기본: 산책)";
                }
                else
                {
                    _statusSub.Text = string.Format("{0}{1}님이 마지막으로 기록했어요", byTxt, aiTag);
                }
                _membersText.Text = snap.MemberNames.Count > 0
                    ? "함께 보는 가족: " + string.Join(", ", snap.MemberNames.ToArray())
                    : "읽기 전용으로 연결됨";

                _pairCard.Visibility = Visibility.Collapsed;
                StopQrPolling();
            }
            else
            {
                _connBadge.Background = new SolidColorBrush(TossBlueSoft);
                _connBadgeText.Foreground = new SolidColorBrush(TossBlueText);
                _connBadgeText.Text = "QR 연결 전";
                _statusSub.Text = "아래 QR을 폰 냥캠 앱으로 찍으면 폰 상태가 그대로 동기화됩니다.";
                _membersText.Text = "현재 바탕화면 미리보기 모드";

                _pairCard.Visibility = Visibility.Visible;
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

            // ---- 상단 탭 바 (내 고양이 | 고양이 스킨) ----
            var tabBar = new Border
            {
                Background = new SolidColorBrush(Color.FromRgb(0xEA, 0xEE, 0xF4)),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(4),
                Margin = new Thickness(0, 0, 0, 14)
            };
            var tabGrid = new Grid();
            tabGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            tabGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            _tabHomeBtn = new Button
            {
                Content = "내 고양이",
                Padding = new Thickness(8, 8, 8, 8),
                BorderThickness = new Thickness(0),
                FontSize = 13.5,
                FontWeight = FontWeights.Bold,
                Cursor = Cursors.Hand
            };
            _tabHomeBtn.Click += delegate { SwitchTab(0); };
            Grid.SetColumn(_tabHomeBtn, 0);
            tabGrid.Children.Add(_tabHomeBtn);

            _tabSkinBtn = new Button
            {
                Content = "고양이 스킨",
                Padding = new Thickness(8, 8, 8, 8),
                BorderThickness = new Thickness(0),
                FontSize = 13.5,
                FontWeight = FontWeights.Bold,
                Cursor = Cursors.Hand
            };
            _tabSkinBtn.Click += delegate { SwitchTab(1); };
            Grid.SetColumn(_tabSkinBtn, 1);
            tabGrid.Children.Add(_tabSkinBtn);

            tabBar.Child = tabGrid;
            root.Children.Add(tabBar);

            _homeTabPanel = new StackPanel();
            root.Children.Add(_homeTabPanel);

            // ---- 1. 폰으로 QR 찍어서 연결하기 카드 (미연결 시 최상단 노출) ----
            _pairCard = MakeCard();
            var pairStack = new StackPanel();

            pairStack.Children.Add(new TextBlock
            {
                Text = "폰으로 아래 QR 찍어서 내 고양이 연결하기",
                FontSize = 16.5,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(Ink900)
            });
            pairStack.Children.Add(new TextBlock
            {
                Text = "보는 폰(냥캠 앱) → [설정] → [PC 바탕화면 연결하기] → 'PC 화면 QR 찍기'를 누르고 아래 QR을 비춰주세요.",
                FontSize = 12.5,
                Foreground = new SolidColorBrush(Ink500),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 4, 0, 12)
            });

            // PC 이름 입력
            var nameRow = new Grid { Margin = new Thickness(0, 0, 0, 12) };
            nameRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(82) });
            nameRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            nameRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            nameRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            nameRow.Children.Add(new TextBlock
            {
                Text = "PC 별명",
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

            _refreshQrBtn = MakeSoftBtn("새 QR 발급", delegate
            {
                Task unused = GeneratePcQrSessionAsync();
            });
            _refreshQrBtn.Padding = new Thickness(12, 7, 12, 7);
            Grid.SetColumn(_refreshQrBtn, 3);
            nameRow.Children.Add(_refreshQrBtn);
            pairStack.Children.Add(nameRow);

            // 중앙 QR 박스
            var qrBox = new Border
            {
                Background = new SolidColorBrush(BgTile),
                CornerRadius = new CornerRadius(18),
                Padding = new Thickness(16),
                HorizontalAlignment = HorizontalAlignment.Center
            };
            var qrInner = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center };
            var qrWhite = new Border
            {
                Background = Brushes.White,
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(10)
            };
            _qrDisplayImage = new System.Windows.Controls.Image
            {
                Width = 196,
                Height = 196,
                Stretch = Stretch.Uniform
            };
            qrWhite.Child = _qrDisplayImage;
            qrInner.Children.Add(qrWhite);

            _qrTimerText = new TextBlock
            {
                Text = "QR 준비 중...",
                FontSize = 12.5,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(TossBlueText),
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 10, 0, 0)
            };
            qrInner.Children.Add(_qrTimerText);
            qrBox.Child = qrInner;
            pairStack.Children.Add(qrBox);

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

            // 보조 수단 (카톡 초대 링크 / 이미지로 연결하기 - 접힘)
            var altExpander = new Expander
            {
                Header = "카톡 초대 링크·QR 사진으로 연결하기 (선택)",
                FontSize = 12.5,
                Foreground = new SolidColorBrush(Ink500),
                Margin = new Thickness(0, 12, 0, 0)
            };
            var altStack = new StackPanel { Margin = new Thickness(0, 8, 0, 0) };
            var linkRow = new Grid { Margin = new Thickness(0, 0, 0, 8) };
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
            altStack.Children.Add(linkRow);

            var imgBtns = new Grid();
            imgBtns.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            imgBtns.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(8) });
            imgBtns.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var pasteImgBtn = MakeSoftBtn("이미지 붙여넣기 (Ctrl+V)", delegate { PasteQrFromClipboard(); });
            Grid.SetColumn(pasteImgBtn, 0);
            imgBtns.Children.Add(pasteImgBtn);
            var fileImgBtn = MakeSoftBtn("QR 사진 파일 열기", delegate { OpenQrImageFile(); });
            Grid.SetColumn(fileImgBtn, 2);
            imgBtns.Children.Add(fileImgBtn);
            altStack.Children.Add(imgBtns);

            altExpander.Content = altStack;
            pairStack.Children.Add(altExpander);

            _pairCard.Child = pairStack;
            _homeTabPanel.Children.Add(_pairCard);

            // ---- 2. 고양이 현재 상태 카드 ----
            var statusCard = MakeCard();
            var statusGrid = new Grid();
            statusGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(160) });
            statusGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            CatAnimMode initMode = CatStatusHelper.FromPetStatus(_cfg.ManualMode);
            CatSkin initSkin = CatSkinHelper.Parse(_cfg.CatSkin);
            string initBreed = string.IsNullOrEmpty(_cfg.CatBreed) ? "cheese_tabby" : _cfg.CatBreed;
            _previewCat = new CatVisualCanvas { Width = 148, Height = 122, Mode = initMode, Skin = initSkin, BreedId = initBreed };
            var catFrame = new Border
            {
                Background = new SolidColorBrush(BgTile),
                CornerRadius = new CornerRadius(16),
                Padding = new Thickness(6),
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

            statusOuter.Children.Add(BuildPoseRows());

            statusCard.Child = statusOuter;
            _homeTabPanel.Children.Add(statusCard);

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
                Text = "폰 냥캠과 연결되면 집에 등록된 카메라 라이브 영상을 PC에서도 바로 볼 수 있어요.",
                FontSize = 12.5,
                Foreground = new SolidColorBrush(Ink500),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 4, 0, 10)
            });
            _camerasPanel = new StackPanel();
            camOuter.Children.Add(_camerasPanel);
            camCard.Child = camOuter;
            _homeTabPanel.Children.Add(camCard);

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

            _chkAiDevMode = new CheckBox
            {
                Content = "개발자 AI 모드 (AI 감지만 연동 · 미감지 시 기본 산책)",
                IsChecked = EnvConfig.ShowDevTools && _cfg.AiDeveloperMode,
                FontSize = 13.5,
                Foreground = new SolidColorBrush(Ink700),
                Margin = new Thickness(0, 0, 0, 12)
            };
            _chkAiDevMode.Checked += delegate { SetAiDevMode(true); };
            _chkAiDevMode.Unchecked += delegate { SetAiDevMode(false); };
            if (EnvConfig.ShowDevTools)
            {
                setStack.Children.Add(_chkAiDevMode);
            }

            setStack.Children.Add(new TextBlock
            {
                Text = "바탕화면 고양이 크기",
                FontSize = 13,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(Ink700),
                Margin = new Thickness(0, 0, 0, 4)
            });

            _sizeSlider = new Slider
            {
                Minimum = 0.7,
                Maximum = 1.8,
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

            var disconnectBtn = MakeSoftBtn("집 연결 끊기 (토큰 초기화)", delegate
            {
                Task unused = DisconnectHomeAsync();
            });
            Grid.SetColumn(disconnectBtn, 2);
            bottomRow.Children.Add(disconnectBtn);

            setStack.Children.Add(bottomRow);
            setCard.Child = setStack;
            _homeTabPanel.Children.Add(setCard);

            // ---- 스킨 탭 패널 ----
            _skinTabPanel = new StackPanel { Visibility = Visibility.Collapsed };

            var skinIntro = MakeCard();
            var skinIntroStack = new StackPanel();
            skinIntroStack.Children.Add(new TextBlock
            {
                Text = "바탕화면 고양이 스킨",
                FontSize = 17,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(Ink900)
            });
            skinIntroStack.Children.Add(new TextBlock
            {
                Text = "원래 코드 고양이와 나노바나나 관절 리깅 버전을 실시간으로 갈아끼우면서 비교해 보세요. 바탕화면 위젯과 트레이에도 바로 반영됩니다.",
                FontSize = 12.5,
                Foreground = new SolidColorBrush(Ink500),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 6, 0, 12)
            });

            var poseTestLabel = new TextBlock
            {
                Text = "동작 미리보기 바꿔보기",
                FontSize = 12,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(Ink700),
                Margin = new Thickness(0, 0, 0, 6)
            };
            skinIntroStack.Children.Add(poseTestLabel);
            skinIntroStack.Children.Add(BuildPoseRows());

            skinIntro.Child = skinIntroStack;
            _skinTabPanel.Children.Add(skinIntro);

            CatBreedSpec initBreedSpec = CatBreeds.ById(initBreed);
            _skinPreviewClassic = new CatVisualCanvas { Width = 148, Height = 122, Mode = initMode, Skin = CatSkin.Classic, BreedId = initBreedSpec.Id };
            _skinCardClassic = BuildSkinOptionCard(
                "코드 벡터 · " + initBreedSpec.Name,
                initBreedSpec.Tagline,
                _skinPreviewClassic,
                CatSkin.Classic,
                out _skinBadgeClassic,
                out _skinClassicTitle,
                out _skinClassicDesc
            );
            _skinTabPanel.Children.Add(_skinCardClassic);

            TextBlock unusedNanoTitle;
            TextBlock unusedNanoDesc;
            _skinPreviewNano = new CatVisualCanvas { Width = 148, Height = 122, Mode = initMode, Skin = CatSkin.NanoBanana, BreedId = initBreedSpec.Id };
            _skinCardNano = BuildSkinOptionCard(
                "나노바나나 리깅 (파츠 관절)",
                "머리·몸통·팔·다리·꼬리 파츠가 따로 움직이는 나노바나나 버전입니다.",
                _skinPreviewNano,
                CatSkin.NanoBanana,
                out _skinBadgeNano,
                out unusedNanoTitle,
                out unusedNanoDesc
            );
            _skinTabPanel.Children.Add(_skinCardNano);

            // 품종별 코드 고양이 20종 카드
            var breedCard = MakeCard();
            var breedStack = new StackPanel();
            breedStack.Children.Add(new TextBlock
            {
                Text = "품종별 코드 고양이 (20종)",
                FontSize = 16,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(Ink900)
            });
            breedStack.Children.Add(new TextBlock
            {
                Text = "원하는 품종을 누르면 바탕화면 위젯과 트레이 캐릭터가 바로 바뀝니다.",
                FontSize = 12,
                Foreground = new SolidColorBrush(Ink500),
                Margin = new Thickness(0, 4, 0, 10)
            });

            var groupPanel = new WrapPanel { Margin = new Thickness(0, 0, 0, 10) };
            CatBreedGroup[] allGroups = new CatBreedGroup[]
            {
                CatBreedGroup.Tabby, CatBreedGroup.Patterned, CatBreedGroup.Pointed, CatBreedGroup.Solid, CatBreedGroup.Specialty
            };
            for (int gi = 0; gi < allGroups.Length; gi++)
            {
                CatBreedGroup g = allGroups[gi];
                var gb = new Button
                {
                    Content = CatBreeds.GroupLabel(g),
                    Padding = new Thickness(10, 6, 10, 6),
                    Margin = new Thickness(0, 0, 6, 6),
                    BorderThickness = new Thickness(0),
                    FontSize = 12,
                    FontWeight = FontWeights.SemiBold,
                    Cursor = Cursors.Hand
                };
                gb.Click += delegate { SelectBreedGroup(g); };
                _groupBtns[g] = gb;
                groupPanel.Children.Add(gb);
            }
            breedStack.Children.Add(groupPanel);

            _breedGrid = new Grid();
            _breedGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            _breedGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(10) });
            _breedGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            _breedGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            _breedGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(10) });
            _breedGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            breedStack.Children.Add(_breedGrid);

            breedCard.Child = breedStack;
            _skinTabPanel.Children.Add(breedCard);
            SelectBreedGroup(_selectedGroup);

            root.Children.Add(_skinTabPanel);

            SwitchTab(0);
            ApplySkinUi(initSkin);
        }

        private StackPanel BuildPoseRows()
        {
            var stack = new StackPanel();
            var r1 = new Grid { Margin = new Thickness(0, 0, 0, 6) };
            for (int i = 0; i < 4; i++) r1.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            AddPoseBtn(r1, 0, "놀고 있음", CatAnimMode.Play);
            AddPoseBtn(r1, 1, "자는 중", CatAnimMode.Sleep);
            AddPoseBtn(r1, 2, "산책 중", CatAnimMode.Walk);
            AddPoseBtn(r1, 3, "병원", CatAnimMode.Hospital);
            stack.Children.Add(r1);

            var r2 = new Grid();
            for (int i = 0; i < 4; i++) r2.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            AddPoseBtn(r2, 0, "캣타워", CatAnimMode.Home);
            AddPoseBtn(r2, 1, "목욕·샤워", CatAnimMode.Bath);
            AddPoseBtn(r2, 2, "밥·간식", CatAnimMode.Eat);
            AddPoseBtn(r2, 3, "그루밍", CatAnimMode.Groom);
            stack.Children.Add(r2);
            return stack;
        }

        private void SelectBreedGroup(CatBreedGroup g)
        {
            _selectedGroup = g;
            foreach (KeyValuePair<CatBreedGroup, Button> kv in _groupBtns)
            {
                bool active = (kv.Key == g);
                kv.Value.Background = new SolidColorBrush(active ? TossBlueSoft : BgTile);
                kv.Value.Foreground = new SolidColorBrush(active ? TossBlueText : Ink700);
            }

            for (int i = 0; i < _breedCanvases.Count; i++) _breedCanvases[i].DisposeTimer();
            _breedCanvases.Clear();
            _breedCards.Clear();
            _breedGrid.Children.Clear();

            List<CatBreedSpec> list = CatBreeds.InGroup(g);
            CatAnimMode curMode = _previewCat != null ? _previewCat.Mode : CatAnimMode.Play;
            CatSkin curSkin = CatSkinHelper.Parse(_cfg.CatSkin);
            for (int i = 0; i < list.Count; i++)
            {
                CatBreedSpec spec = list[i];
                var canvas = new CatVisualCanvas { Width = 176, Height = 104, Mode = curMode, Skin = curSkin, BreedId = spec.Id };
                _breedCanvases.Add(canvas);

                var inner = new StackPanel();
                var frame = new Border
                {
                    Background = new SolidColorBrush(BgTile),
                    CornerRadius = new CornerRadius(12),
                    Padding = new Thickness(4),
                    Child = canvas
                };
                inner.Children.Add(frame);
                inner.Children.Add(new TextBlock
                {
                    Text = spec.Name,
                    FontSize = 13.5,
                    FontWeight = FontWeights.Bold,
                    Foreground = new SolidColorBrush(Ink900),
                    Margin = new Thickness(0, 8, 0, 2)
                });
                inner.Children.Add(new TextBlock
                {
                    Text = spec.Tagline,
                    FontSize = 11,
                    Foreground = new SolidColorBrush(Ink500),
                    TextWrapping = TextWrapping.Wrap
                });

                var itemCard = new Border
                {
                    Background = new SolidColorBrush(BgCard),
                    CornerRadius = new CornerRadius(16),
                    Padding = new Thickness(10),
                    BorderBrush = new SolidColorBrush(Color.FromRgb(0xE5, 0xE8, 0xEB)),
                    BorderThickness = new Thickness(1),
                    Cursor = Cursors.Hand,
                    Child = inner
                };
                string capturedId = spec.Id;
                itemCard.MouseLeftButtonUp += delegate
                {
                    if (BreedSelected != null) BreedSelected(capturedId);
                };

                int row = (i / 2) * 2;
                int col = (i % 2) * 2;
                Grid.SetRow(itemCard, row);
                Grid.SetColumn(itemCard, col);
                _breedGrid.Children.Add(itemCard);
                _breedCards[spec.Id] = itemCard;
            }
            ApplySkinUi(CatSkinHelper.Parse(_cfg.CatSkin));
        }

        private void SwitchTab(int tabIndex)
        {
            bool isHome = (tabIndex == 0);
            _homeTabPanel.Visibility = isHome ? Visibility.Visible : Visibility.Collapsed;
            _skinTabPanel.Visibility = isHome ? Visibility.Collapsed : Visibility.Visible;

            _tabHomeBtn.Background = new SolidColorBrush(isHome ? BgCard : Colors.Transparent);
            _tabHomeBtn.Foreground = new SolidColorBrush(isHome ? Ink900 : Ink500);
            _tabSkinBtn.Background = new SolidColorBrush(isHome ? Colors.Transparent : BgCard);
            _tabSkinBtn.Foreground = new SolidColorBrush(isHome ? Ink500 : Ink900);
        }

        private Border BuildSkinOptionCard(string title, string desc, CatVisualCanvas preview, CatSkin skin, out TextBlock badgeText, out TextBlock titleText, out TextBlock descText)
        {
            var card = MakeCard();
            card.Cursor = Cursors.Hand;

            var grid = new Grid();
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(160) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            var frame = new Border
            {
                Background = new SolidColorBrush(BgTile),
                CornerRadius = new CornerRadius(16),
                Padding = new Thickness(6),
                Child = preview
            };
            Grid.SetColumn(frame, 0);
            grid.Children.Add(frame);

            var info = new StackPanel { Margin = new Thickness(16, 4, 0, 4), VerticalAlignment = VerticalAlignment.Center };
            titleText = new TextBlock
            {
                Text = title,
                FontSize = 15.5,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(Ink900)
            };
            info.Children.Add(titleText);
            descText = new TextBlock
            {
                Text = desc,
                FontSize = 12.5,
                Foreground = new SolidColorBrush(Ink500),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 6, 0, 12)
            };
            info.Children.Add(descText);

            badgeText = new TextBlock
            {
                Text = "이 스킨 쓰기",
                FontSize = 12.5,
                FontWeight = FontWeights.Bold,
                Foreground = new SolidColorBrush(TossBlueText)
            };
            var badgePill = new Border
            {
                Background = new SolidColorBrush(TossBlueSoft),
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(12, 6, 12, 6),
                HorizontalAlignment = HorizontalAlignment.Left,
                Child = badgeText
            };
            info.Children.Add(badgePill);

            Grid.SetColumn(info, 1);
            grid.Children.Add(info);
            card.Child = grid;

            CatSkin capturedSkin = skin;
            card.MouseLeftButtonUp += delegate
            {
                if (SkinSelected != null) SkinSelected(capturedSkin);
            };
            return card;
        }

        // ---- PC QR 세션 발급 및 폴링 ----

        private async Task GeneratePcQrSessionAsync()
        {
            if (!_fb.IsConfigured)
            {
                _qrTimerText.Text = "Firebase 설정(catcam.env)이 없어요.";
                return;
            }
            if (_activeQrSession != null)
            {
                await _fb.DeletePcPairingAsync(_activeQrSession.Sid);
                _activeQrSession = null;
            }

            try
            {
                _refreshQrBtn.IsEnabled = false;
                _qrTimerText.Text = "새 QR 코드를 만들고 있어요...";
                _cfg.PcName = string.IsNullOrWhiteSpace(_pcNameBox.Text) ? "윈도우 PC" : _pcNameBox.Text.Trim();
                ConfigStore.Save(_cfg);

                PcPairingSession session = await _fb.CreatePcPairingSessionAsync(_cfg.PcName);
                _activeQrSession = session;
                _qrDisplayImage.Source = RenderQrBitmap(session.QrUri);
                UpdateQrCountdownText();
                StartQrPolling();
            }
            catch (Exception ex)
            {
                _qrTimerText.Text = "QR 생성 실패";
                ShowFeedback(ex.Message, true);
            }
            finally
            {
                _refreshQrBtn.IsEnabled = true;
            }
        }

        private void StartQrPolling()
        {
            if (_qrPollTimer == null)
            {
                _qrPollTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
                _qrPollTimer.Tick += delegate { OnQrPollTick(); };
            }
            if (!_qrPollTimer.IsEnabled) _qrPollTimer.Start();
        }

        private void StopQrPolling()
        {
            if (_qrPollTimer != null && _qrPollTimer.IsEnabled) _qrPollTimer.Stop();
        }

        private void OnQrPollTick()
        {
            if (!IsVisible || !string.IsNullOrEmpty(_cfg.HomeId))
            {
                StopQrPolling();
                return;
            }
            if (_activeQrSession == null) return;

            if (DateTime.UtcNow >= _activeQrSession.ExpiresAtUtc)
            {
                _qrTimerText.Text = "QR 유효시간(3분) 만료 — '새 QR 발급'을 눌러주세요";
                _qrDisplayImage.Opacity = 0.25;
                string expiredSid = _activeQrSession.Sid;
                _activeQrSession = null;
                Task unused = _fb.DeletePcPairingAsync(expiredSid);
                return;
            }

            _qrDisplayImage.Opacity = 1.0;
            UpdateQrCountdownText();

            if (!_qrPollBusy)
            {
                Task unused = PollQrApprovalOnceAsync();
            }
        }

        private void UpdateQrCountdownText()
        {
            if (_activeQrSession == null) return;
            TimeSpan left = _activeQrSession.ExpiresAtUtc - DateTime.UtcNow;
            if (left.TotalSeconds < 0) left = TimeSpan.Zero;
            _qrTimerText.Text = string.Format("{0}:{1:00} 뒤 만료 · 폰에서 QR을 찍어주세요", (int)left.TotalMinutes, left.Seconds);
        }

        private async Task PollQrApprovalOnceAsync()
        {
            if (_qrPollBusy || _activeQrSession == null) return;
            _qrPollBusy = true;
            string sid = _activeQrSession.Sid;
            try
            {
                PcPairingPollResult res = await _fb.PollPcPairingAsync(sid);
                if (res == null) return;
                if (res.State == "ok" && !string.IsNullOrEmpty(res.HomeId))
                {
                    _activeQrSession = null;
                    StopQrPolling();
                    await _fb.DeletePcPairingAsync(sid);
                    _cfg.HomeId = res.HomeId;
                    ConfigStore.Save(_cfg);
                    ShowFeedback("폰과 안전하게 연결됐어요! 고양이 상태를 불러옵니다.", false);
                    if (RefreshHomeRequested != null) RefreshHomeRequested();
                }
                else if (res.State == "no")
                {
                    _activeQrSession = null;
                    await _fb.DeletePcPairingAsync(sid);
                    ShowFeedback("폰에서 연결이 거절됐어요. 다시 시도하려면 '새 QR 발급'을 눌러주세요.", true);
                }
            }
            catch { }
            finally
            {
                _qrPollBusy = false;
            }
        }

        private static BitmapImage RenderQrBitmap(string content)
        {
            var writer = new BarcodeWriter
            {
                Format = BarcodeFormat.QR_CODE,
                Options = new EncodingOptions
                {
                    Width = 240,
                    Height = 240,
                    Margin = 1,
                    PureBarcode = true
                }
            };
            using (Bitmap bmp = writer.Write(content))
            {
                return ToBitmapImage(bmp);
            }
        }

        // ---- 보조 QR/링크 처리 ----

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
                if (_cfg.AiDeveloperMode)
                {
                    ShowFeedback("개발자 AI 모드가 켜져 있어 카메라 AI 감지에만 반응합니다.", false);
                    return;
                }
                _cfg.ManualMode = mode.ToString().ToLowerInvariant();
                ConfigStore.Save(_cfg);
                _catWin.SetDisplayStatus(mode, CatStatusHelper.ShortLabel(mode));
                SyncPreviewMode(mode);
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

        private async Task HandleQrOrUriAsync(string raw)
        {
            if (_qrHandling) return;
            ParsedQrResult parsed = InviteParser.Parse(raw);
            if (parsed == null)
            {
                ShowFeedback("인식할 수 있는 냥캠 초대 링크 또는 QR이 아닙니다.", true);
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
                    ShowFeedback("카메라 '" + parsed.Camera.Name + "'를 등록했습니다!", false);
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
                        ShowFeedback("수락 대기 시간(90초)이 지났습니다.", true);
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
                ShowFeedback("이미지에서 QR 코드를 찾지 못했어요.", true);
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

        private void SetTopmost(bool on)
        {
            _cfg.Topmost = on;
            _catWin.Topmost = on;
            ConfigStore.Save(_cfg);
        }

        private void SetAiDevMode(bool on)
        {
            _cfg.AiDeveloperMode = on;
            ConfigStore.Save(_cfg);
            if (AiDeveloperModeChanged != null) AiDeveloperModeChanged(on);
        }

        private async Task DisconnectHomeAsync()
        {
            if (_activeQrSession != null)
            {
                await _fb.DeletePcPairingAsync(_activeQrSession.Sid);
                _activeQrSession = null;
            }
            await _fb.LeaveHomeAndRotateAsync();
            ShowFeedback("집 연결을 끊고 PC 보안 토큰도 새로 초기화했어요.", false);
            UpdateSnapshot(null, CatStatusHelper.FromPetStatus(_cfg.ManualMode), "미리보기 모드");
            await GeneratePcQrSessionAsync();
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
                        key.SetValue("CatCamDesktop", "\"" + exe + "\" --background");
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
