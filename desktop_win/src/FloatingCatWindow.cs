using System;
using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Shapes;

namespace CatCamDesktop
{
    public class CatVisualCanvas : FrameworkElement
    {
        private readonly CatRenderer _renderer = new CatRenderer();
        private readonly Stopwatch _sw = Stopwatch.StartNew();

        public CatAnimMode Mode { get; set; }
        public CatSkin Skin { get; set; }
        public string BreedId { get; set; }
        public bool IsHovered { get; set; }

        public CatVisualCanvas()
        {
            Mode = CatAnimMode.Play;
            Skin = CatSkin.NanoBanana;
            BreedId = "cheese_tabby";
            RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality);
            CompositionTarget.Rendering += OnRenderFrame;
        }

        private void OnRenderFrame(object sender, EventArgs e)
        {
            InvalidateVisual();
        }

        protected override void OnRender(DrawingContext dc)
        {
            base.OnRender(dc);
            _renderer.Draw(dc, ActualWidth, ActualHeight, Mode, Skin, BreedId, _sw.Elapsed.TotalSeconds, IsHovered);
        }

        public void DisposeTimer()
        {
            CompositionTarget.Rendering -= OnRenderFrame;
        }
    }

    /// <summary>
    /// 투명 배경으로 바탕화면에 고정되어 떠 있는 치즈 고양이 창.
    /// 자동으로 돌아다니지 않고 사용자가 드래그해서 놓은 위치에 머문다.
    /// </summary>
    public class FloatingCatWindow : Window
    {
        private const double BubbleAreaHeight = 42.0;

        private readonly AppConfig _cfg;
        private readonly CatVisualCanvas _canvas;
        private readonly StackPanel _speechBubble;
        private readonly TextBlock _speechText;
        private readonly Border _pillBadge;
        private readonly TextBlock _pillText;
        private Point _dragStartMouse;
        private Point _dragStartWin;
        private bool _dragging;
        private bool _movedDuringDrag;

        public event Action OpenDashboardRequested;
        public event Action OpenCameraRequested;
        public event Action<CatAnimMode> ManualModeSelected;
        public event Action<CatSkin> SkinSelected;
        public event Action<string> BreedSelected;
        public event Action ExitRequested;

        public FloatingCatWindow(AppConfig cfg)
        {
            _cfg = cfg;

            Title = "냥캠 고양이";
            WindowStyle = WindowStyle.None;
            AllowsTransparency = true;
            Background = Brushes.Transparent;
            ResizeMode = ResizeMode.NoResize;
            ShowInTaskbar = false;
            Topmost = _cfg.Topmost;

            ApplyScale(_cfg.CatScale);
            RestorePosition();

            var root = new Grid();
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(BubbleAreaHeight) });
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

            // 고양이 머리 위 상시 행동 말풍선 (현재 무슨 행동 중인지 표시)
            _speechText = new TextBlock
            {
                Text = SpeechTextFor(CatStatusHelper.FromPetStatus(_cfg.ManualMode)),
                Foreground = new SolidColorBrush(Color.FromRgb(0x19, 0x1F, 0x28)),
                FontFamily = new FontFamily("Malgun Gothic"),
                FontSize = 11.5,
                FontWeight = FontWeights.Bold,
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            var bubbleBody = new Border
            {
                Background = new SolidColorBrush(Color.FromArgb(245, 0xFF, 0xFF, 0xFF)),
                BorderBrush = new SolidColorBrush(Color.FromArgb(220, 0xD1, 0xD6, 0xDB)),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(13),
                Padding = new Thickness(10, 4, 10, 4),
                HorizontalAlignment = HorizontalAlignment.Center,
                Effect = new DropShadowEffect
                {
                    Color = Colors.Black,
                    Opacity = 0.16,
                    BlurRadius = 8,
                    ShadowDepth = 2
                },
                Child = _speechText
            };
            var bubbleTail = new Polygon
            {
                Points = new PointCollection { new Point(0, 0), new Point(10, 0), new Point(5, 6) },
                Fill = new SolidColorBrush(Color.FromArgb(245, 0xFF, 0xFF, 0xFF)),
                Stroke = new SolidColorBrush(Color.FromArgb(180, 0xD1, 0xD6, 0xDB)),
                StrokeThickness = 0.8,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, -1, 0, 0)
            };
            _speechBubble = new StackPanel
            {
                Orientation = Orientation.Vertical,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new Thickness(4, 0, 4, 2),
                IsHitTestVisible = false
            };
            _speechBubble.Children.Add(bubbleBody);
            _speechBubble.Children.Add(bubbleTail);
            Grid.SetRow(_speechBubble, 0);
            root.Children.Add(_speechBubble);

            _canvas = new CatVisualCanvas();
            _canvas.Mode = CatStatusHelper.FromPetStatus(_cfg.ManualMode);
            _canvas.Skin = CatSkinHelper.Parse(_cfg.CatSkin);
            _canvas.BreedId = string.IsNullOrEmpty(_cfg.CatBreed) ? "cheese_tabby" : _cfg.CatBreed;
            Grid.SetRow(_canvas, 1);
            root.Children.Add(_canvas);

            // 마우스 올릴 때만 살짝 보이는 상태 배지
            _pillText = new TextBlock
            {
                Text = "놀고 있음",
                Foreground = Brushes.White,
                FontFamily = new FontFamily("Malgun Gothic"),
                FontSize = 11.5,
                FontWeight = FontWeights.SemiBold
            };
            _pillBadge = new Border
            {
                Background = new SolidColorBrush(Color.FromArgb(205, 0x19, 0x1F, 0x28)),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(9, 3, 9, 3),
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new Thickness(0, 0, 0, 4),
                Visibility = Visibility.Collapsed,
                Child = _pillText
            };
            Grid.SetRow(_pillBadge, 1);
            root.Children.Add(_pillBadge);

            Content = root;

            MouseEnter += delegate
            {
                _canvas.IsHovered = true;
                _pillBadge.Visibility = Visibility.Visible;
            };
            MouseLeave += delegate
            {
                _canvas.IsHovered = false;
                _pillBadge.Visibility = Visibility.Collapsed;
            };
            MouseLeftButtonDown += OnMouseDown;
            MouseMove += OnMouseMove;
            MouseLeftButtonUp += OnMouseUp;

            BuildContextMenu();
        }

        public void ApplyScale(double scale)
        {
            double s = Math.Max(0.65, Math.Min(1.85, scale));
            Width = Math.Round(CatRenderer.BaseW * s);
            Height = Math.Round(CatRenderer.BaseH * s + BubbleAreaHeight);
        }

        public void SetDisplayStatus(CatAnimMode mode, string statusText, string customSpeechText = "")
        {
            _canvas.Mode = mode;
            string label = string.IsNullOrEmpty(statusText) ? CatStatusHelper.ShortLabel(mode) : statusText;
            _pillText.Text = label;
            _speechText.Text = !string.IsNullOrWhiteSpace(customSpeechText)
                ? customSpeechText
                : SpeechTextFor(mode);
        }

        private static string SpeechTextFor(CatAnimMode mode)
        {
            switch (mode)
            {
                case CatAnimMode.Sleep: return "꿀잠 자는 중 zZ";
                case CatAnimMode.Walk: return "산책 중이에요";
                case CatAnimMode.Hospital: return "병원 진료 중";
                case CatAnimMode.Home: return "편하게 쉬는 중";
                case CatAnimMode.Bath: return "목욕하는 중!";
                case CatAnimMode.Eat: return "밥·간식 먹는 중";
                case CatAnimMode.Groom: return "그루밍하는 중";
                default: return "신나게 노는 중!";
            }
        }

        public void SetSkin(CatSkin skin)
        {
            _canvas.Skin = skin;
        }

        public void ResetPosition()
        {
            var area = SystemParameters.WorkArea;
            Left = area.Right - Width - 36;
            Top = area.Bottom - Height - 36;
            _cfg.PosX = Left;
            _cfg.PosY = Top;
            ConfigStore.Save(_cfg);
        }

        public void EnsureOnScreen()
        {
            var area = SystemParameters.WorkArea;
            if (Left < area.Left) Left = area.Left + 16;
            if (Top < area.Top) Top = area.Top + 16;
            if (Left > area.Right - Width) Left = area.Right - Width - 16;
            if (Top > area.Bottom - Height) Top = area.Bottom - Height - 16;
            _cfg.PosX = Left;
            _cfg.PosY = Top;
            ConfigStore.Save(_cfg);
        }

        private void RestorePosition()
        {
            var area = SystemParameters.WorkArea;
            if (_cfg.PosX >= area.Left && _cfg.PosX <= area.Right - Width &&
                _cfg.PosY >= area.Top && _cfg.PosY <= area.Bottom - Height)
            {
                Left = _cfg.PosX;
                Top = _cfg.PosY;
            }
            else
            {
                Left = area.Right - Width - 36;
                Top = area.Bottom - Height - 36;
            }
        }

        private void OnMouseDown(object sender, MouseButtonEventArgs e)
        {
            if (e.ClickCount == 2)
            {
                if (OpenDashboardRequested != null) OpenDashboardRequested();
                return;
            }
            _dragging = true;
            _movedDuringDrag = false;
            _dragStartMouse = PointToScreen(e.GetPosition(this));
            _dragStartWin = new Point(Left, Top);
            CaptureMouse();
        }

        private void OnMouseMove(object sender, MouseEventArgs e)
        {
            if (!_dragging) return;
            Point now = PointToScreen(e.GetPosition(this));
            double dx = now.X - _dragStartMouse.X;
            double dy = now.Y - _dragStartMouse.Y;
            if (Math.Abs(dx) > 3 || Math.Abs(dy) > 3) _movedDuringDrag = true;
            Left = _dragStartWin.X + dx;
            Top = _dragStartWin.Y + dy;
        }

        private void OnMouseUp(object sender, MouseButtonEventArgs e)
        {
            if (!_dragging) return;
            _dragging = false;
            ReleaseMouseCapture();
            if (_movedDuringDrag)
            {
                _cfg.PosX = Left;
                _cfg.PosY = Top;
                ConfigStore.Save(_cfg);
            }
        }

        private void BuildContextMenu()
        {
            var menu = new ContextMenu();

            menu.Items.Add(MakeItem("냥캠 대시보드 / QR 연결", delegate { if (OpenDashboardRequested != null) OpenDashboardRequested(); }));
            menu.Items.Add(MakeItem("실시간 카메라 보기", delegate { if (OpenCameraRequested != null) OpenCameraRequested(); }));
            menu.Items.Add(new Separator());

            var modeMenu = new MenuItem { Header = "고양이 모습 바꾸기 (8종)" };
            modeMenu.Items.Add(MakeItem("놀고 있음 (실타래 공)", delegate { PickMode(CatAnimMode.Play); }));
            modeMenu.Items.Add(MakeItem("자는 중 (쿠션·Zzz)", delegate { PickMode(CatAnimMode.Sleep); }));
            modeMenu.Items.Add(MakeItem("산책 중 (하네스·나비)", delegate { PickMode(CatAnimMode.Walk); }));
            modeMenu.Items.Add(MakeItem("병원 (넥카라·반창고)", delegate { PickMode(CatAnimMode.Hospital); }));
            modeMenu.Items.Add(MakeItem("캣타워 휴식 (집)", delegate { PickMode(CatAnimMode.Home); }));
            modeMenu.Items.Add(MakeItem("목욕·샤워 중", delegate { PickMode(CatAnimMode.Bath); }));
            modeMenu.Items.Add(MakeItem("밥·간식 먹는 중", delegate { PickMode(CatAnimMode.Eat); }));
            modeMenu.Items.Add(MakeItem("그루밍 (세수)", delegate { PickMode(CatAnimMode.Groom); }));
            menu.Items.Add(modeMenu);

            var skinMenu = new MenuItem { Header = "고양이 스킨 바꾸기" };
            skinMenu.Items.Add(MakeItem("나노바나나 리깅 (파츠 에디션)", delegate { PickSkin(CatSkin.NanoBanana); }));
            CatBreedGroup[] groups = new CatBreedGroup[]
            {
                CatBreedGroup.Tabby, CatBreedGroup.Patterned, CatBreedGroup.Pointed, CatBreedGroup.Solid, CatBreedGroup.Specialty
            };
            for (int gi = 0; gi < groups.Length; gi++)
            {
                var grpItem = new MenuItem { Header = "코드 벡터 · " + CatBreeds.GroupLabel(groups[gi]) };
                var breeds = CatBreeds.InGroup(groups[gi]);
                for (int bi = 0; bi < breeds.Count; bi++)
                {
                    string bid = breeds[bi].Id;
                    grpItem.Items.Add(MakeItem(breeds[bi].Name, delegate { PickBreed(bid); }));
                }
                skinMenu.Items.Add(grpItem);
            }
            menu.Items.Add(skinMenu);

            var topItem = new MenuItem { Header = "항상 다른 창 위에 띄우기", IsCheckable = true, IsChecked = _cfg.Topmost };
            topItem.Click += delegate
            {
                _cfg.Topmost = topItem.IsChecked;
                Topmost = _cfg.Topmost;
                ConfigStore.Save(_cfg);
            };
            menu.Items.Add(topItem);

            menu.Items.Add(MakeItem("화면 오른쪽 아래로 위치 초기화", delegate { ResetPosition(); }));
            menu.Items.Add(new Separator());
            menu.Items.Add(MakeItem("끝내기", delegate { if (ExitRequested != null) ExitRequested(); }));

            ContextMenu = menu;
        }

        private void PickMode(CatAnimMode mode)
        {
            if (ManualModeSelected != null) ManualModeSelected(mode);
        }

        private void PickSkin(CatSkin skin)
        {
            if (SkinSelected != null) SkinSelected(skin);
        }

        private void PickBreed(string breedId)
        {
            if (BreedSelected != null) BreedSelected(breedId);
        }

        public void SetBreed(string breedId)
        {
            _canvas.BreedId = breedId;
            _canvas.InvalidateVisual();
        }

        private static MenuItem MakeItem(string header, Action click)
        {
            var mi = new MenuItem { Header = header };
            mi.Click += delegate { click(); };
            return mi;
        }

        protected override void OnClosed(EventArgs e)
        {
            _canvas.DisposeTimer();
            base.OnClosed(e);
        }
    }
}
