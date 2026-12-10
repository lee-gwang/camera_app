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
        private static bool _loaded;

        private static readonly Color OutlineColor = Color.FromRgb(0x4A, 0x2C, 0x16);
        private static readonly Brush ShadowBrush = FreezeBrush(Color.FromArgb(40, 25, 31, 40));
        private static readonly Brush HoverGlowBrush = FreezeBrush(Color.FromArgb(24, 0x31, 0x82, 0xF6));
        private static readonly Brush DarkLimbTint = FreezeBrush(Color.FromArgb(52, 0x3B, 0x1E, 0x0A));

        private static readonly Brush CushionFill = FreezeBrush(Color.FromRgb(0xCE, 0xE2, 0xFA));
        private static readonly Brush CushionTopFill = FreezeBrush(Color.FromRgb(0xE8, 0xF2, 0xFE));
        private static readonly Pen BrownOutline22 = FreezePen(FreezeBrush(OutlineColor), 2.2);
        private static readonly Pen BrownOutline18 = FreezePen(FreezeBrush(OutlineColor), 1.8);
        private static readonly Pen CushionCreasePen = FreezePen(FreezeBrush(Color.FromRgb(0x98, 0xBA, 0xE6)), 1.6);

        private static readonly Brush BubbleFill = FreezeBrush(Color.FromArgb(145, 0xD2, 0xEA, 0xFF));
        private static readonly Pen BubbleStroke = FreezePen(FreezeBrush(Color.FromArgb(220, 0xFF, 0xFF, 0xFF)), 1.2);
        private static readonly Brush WhiteBrush = FreezeBrush(Colors.White);

        private static readonly Brush HarnessFill = FreezeBrush(Color.FromRgb(0x9A, 0xD6, 0xBE));
        private static readonly Pen HarnessPen = FreezePen(HarnessFill, 4.8);
        private static readonly Pen HarnessOutlinePen = FreezePen(FreezeBrush(OutlineColor), 7.4);
        private static readonly Brush BellGold = FreezeBrush(Color.FromRgb(0xFF, 0xD1, 0x54));
        private static readonly Brush Leaf1 = FreezeBrush(Color.FromRgb(0x2E, 0xB8, 0x75));
        private static readonly Brush Leaf2 = FreezeBrush(Color.FromRgb(0x5C, 0xD6, 0x99));

        private static readonly Brush ConeBackFill = FreezeBrush(Color.FromArgb(120, 0xBA, 0xDC, 0xFF));
        private static readonly Brush ConeFrontFill = FreezeBrush(Color.FromArgb(170, 0xD6, 0xEB, 0xFF));
        private static readonly Pen ConeRimPen = FreezePen(FreezeBrush(Color.FromRgb(0x5A, 0x9E, 0xDB)), 1.9);
        private static readonly Brush BandageFill = FreezeBrush(Color.FromRgb(0xFF, 0xFA, 0xF2));
        private static readonly Brush BandageRed = FreezeBrush(Color.FromRgb(0xF0, 0x44, 0x52));

        private static void EnsureLoaded()
        {
            if (_loaded) return;
            _loaded = true;
            string[] names = new string[]
            {
                "head", "head_sleep", "torso", "tail", "leg_front", "leg_hind",
                "wand", "ball", "butterfly", "medkit", "heart"
            };
            foreach (string n in names) LoadPart(n);
        }

        private static void LoadPart(string name)
        {
            try
            {
                Assembly asm = Assembly.GetExecutingAssembly();
                string res = "CatCamDesktop.parts." + name + ".png";
                using (Stream s = asm.GetManifestResourceStream(res))
                {
                    if (s != null) { Parts[name] = DecodeFrozen(s); return; }
                }

                string exeDir = Path.GetDirectoryName(asm.Location) ?? AppDomain.CurrentDomain.BaseDirectory;
                string disk = Path.Combine(Path.Combine(exeDir, "parts"), name + ".png");
                if (File.Exists(disk))
                {
                    using (var fs = File.OpenRead(disk)) { Parts[name] = DecodeFrozen(fs); }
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
            return Parts.TryGetValue(name, out b) ? b : null;
        }

        public void Draw(DrawingContext dc, double width, double height, CatAnimMode mode, double tSec, bool hovered)
        {
            if (width <= 0 || height <= 0) return;
            EnsureLoaded();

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
            double tailRot = Math.Sin(t * 4.4) * 13.0;
            double wandRot = -6.0 + Math.Sin(t * 2.8) * 10.0;
            double armRaise = Math.Max(0, Math.Sin(t * 5.0));
            double armRot = armRaise * 48.0; // 앞발을 위로 들어 공 톡 건드림
            double bodyBob = -Math.Abs(Math.Sin(t * 2.5)) * 2.2;
            double headRot = Math.Sin(t * 2.5) * 4.0 - armRaise * 3.5;
            double ballSlide = Math.Sin(t * 2.5) * 8.0;
            double ballSpin = Math.Sin(t * 2.5) * -35.0;

            // 바닥 그림자
            dc.DrawEllipse(ShadowBrush, null, new Point(142, 169), 54, 8.5);
            dc.DrawEllipse(ShadowBrush, null, new Point(62 + ballSlide, 170), 20, 5.5);

            // 왼쪽 위 낚싯대 장난감 (손잡이가 아래왼쪽, 깃털이 위쪽에서 살랑)
            DrawPartPivoted(dc, "wand", 20, 82, 64, 68, 0.14, 0.88, wandRot);

            // 뒤쪽 왼앞발 (살짝 어둡게 지탱)
            DrawPartPivoted(dc, "leg_front", 112, 127 + bodyBob, 21, 42, 0.48, 0.18, 6.0, darken: true);

            // 뒤쪽 꼬리 (몸통 엉덩이 안쪽 깊숙이 연결)
            DrawPartPivoted(dc, "tail", 174, 126 + bodyBob, 48, 55, 0.16, 0.86, tailRot);

            // 몸통 (호흡)
            DrawTorso(dc, 90, 92 + bodyBob, 102, 69, 1.0, 1.0);

            // 오른쪽 뒷다리 (앉은 자세)
            DrawPartPivoted(dc, "leg_hind", 168, 130 + bodyBob, 26, 44, 0.50, 0.22, -6.0);

            // 머리 (목을 살짝 깊게 내려서 절단면 완전히 덮음)
            DrawPartPivoted(dc, "head", 112, 104 + bodyBob, 102, 84, 0.54, 0.84, headRot);

            // 오른쪽 앞발 (털실 공 톡톡 치기!)
            DrawPartPivoted(dc, "leg_front", 125, 127 + bodyBob, 22, 44, 0.48, 0.18, armRot);

            // 앞발 앞 굴러가는 파란 털실 공
            DrawPartPivoted(dc, "ball", 62 + ballSlide, 155, 42, 30, 0.42, 0.50, ballSpin);
        }

        // ---------------- 2. 자는 치즈 (폭신한 쿠션 + 몸 호흡 + 모은 앞발 + 코방울 + Zzz) ----------------

        private void DrawSleepRig(DrawingContext dc, double t)
        {
            double breath = (Math.Sin(t * 2.0) + 1.0) * 0.5;
            double sx = 1.0 + breath * 0.024;
            double sy = 1.0 - breath * 0.028;
            double headNod = -3.0 + breath * 2.2;
            double tailRot = 68.0 + Math.Sin(t * 1.4) * 4.5;

            // 바닥 그림자 + 폭신한 하늘색 쿠션 (갈색 외곽선으로 파츠와 통일)
            dc.DrawEllipse(ShadowBrush, null, new Point(124, 169), 86, 11);
            dc.DrawEllipse(CushionFill, BrownOutline22, new Point(124, 148), 82, 24);
            dc.DrawEllipse(CushionTopFill, null, new Point(124, 143), 72, 16);
            dc.DrawGeometry(null, CushionCreasePen, Geometry.Parse("M82,150 Q124,162 166,150"));

            // 쿠션 위 꼬리 (몸통 엉덩이 깊숙이 숨기고 쿠션 위로 감싸기)
            DrawPartPivoted(dc, "tail", 166, 138, 46, 52, 0.16, 0.86, tailRot);

            // 숨쉬는 몸통
            DrawTorso(dc, 90, 97, 102, 68, sx, sy);

            // 가슴 안쪽에 쏙 숨긴 앞발 2개 (어깨는 턱/가슴 아래로 숨기고 하얀 앞발만 앞으로 쏙)
            DrawPartPivoted(dc, "leg_front", 122, 145, 20, 38, 0.48, 0.18, 80.0, darken: true);
            DrawPartPivoted(dc, "leg_front", 136, 147, 20, 38, 0.48, 0.18, 84.0);

            // 엎드려 자는 머리 (목을 깊게 덮어 자연스럽게 얹힘)
            double hx = 108;
            double hy = 123 - breath * 1.6;
            DrawPartPivoted(dc, "head_sleep", hx, hy, 102, 84, 0.54, 0.84, headNod);

            // 코 옆 커지는 코방울
            double bubR = 4.2 + breath * 4.2;
            double bx = hx - 22 - breath * 2.0;
            double by = hy - 14 - breath * 1.5;
            dc.DrawEllipse(BubbleFill, BubbleStroke, new Point(bx, by), bubR, bubR);
            dc.DrawEllipse(WhiteBrush, null, new Point(bx - bubR * 0.3, by - bubR * 0.3), 1.4, 1.4);

            // 떠다니는 Zzz
            DrawFloatingZ(dc, 162, 54, t, 0.0, 17);
            DrawFloatingZ(dc, 182, 36, t, 0.5, 13);
        }

        // ---------------- 3. 산책 중인 치즈 (4다리 진짜 교차 보행 + 꼬리 흔들기 + 민트 하네스 + 나비) ----------------

        private void DrawWalkRig(DrawingContext dc, double t)
        {
            double phase = t * 7.2;
            double swing = Math.Sin(phase) * 24.0;
            double bob = -Math.Abs(Math.Sin(phase)) * 4.5;
            double tilt = Math.Cos(phase) * 2.2;
            double tailRot = -8.0 + Math.Sin(phase * 0.8) * 11.0;

            dc.DrawEllipse(ShadowBrush, null, new Point(136, 169), 58, 8.5);

            // 바닥 스쳐 지나가는 나뭇잎
            long ms = (long)(t * 1000.0);
            DrawLeaf(dc, 62 + ((ms / 15) % 140), 167, 5.0, 2.2, Leaf1, -15);
            DrawLeaf(dc, 62 + (((ms + 1100) / 15) % 140), 170, 4.2, 2.0, Leaf2, 14);

            // 뒤쪽 다리 2개 (반대 위상 + 살짝 어둡게 깊이감)
            DrawPartPivoted(dc, "leg_front", 104, 128 + bob, 22, 44, 0.48, 0.18, swing, darken: true);
            DrawPartPivoted(dc, "leg_hind", 154, 126 + bob, 25, 44, 0.50, 0.22, -swing, darken: true);

            // 씩씩하게 올라간 꼬리 (몸통 엉덩이 깊숙이)
            DrawPartPivoted(dc, "tail", 174, 117 + bob, 48, 54, 0.16, 0.86, tailRot);

            // 걷는 몸통 + 민트 하네스·금방울
            dc.PushTransform(new RotateTransform(tilt, 140, 126 + bob));
            DrawTorso(dc, 90, 88 + bob, 102, 68, 1.0, 1.0);
            DrawWalkHarness(dc, 90, 88 + bob);
            dc.Pop();

            // 앞쪽 다리 2개 (앞발 ↔ 뒷발 자연스럽게 교차 스윙!)
            DrawPartPivoted(dc, "leg_front", 124, 128 + bob, 22, 44, 0.48, 0.18, -swing);
            DrawPartPivoted(dc, "leg_hind", 168, 128 + bob, 26, 44, 0.50, 0.22, swing);

            // 리드미컬하게 까딱이는 머리 (목 절단면 완전히 덮음)
            DrawPartPivoted(dc, "head", 110, 100 + bob * 0.85, 102, 84, 0.54, 0.84, Math.Sin(phase) * 3.5);

            // 왼쪽 위 날개 팔랑이며 날아다니는 나비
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

        // ---------------- 4. 병원 간 치즈 (머리 따라 기울어지는 넥카라·반창고 + 구급상자 + 하트) ----------------

        private void DrawHospitalRig(DrawingContext dc, double t)
        {
            double breath = (Math.Sin(t * 2.2) + 1.0) * 0.5;
            double headRot = Math.Sin(t * 1.9) * 3.8;
            double tailRot = -10.0 + Math.Sin(t * 2.2) * 5.0;
            double heartScale = 0.90 + 0.14 * Math.Sin(t * 4.5);
            double heartBob = Math.Sin(t * 2.4) * 3.5;

            dc.DrawEllipse(ShadowBrush, null, new Point(142, 168), 54, 8.5);
            dc.DrawEllipse(ShadowBrush, null, new Point(48, 166), 24, 6);

            // 왼쪽 구급상자
            BitmapSource med = GetPart("medkit");
            if (med != null)
            {
                dc.DrawImage(med, new Rect(26, 118, 46, 51));
            }

            // 넥카라 뒤쪽 반투명 원뿔 (머리와 같은 목 피벗/각도로 회전!)
            double headPx = 114;
            double headPy = 107;
            dc.PushTransform(new RotateTransform(headRot, headPx, headPy));
            dc.DrawEllipse(ConeBackFill, ConeRimPen, new Point(headPx - 4, headPy - 36), 54, 42);
            dc.Pop();

            // 뒤쪽 왼앞발 & 꼬리 & 몸통 & 오른앞발/뒷다리
            DrawPartPivoted(dc, "leg_front", 112, 129, 21, 42, 0.48, 0.18, 4.0, darken: true);
            DrawPartPivoted(dc, "tail", 174, 126, 48, 54, 0.16, 0.86, tailRot);
            DrawTorso(dc, 92, 94, 100, 68, 1.0 + breath * 0.012, 1.0 - breath * 0.014);
            DrawPartPivoted(dc, "leg_hind", 168, 130, 26, 44, 0.50, 0.22, -6.0);
            DrawPartPivoted(dc, "leg_front", 128, 129, 22, 43, 0.48, 0.18, -4.0);

            // 머리 + 이마 반창고 + 앞쪽 넥카라 턱 테두리 (모두 함께 움직임!)
            dc.PushTransform(new RotateTransform(headRot, headPx, headPy));
            DrawPartPivoted(dc, "head", headPx, headPy, 102, 84, 0.54, 0.84, 0);

            // 이마 반창고
            dc.PushTransform(new RotateTransform(16, headPx + 14, headPy - 58));
            dc.DrawRoundedRectangle(BandageFill, BrownOutline18, new Rect(headPx + 3, headPy - 64, 22, 10), 4, 4);
            dc.DrawRoundedRectangle(BandageRed, null, new Rect(headPx + 12.5, headPy - 61.5, 3, 5), 1, 1);
            dc.DrawRoundedRectangle(BandageRed, null, new Rect(headPx + 11.5, headPy - 60.5, 5, 3), 1, 1);
            dc.Pop();

            // 앞쪽 반투명 넥카라 턱 테두리
            Geometry frontCollar = Geometry.Parse(string.Format(
                CultureInfo.InvariantCulture,
                "M{0},{1} C{2},{3} {4},{5} {6},{7} L{8},{9} C{10},{11} {12},{13} {14},{15} Z",
                headPx - 52, headPy - 22,
                headPx - 36, headPy + 12,
                headPx + 28, headPy + 12,
                headPx + 44, headPy - 22,
                headPx + 31, headPy - 14,
                headPx + 18, headPy + 2,
                headPx - 26, headPy + 2,
                headPx - 39, headPy - 14));
            dc.DrawGeometry(ConeFrontFill, ConeRimPen, frontCollar);
            dc.Pop();

            // 오른쪽 위 두근두근 하트
            DrawPartPivoted(dc, "heart", 184, 42 + heartBob, 24 * heartScale, 22 * heartScale, 0.5, 0.5, 0);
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
            dc.DrawEllipse(BellGold, BrownOutline18, new Point(bx, by), 5.5, 5.5);
            dc.DrawEllipse(FreezeBrush(OutlineColor), null, new Point(bx, by + 1.5), 1.4, 1.4);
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
