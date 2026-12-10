using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace CatCamDesktop
{
    /// <summary>
    /// 나노바나나로 생성·분리한 신체·소품 파츠(머리·자는머리·몸통·꼬리·앞다리·뒷다리·소품)를
    /// 관절 피벗(목·어깨·골반·꼬리) 기준으로 조립해 60fps로 움직이는 파츠 리깅 렌더러.
    /// </summary>
    public class CatRenderer
    {
        public const double BaseW = 240.0;
        public const double BaseH = 190.0;

        private static readonly Dictionary<string, BitmapSource> Parts = new Dictionary<string, BitmapSource>();
        private static readonly ClassicCatRenderer ClassicRenderer = new ClassicCatRenderer();
        private static bool _loaded;

        private static readonly Color OutlineColor = Color.FromRgb(0x6D, 0x86, 0xA4);
        private static readonly Color DarkInkColor = Color.FromRgb(0x2B, 0x34, 0x42);
        private static readonly Brush ShadowBrush = FreezeBrush(Color.FromArgb(40, 25, 31, 40));
        private static readonly Brush HoverGlowBrush = FreezeBrush(Color.FromArgb(24, 0x31, 0x82, 0xF6));
        private static readonly Brush DarkLimbTint = FreezeBrush(Color.FromArgb(52, 0x6B, 0x3A, 0x0A));

        private static readonly Brush CushionFill = FreezeBrush(Color.FromRgb(0xCE, 0xE2, 0xFA));
        private static readonly Brush CushionTopFill = FreezeBrush(Color.FromRgb(0xEB, 0xF3, 0xFE));
        private static readonly Pen BrownOutline22 = FreezePen(FreezeBrush(Color.FromRgb(0xA6, 0xC1, 0xE0)), 2.0);
        private static readonly Pen BrownOutline18 = FreezePen(FreezeBrush(Color.FromRgb(0xC9, 0x8A, 0x52)), 1.6);
        private static readonly Pen CushionCreasePen = FreezePen(FreezeBrush(Color.FromRgb(0xB2, 0xCC, 0xEA)), 1.6);

        private static readonly Brush BubbleFill = FreezeBrush(Color.FromArgb(145, 0xD2, 0xEA, 0xFF));
        private static readonly Pen BubbleStroke = FreezePen(FreezeBrush(Color.FromArgb(220, 0xFF, 0xFF, 0xFF)), 1.2);
        private static readonly Brush WhiteBrush = FreezeBrush(Colors.White);

        private static readonly Brush HarnessFill = FreezeBrush(Color.FromRgb(0x2E, 0xB8, 0x75));
        private static readonly Pen HarnessPen = FreezePen(HarnessFill, 4.6);
        private static readonly Pen HarnessOutlinePen = FreezePen(FreezeBrush(Color.FromRgb(0x20, 0x8C, 0x56)), 7.0);
        private static readonly Brush BellGold = FreezeBrush(Color.FromRgb(0xFF, 0xC2, 0x33));
        private static readonly Brush Leaf1 = FreezeBrush(Color.FromRgb(0x2E, 0xB8, 0x75));
        private static readonly Brush Leaf2 = FreezeBrush(Color.FromRgb(0x5C, 0xD6, 0x99));

        private static readonly Brush ConeBackFill = FreezeBrush(Color.FromArgb(120, 0xBA, 0xDC, 0xFF));
        private static readonly Brush ConeFrontFill = FreezeBrush(Color.FromArgb(170, 0xD6, 0xEB, 0xFF));
        private static readonly Pen ConeRimPen = FreezePen(FreezeBrush(Color.FromRgb(0x5A, 0x9E, 0xDB)), 1.9);
        private static readonly Brush BandageFill = FreezeBrush(Color.FromRgb(0xFF, 0xFA, 0xF2));
        private static readonly Brush BandageRed = FreezeBrush(Color.FromRgb(0xF0, 0x44, 0x52));

        private static readonly HashSet<string> BodyPartNames = new HashSet<string>
        {
            "head", "head_sleep", "torso", "tail", "leg_front", "leg_hind"
        };
        private static readonly HashSet<string> LoadedBreeds = new HashSet<string>();
        private static string _activeBreedId = "cheese_tabby";

        private static void EnsureLoaded(string breedId = "cheese_tabby")
        {
            if (!_loaded)
            {
                _loaded = true;
                string[] props = new string[]
                {
                    "wand", "ball", "butterfly", "medkit", "heart",
                    "head", "head_sleep", "torso", "tail", "leg_front", "leg_hind"
                };
                foreach (string n in props) LoadPart(n, null);
            }
            string b = string.IsNullOrEmpty(breedId) ? "cheese_tabby" : breedId;
            if (!LoadedBreeds.Contains(b))
            {
                LoadedBreeds.Add(b);
                foreach (string n in BodyPartNames) LoadPart(n, b);
            }
        }

        private static void LoadPart(string name, string breedId)
        {
            try
            {
                string cacheKey = string.IsNullOrEmpty(breedId) ? name : (breedId + "/" + name);
                Assembly asm = Assembly.GetExecutingAssembly();
                string res = string.IsNullOrEmpty(breedId)
                    ? ("CatCamDesktop.parts." + name + ".png")
                    : ("CatCamDesktop.parts." + breedId + "." + name + ".png");
                using (Stream s = asm.GetManifestResourceStream(res))
                {
                    if (s != null) { Parts[cacheKey] = DecodeFrozen(s); return; }
                }

                string exeDir = Path.GetDirectoryName(asm.Location) ?? AppDomain.CurrentDomain.BaseDirectory;
                string disk = string.IsNullOrEmpty(breedId)
                    ? Path.Combine(Path.Combine(exeDir, "parts"), name + ".png")
                    : Path.Combine(Path.Combine(Path.Combine(exeDir, "parts"), breedId), name + ".png");
                if (File.Exists(disk))
                {
                    using (var fs = File.OpenRead(disk)) { Parts[cacheKey] = DecodeFrozen(fs); }
                }
            }
            catch { }
        }

        private static BitmapSource DecodeFrozen(Stream stream)
        {
            var bi = new BitmapImage();
            bi.BeginInit();
            bi.StreamSource = stream;
            bi.CacheOption = BitmapCacheOption.OnLoad;
            bi.EndInit();
            bi.Freeze();
            return bi;
        }

        private static BitmapSource GetPart(string name)
        {
            BitmapSource b;
            if (BodyPartNames.Contains(name))
            {
                if (Parts.TryGetValue(_activeBreedId + "/" + name, out b)) return b;
                if (Parts.TryGetValue("cheese_tabby/" + name, out b)) return b;
            }
            return Parts.TryGetValue(name, out b) ? b : null;
        }

        public void Draw(DrawingContext dc, double width, double height, CatAnimMode mode, double tSec, bool hovered)
        {
            Draw(dc, width, height, mode, CatSkin.NanoBanana, "cheese_tabby", tSec, hovered);
        }

        public void Draw(DrawingContext dc, double width, double height, CatAnimMode mode, CatSkin skin, double tSec, bool hovered)
        {
            Draw(dc, width, height, mode, skin, "cheese_tabby", tSec, hovered);
        }

        public void Draw(DrawingContext dc, double width, double height, CatAnimMode mode, CatSkin skin, string breedId, double tSec, bool hovered)
        {
            if (width <= 0 || height <= 0) return;
            if (skin == CatSkin.Classic)
            {
                VectorCatRenderer.Draw(dc, width, height, mode, breedId, tSec, hovered);
                return;
            }

            _activeBreedId = string.IsNullOrEmpty(breedId) ? "cheese_tabby" : breedId;
            EnsureLoaded(_activeBreedId);

            double s = Math.Min(width / BaseW, height / BaseH);
            dc.PushTransform(new TranslateTransform((width - BaseW * s) / 2.0, (height - BaseH * s) / 2.0));
            dc.PushTransform(new ScaleTransform(s, s));

            if (hovered)
            {
                dc.DrawRoundedRectangle(HoverGlowBrush, null, new Rect(6, 4, BaseW - 12, BaseH - 8), 24, 24);
            }

            switch (mode)
            {
                case CatAnimMode.Sleep:
                    DrawSleepRig(dc, tSec);
                    break;
                case CatAnimMode.Walk:
                    DrawWalkRig(dc, tSec);
                    break;
                case CatAnimMode.Hospital:
                    DrawHospitalRig(dc, tSec);
                    break;
                case CatAnimMode.Home:
                    DrawHomeRig(dc, tSec);
                    break;
                case CatAnimMode.Bath:
                    DrawBathRig(dc, tSec);
                    break;
                case CatAnimMode.Eat:
                    DrawEatRig(dc, tSec);
                    break;
                case CatAnimMode.Groom:
                    DrawGroomRig(dc, tSec);
                    break;
                case CatAnimMode.Play:
                default:
                    DrawPlayRig(dc, tSec);
                    break;
            }

            dc.Pop();
            dc.Pop();
        }

        // ---------------- 1. 놀고 있는 치즈 (앞발 펀치 + 꼬리 살랑 + 굴러가는 실타래 공 + 낚싯대) ----------------

        private void DrawPlayRig(DrawingContext dc, double t)
        {
            double tailRot = Math.Sin(t * 4.4) * 14.0;
            double wandRot = -6.0 + Math.Sin(t * 2.8) * 10.0;
            double armRaise = Math.Max(0, Math.Sin(t * 5.0));
            double armRot = armRaise * 50.0;
            double bodyBob = -Math.Abs(Math.Sin(t * 2.5)) * 2.2;
            double headRot = Math.Sin(t * 2.5) * 4.0 - armRaise * 3.5;
            double ballSlide = Math.Sin(t * 2.5) * 8.0;
            double ballSpin = Math.Sin(t * 2.5) * -35.0;

            dc.DrawEllipse(ShadowBrush, null, new Point(144, 168), 58, 8.5);
            dc.DrawEllipse(ShadowBrush, null, new Point(62 + ballSlide, 169), 20, 5.5);

            DrawPartPivoted(dc, "wand", 20, 82, 64, 68, 0.14, 0.88, wandRot);
            DrawPartPivoted(dc, "leg_front", 108, 127 + bodyBob, 17, 41, 0.50, 0.18, 6.0, darken: true);
            DrawPartPivoted(dc, "tail", 184, 122 + bodyBob, 40, 52, 0.18, 0.88, tailRot);
            DrawTorso(dc, 85, 96 + bodyBob, 114, 60, 1.0, 1.0);
            DrawPartPivoted(dc, "leg_hind", 174, 127 + bodyBob, 25, 44, 0.50, 0.22, -6.0);
            DrawPartPivoted(dc, "leg_front", 123, 126 + bodyBob, 18, 44, 0.50, 0.18, armRot);
            DrawPartPivoted(dc, "head", 110, 108 + bodyBob, 100, 81, 0.52, 0.86, headRot);
            DrawPartPivoted(dc, "ball", 62 + ballSlide, 155, 42, 30, 0.42, 0.50, ballSpin);
        }

        // ---------------- 2. 자는 치즈 ----------------

        private void DrawSleepRig(DrawingContext dc, double t)
        {
            double breath = (Math.Sin(t * 2.0) + 1.0) * 0.5;
            double sx = 1.0 + breath * 0.024;
            double sy = 1.0 - breath * 0.028;
            double headNod = -3.0 + breath * 2.2;
            double tailRot = 72.0 + Math.Sin(t * 1.4) * 4.5;

            dc.DrawEllipse(ShadowBrush, null, new Point(126, 169), 88, 11);
            dc.DrawEllipse(CushionFill, BrownOutline22, new Point(126, 148), 84, 24);
            dc.DrawEllipse(CushionTopFill, null, new Point(126, 143), 74, 16);
            dc.DrawGeometry(null, CushionCreasePen, Geometry.Parse("M84,150 Q126,162 168,150"));

            DrawPartPivoted(dc, "tail", 178, 138, 38, 50, 0.18, 0.88, tailRot);
            DrawTorso(dc, 85, 100, 114, 60, sx, sy);
            DrawPartPivoted(dc, "leg_front", 128, 146, 16, 36, 0.50, 0.18, 84.0, darken: true);
            DrawPartPivoted(dc, "leg_front", 142, 148, 16, 36, 0.50, 0.18, 86.0);

            double hx = 108;
            double hy = 123 - breath * 1.6;
            DrawPartPivoted(dc, "head_sleep", hx, hy, 100, 81, 0.52, 0.86, headNod);

            double bubR = 4.2 + breath * 4.2;
            double bx = hx - 20 - breath * 2.0;
            double by = hy - 14 - breath * 1.5;
            dc.DrawEllipse(BubbleFill, BubbleStroke, new Point(bx, by), bubR, bubR);
            dc.DrawEllipse(WhiteBrush, null, new Point(bx - bubR * 0.3, by - bubR * 0.3), 1.4, 1.4);

            DrawFloatingZ(dc, 164, 54, t, 0.0, 17);
            DrawFloatingZ(dc, 184, 36, t, 0.5, 13);
        }

        // ---------------- 3. 산책 중인 치즈 ----------------

        private void DrawWalkRig(DrawingContext dc, double t)
        {
            double phase = t * 7.2;
            double swing = Math.Sin(phase) * 24.0;
            double bob = -Math.Abs(Math.Sin(phase)) * 4.5;
            double tilt = Math.Cos(phase) * 2.2;
            double tailRot = -6.0 + Math.Sin(phase * 0.8) * 12.0;

            dc.DrawEllipse(ShadowBrush, null, new Point(140, 169), 60, 8.5);

            long ms = (long)(t * 1000.0);
            DrawLeaf(dc, 62 + ((ms / 15) % 140), 167, 5.0, 2.2, Leaf1, -15);
            DrawLeaf(dc, 62 + (((ms + 1100) / 15) % 140), 170, 4.2, 2.0, Leaf2, 14);

            DrawPartPivoted(dc, "leg_front", 104, 127 + bob, 17, 42, 0.50, 0.18, swing, darken: true);
            DrawPartPivoted(dc, "leg_hind", 158, 125 + bob, 24, 43, 0.50, 0.22, -swing, darken: true);
            DrawPartPivoted(dc, "tail", 184, 114 + bob, 38, 50, 0.18, 0.88, tailRot);

            dc.PushTransform(new RotateTransform(tilt, 142, 124 + bob));
            DrawTorso(dc, 85, 92 + bob, 114, 60, 1.0, 1.0);
            DrawWalkHarness(dc, 85, 92 + bob);
            dc.Pop();

            DrawPartPivoted(dc, "leg_front", 124, 127 + bob, 18, 44, 0.50, 0.18, -swing);
            DrawPartPivoted(dc, "leg_hind", 174, 126 + bob, 25, 44, 0.50, 0.22, swing);
            DrawPartPivoted(dc, "head", 109, 103 + bob * 0.85, 100, 81, 0.52, 0.86, Math.Sin(phase) * 3.5);

            double bfx = 44 + Math.Sin(t * 2.8) * 6.0;
            double bfy = 44 + Math.Cos(t * 3.6) * 7.0;
            double wingFlap = 0.48 + 0.52 * Math.Abs(Math.Sin(t * 14.0));
            BitmapSource bf = GetPart("butterfly");
            if (bf != null)
            {
                dc.PushTransform(new TranslateTransform(bfx, bfy));
                dc.PushTransform(new ScaleTransform(wingFlap, 1.0));
                dc.DrawImage(bf, new Rect(-18, -18, 36, 36));
                dc.Pop();
                dc.Pop();
            }
        }

        // ---------------- 4. 병원 간 치즈 ----------------

        private void DrawHospitalRig(DrawingContext dc, double t)
        {
            double breath = (Math.Sin(t * 2.2) + 1.0) * 0.5;
            double headRot = Math.Sin(t * 1.9) * 3.8;
            double tailRot = -8.0 + Math.Sin(t * 2.2) * 5.0;
            double heartScale = 0.90 + 0.14 * Math.Sin(t * 4.5);
            double heartBob = Math.Sin(t * 2.4) * 3.5;

            dc.DrawEllipse(ShadowBrush, null, new Point(144, 168), 58, 8.5);
            dc.DrawEllipse(ShadowBrush, null, new Point(48, 166), 24, 6);

            BitmapSource med = GetPart("medkit");
            if (med != null)
            {
                dc.DrawImage(med, new Rect(26, 118, 44, 52));
            }

            double headPx = 112;
            double headPy = 109;
            dc.PushTransform(new RotateTransform(headRot, headPx, headPy));
            dc.DrawEllipse(ConeBackFill, ConeRimPen, new Point(headPx - 2, headPy - 34), 56, 41);
            dc.Pop();

            DrawPartPivoted(dc, "leg_front", 110, 128, 17, 41, 0.50, 0.18, 4.0, darken: true);
            DrawPartPivoted(dc, "tail", 184, 124, 38, 50, 0.18, 0.88, tailRot);
            DrawTorso(dc, 87, 98, 112, 59, 1.0 + breath * 0.012, 1.0 - breath * 0.014);
            DrawPartPivoted(dc, "leg_hind", 174, 128, 25, 44, 0.50, 0.22, -6.0);
            DrawPartPivoted(dc, "leg_front", 125, 127, 18, 44, 0.50, 0.18, -4.0);

            dc.PushTransform(new RotateTransform(headRot, headPx, headPy));
            DrawPartPivoted(dc, "head", headPx, headPy, 100, 81, 0.52, 0.86, 0);

            dc.PushTransform(new RotateTransform(16, headPx + 14, headPy - 56));
            dc.DrawRoundedRectangle(BandageFill, BrownOutline18, new Rect(headPx + 3, headPy - 62, 22, 10), 4, 4);
            dc.DrawRoundedRectangle(BandageRed, null, new Rect(headPx + 12.5, headPy - 59.5, 3, 5), 1, 1);
            dc.DrawRoundedRectangle(BandageRed, null, new Rect(headPx + 11.5, headPy - 58.5, 5, 3), 1, 1);
            dc.Pop();

            Geometry frontCollar = Geometry.Parse(string.Format(
                CultureInfo.InvariantCulture,
                "M{0},{1} C{2},{3} {4},{5} {6},{7} L{8},{9} C{10},{11} {12},{13} {14},{15} Z",
                headPx - 54, headPy - 20,
                headPx - 36, headPy + 12,
                headPx + 30, headPy + 12,
                headPx + 48, headPy - 20,
                headPx + 34, headPy - 12,
                headPx + 20, headPy + 2,
                headPx - 24, headPy + 2,
                headPx - 38, headPy - 12));
            dc.DrawGeometry(ConeFrontFill, ConeRimPen, frontCollar);
            dc.Pop();

            DrawPartPivoted(dc, "heart", 186, 42 + heartBob, 24 * heartScale, 22 * heartScale, 0.5, 0.5, 0);
        }

        // ---------------- 5~8. 캣타워 · 목욕 · 식사 · 그루밍 나노바나나 리깅 ----------------

        private void DrawHomeRig(DrawingContext dc, double t)
        {
            double tailRot = 68.0 + Math.Sin(t * 2.0) * 8.0;
            double pomRot = Math.Sin(t * 2.4) * 10.0;
            dc.DrawEllipse(ShadowBrush, null, new Point(132, 174), 85, 9);

            Brush woodL = FreezeBrush(Color.FromRgb(0xD6, 0xA8, 0x7C));
            Brush woodM = FreezeBrush(Color.FromRgb(0xC4, 0x92, 0x63));
            Brush creamTop = FreezeBrush(Color.FromRgb(0xF5, 0xEB, 0xDC));
            dc.DrawRoundedRectangle(woodL, null, new Rect(52, 160, 160, 14), 6, 6);
            dc.DrawRoundedRectangle(woodM, null, new Rect(78, 126, 16, 36), 3, 3);
            dc.DrawRoundedRectangle(woodM, null, new Rect(172, 126, 16, 36), 3, 3);
            dc.DrawRoundedRectangle(woodL, null, new Rect(56, 114, 156, 14), 6, 6);
            dc.DrawRoundedRectangle(creamTop, null, new Rect(56, 110, 156, 8), 4, 4);

            dc.PushTransform(new RotateTransform(pomRot, 200, 126));
            dc.DrawLine(FreezePen(FreezeBrush(Color.FromRgb(0x9C, 0xA3, 0xAF)), 1.6), new Point(200, 126), new Point(200, 146));
            dc.DrawEllipse(FreezeBrush(Color.FromRgb(0x59, 0xA5, 0xFF)), null, new Point(200, 150), 6.5, 6.5);
            dc.Pop();

            DrawPartPivoted(dc, "tail", 178, 98, 38, 50, 0.18, 0.88, tailRot);
            DrawTorso(dc, 82, 60, 114, 60, 1.0, 1.0);
            DrawPartPivoted(dc, "leg_front", 102, 108, 16, 36, 0.50, 0.18, 80.0, darken: true);
            DrawPartPivoted(dc, "leg_front", 120, 110, 16, 36, 0.50, 0.18, 84.0);
            DrawPartPivoted(dc, "head", 108, 76, 100, 81, 0.52, 0.86, Math.Sin(t * 1.5) * 2.5);
        }

        private void DrawBathRig(DrawingContext dc, double t)
        {
            double tilt = Math.Sin(t * 2.5) * 4.0;
            dc.DrawEllipse(ShadowBrush, null, new Point(132, 174), 82, 9);

            dc.DrawGeometry(null, FreezePen(FreezeBrush(Color.FromRgb(0x94, 0xA3, 0xB8)), 4.5), Geometry.Parse("M24,36 L44,36 L58,48"));
            dc.PushTransform(new TranslateTransform(62, 52));
            dc.PushTransform(new RotateTransform(-30));
            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0xCB, 0xD5, 0xE1)), null, new Rect(-10, -5, 20, 10), 4, 4);
            dc.Pop();
            dc.Pop();

            long ms = (long)(t * 1000.0);
            for (int i = 0; i < 4; i++)
            {
                double cyc = ((ms + i * 175) % 700) / 700.0;
                byte a = (byte)Math.Max(40, Math.Min(210, (int)((1 - cyc) * 210)));
                dc.DrawEllipse(FreezeBrush(Color.FromArgb(a, 96, 185, 255)), null, new Point(66 + i * 9.0 + cyc * 14, 60 + cyc * 48), 1.7, 3.1);
            }

            DrawTorso(dc, 84, 72, 110, 58, 1.0, 1.0);
            DrawPartPivoted(dc, "head", 110, 86, 100, 81, 0.52, 0.86, tilt);
            Pen foamPen = FreezePen(FreezeBrush(Color.FromRgb(0x93, 0xC5, 0xFD)), 1.3);
            dc.DrawEllipse(WhiteBrush, foamPen, new Point(100, 26), 7.5, 7.5);
            dc.DrawEllipse(WhiteBrush, foamPen, new Point(110, 22), 7.5, 7.5);
            dc.DrawEllipse(WhiteBrush, foamPen, new Point(120, 26), 7.5, 7.5);

            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0x8C, 0xC4, 0xFF)), null, new Rect(56, 114, 154, 54), 20, 20);
            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0xF8, 0xFA, 0xFC)), foamPen, new Rect(50, 108, 166, 14), 7, 7);
            double[] fxs = new double[] { 72, 92, 112, 134, 156 };
            for (int i = 0; i < 5; i++) dc.DrawEllipse(WhiteBrush, foamPen, new Point(fxs[i], 110), 8.5, 8.5);
            dc.DrawEllipse(FreezeBrush(Color.FromRgb(0xFF, 0xD4, 0x3B)), null, new Point(187, 106), 11, 6);
            dc.DrawEllipse(FreezeBrush(Color.FromRgb(0xFF, 0xD4, 0x3B)), null, new Point(182, 98), 5.5, 5.5);
        }

        private void DrawEatRig(DrawingContext dc, double t)
        {
            double nod = Math.Sin(t * 7.0) * 5.0;
            dc.DrawEllipse(ShadowBrush, null, new Point(144, 168), 58, 8.5);
            dc.DrawEllipse(FreezeBrush(Color.FromRgb(0xD9, 0x8A, 0x3C)), null, new Point(58, 153), 18, 7);
            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0x59, 0xA5, 0xFF)), null, new Rect(36, 152, 44, 18), 7, 7);

            DrawPartPivoted(dc, "leg_front", 108, 127, 17, 41, 0.50, 0.18, 6.0, darken: true);
            DrawPartPivoted(dc, "tail", 184, 122, 40, 52, 0.18, 0.88, Math.Sin(t * 5.2) * 14.0);
            DrawTorso(dc, 85, 98, 114, 60, 1.0, 1.0);
            DrawPartPivoted(dc, "leg_hind", 174, 127, 25, 44, 0.50, 0.22, -6.0);
            DrawPartPivoted(dc, "leg_front", 123, 126, 18, 44, 0.50, 0.18, -8.0);
            DrawPartPivoted(dc, "head", 96, 126 + nod * 0.4, 100, 81, 0.52, 0.86, -14.0 + nod);
            DrawPartPivoted(dc, "heart", 142, 42 - ((t * 14.0) % 14.0), 18, 16, 0.5, 0.5, 0);
        }

        private void DrawGroomRig(DrawingContext dc, double t)
        {
            double pawRub = 112.0 + Math.Sin(t * 5.2) * 10.0;
            double headRot = -6.0 + Math.Sin(t * 5.2) * 4.0;
            dc.DrawEllipse(ShadowBrush, null, new Point(132, 170), 74, 9);
            dc.DrawEllipse(FreezeBrush(Color.FromRgb(0xFF, 0xE4, 0xC4)), null, new Point(132, 154), 68, 14);
            DrawPartPivoted(dc, "tail", 180, 134, 38, 50, 0.18, 0.88, 64.0 + Math.Sin(t * 2.0) * 6.0);
            DrawTorso(dc, 86, 98, 112, 58, 1.0, 1.0);
            DrawPartPivoted(dc, "leg_hind", 170, 128, 25, 44, 0.50, 0.22, -6.0);
            DrawPartPivoted(dc, "head_sleep", 110, 108, 100, 81, 0.52, 0.86, headRot);
            DrawPartPivoted(dc, "leg_front", 118, 124, 18, 42, 0.50, 0.18, pawRub);
        }

        // ---------------- 공통 파츠 배치 헬퍼 ----------------

        private static void DrawTorso(DrawingContext dc, double x, double y, double w, double h, double sx, double sy)
        {
            BitmapSource t = GetPart("torso");
            if (t == null) return;
            dc.PushTransform(new ScaleTransform(sx, sy, x + w * 0.5, y + h));
            dc.DrawImage(t, new Rect(x, y, w, h));
            dc.Pop();
        }

        private static void DrawPartPivoted(
            DrawingContext dc,
            string partName,
            double worldPivotX,
            double worldPivotY,
            double drawW,
            double drawH,
            double pivotNormX,
            double pivotNormY,
            double rotDeg,
            bool darken = false)
        {
            BitmapSource bmp = GetPart(partName);
            if (bmp == null) return;

            double px = drawW * pivotNormX;
            double py = drawH * pivotNormY;
            var rect = new Rect(-px, -py, drawW, drawH);

            dc.PushTransform(new TranslateTransform(worldPivotX, worldPivotY));
            if (Math.Abs(rotDeg) > 0.001) dc.PushTransform(new RotateTransform(rotDeg));
            if (darken) dc.PushOpacity(0.84);

            dc.DrawImage(bmp, rect);

            if (darken)
            {
                dc.PushOpacityMask(new ImageBrush(bmp));
                dc.DrawRectangle(DarkLimbTint, null, rect);
                dc.Pop();
                dc.Pop();
            }
            if (Math.Abs(rotDeg) > 0.001) dc.Pop();
            dc.Pop();
        }

        private static void DrawWalkHarness(DrawingContext dc, double tx, double ty)
        {
            Geometry g = Geometry.Parse(string.Format(
                CultureInfo.InvariantCulture,
                "M{0},{1} C{2},{3} {4},{5} {6},{7}",
                tx + 12, ty + 16,
                tx + 20, ty + 38,
                tx + 34, ty + 52,
                tx + 50, ty + 56));
            dc.DrawGeometry(null, HarnessOutlinePen, g);
            dc.DrawGeometry(null, HarnessPen, g);

            double bx = tx + 16;
            double by = ty + 36;
            Pen goldRim = FreezePen(FreezeBrush(Color.FromRgb(0xB8, 0x74, 0x00)), 1.6);
            dc.DrawEllipse(BellGold, goldRim, new Point(bx, by), 5.5, 5.5);
            dc.DrawEllipse(FreezeBrush(Color.FromRgb(0x8C, 0x52, 0x00)), null, new Point(bx, by + 1.5), 1.4, 1.4);
        }

        private static void DrawFloatingZ(DrawingContext dc, double baseX, double baseY, double tSec, double phaseOffset, double fontSize)
        {
            double cycle = (tSec * 0.42 + phaseOffset) % 1.0;
            byte alpha = (byte)Math.Max(30, Math.Min(230, (int)(Math.Sin(cycle * Math.PI) * 230)));
            var b = new SolidColorBrush(Color.FromArgb(alpha, 107, 124, 255));
            b.Freeze();
            var ft = new FormattedText(
                "Z",
                CultureInfo.InvariantCulture,
                FlowDirection.LeftToRight,
                new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.Bold, FontStretches.Normal),
                fontSize,
                b,
                1.0);
            dc.DrawText(ft, new Point(baseX + cycle * 6.0, baseY - cycle * 16.0));
        }

        private static void DrawLeaf(DrawingContext dc, double cx, double cy, double rx, double ry, Brush fill, double deg)
        {
            dc.PushTransform(new TranslateTransform(cx, cy));
            dc.PushTransform(new RotateTransform(deg));
            dc.DrawEllipse(fill, null, new Point(0, 0), rx, ry);
            dc.Pop();
            dc.Pop();
        }

        private static Brush FreezeBrush(Color c)
        {
            var b = new SolidColorBrush(c);
            b.Freeze();
            return b;
        }

        private static Pen FreezePen(Brush b, double thickness)
        {
            var p = new Pen(b, thickness);
            p.StartLineCap = PenLineCap.Round;
            p.EndLineCap = PenLineCap.Round;
            p.LineJoin = PenLineJoin.Round;
            p.Freeze();
            return p;
        }
    }
}
