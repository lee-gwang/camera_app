using System;
using System.Collections.Generic;
using System.Globalization;
using System.Windows;
using System.Windows.Media;

namespace CatCamDesktop
{
    /// <summary>
    /// 갤럭시 안드로이드·iOS(cat_scene.dart / CatSceneRenderer.kt)와 1:1 동일한
    /// 216x136 좌표계·SVG 패스·키프레임으로 치즈 고양이 4종을 그리는 WPF 렌더러.
    /// </summary>
    public class ClassicCatRenderer
    {
        public const double OverlayW = 216.0;
        public const double OverlayH = 136.0;

        private static readonly Brush FurBrush = FreezeBrush(Color.FromRgb(0xFF, 0xA9, 0x40));
        private static readonly Brush FurDarkBrush = FreezeBrush(Color.FromRgb(0xDF, 0x7E, 0x1B));
        private static readonly Brush CreamBrush = FreezeBrush(Color.FromRgb(0xFF, 0xF5, 0xE6));
        private static readonly Brush PinkBrush = FreezeBrush(Color.FromRgb(0xFF, 0x95, 0xA8));
        private static readonly Brush NoseBrush = FreezeBrush(Color.FromRgb(0xFF, 0x7A, 0x90));
        private static readonly Brush CheekBrush = FreezeBrush(Color.FromArgb(140, 0xFF, 0x9F, 0xB2));
        private static readonly Brush InkBrush = FreezeBrush(Color.FromRgb(0x15, 0x1B, 0x24));
        private static readonly Brush WhiteBrush = FreezeBrush(Colors.White);

        private static readonly Brush ToyBrush = FreezeBrush(Color.FromRgb(0x59, 0xA5, 0xFF));
        private static readonly Brush Toy2Brush = FreezeBrush(Color.FromRgb(0x31, 0x82, 0xF6));
        private static readonly Brush FeatherPinkBrush = FreezeBrush(Color.FromRgb(0xFF, 0x7E, 0x95));
        private static readonly Brush FeatherGoldBrush = FreezeBrush(Color.FromRgb(0xFF, 0xC2, 0x47));
        private static readonly Brush WandStickBrush = FreezeBrush(Color.FromRgb(0x8B, 0x95, 0xA1));
        private static readonly Brush WandCordBrush = FreezeBrush(Color.FromArgb(210, 0xB4, 0xBE, 0xCD));

        private static readonly Brush CushionRimBrush = FreezeBrush(Color.FromRgb(0xCF, 0xD9, 0xE6));
        private static readonly Brush CushionTopBrush = FreezeBrush(Color.FromRgb(0xEB, 0xF1, 0xF8));
        private static readonly Brush BubbleFillBrush = FreezeBrush(Color.FromArgb(135, 0xD2, 0xEA, 0xFF));
        private static readonly Brush BubbleRimBrush = FreezeBrush(Color.FromArgb(210, 0xFF, 0xFF, 0xFF));

        private static readonly Brush Leaf1Brush = FreezeBrush(Color.FromRgb(0x2E, 0xB8, 0x75));
        private static readonly Brush Leaf2Brush = FreezeBrush(Color.FromRgb(0x5C, 0xD6, 0x99));
        private static readonly Brush BellGoldBrush = FreezeBrush(Color.FromRgb(0xFF, 0xC2, 0x33));
        private static readonly Brush BellHoleBrush = FreezeBrush(Color.FromRgb(0xB8, 0x74, 0x00));
        private static readonly Brush WingTopBrush = FreezeBrush(Color.FromRgb(0xFF, 0xC8, 0x3D));

        private static readonly Brush MedHandleBrush = FreezeBrush(Color.FromRgb(0xD0, 0xD8, 0xE4));
        private static readonly Brush MedBodyBrush = FreezeBrush(Color.FromRgb(0xF2, 0xF5, 0xFA));
        private static readonly Brush MedShadeBrush = FreezeBrush(Color.FromRgb(0xDC, 0xE3, 0xEE));
        private static readonly Brush RedBrush = FreezeBrush(Color.FromRgb(0xF0, 0x44, 0x52));
        private static readonly Brush BandageBrush = FreezeBrush(Color.FromRgb(0xFF, 0xFA, 0xF5));

        private static readonly Brush ConeBackFill = FreezeBrush(Color.FromArgb(115, 0xC4, 0xE0, 0xFF));
        private static readonly Brush ConeFrontFill = FreezeBrush(Color.FromArgb(165, 0xE1, 0xF0, 0xFF));
        private static readonly Brush HoverGlowBrush = FreezeBrush(Color.FromArgb(24, 0x31, 0x82, 0xF6));

        private static readonly Brush ShadowPlay = FreezeBrush(Color.FromArgb(42, 25, 31, 40));
        private static readonly Brush ShadowSleep = FreezeBrush(Color.FromArgb(45, 20, 26, 36));
        private static readonly Brush ShadowWalk = FreezeBrush(Color.FromArgb(40, 25, 31, 40));

        private static readonly Pen FurDarkStroke3 = FreezePen(FurDarkBrush, 3.0);
        private static readonly Pen InkStroke22 = FreezePen(InkBrush, 2.2);
        private static readonly Pen InkStroke14 = FreezePen(InkBrush, 1.4);
        private static readonly Pen WhiskerPlayWalkPen = FreezePen(FreezeBrush(Color.FromArgb(220, 120, 130, 145)), 1.1);
        private static readonly Pen WhiskerSleepPen = FreezePen(FreezeBrush(Color.FromArgb(200, 140, 150, 165)), 1.1);
        private static readonly Pen WhiskerHospitalPen = FreezePen(FreezeBrush(Color.FromArgb(200, 135, 148, 165)), 1.1);
        private static readonly Pen WandStickPen = FreezePen(WandStickBrush, 3.2);
        private static readonly Pen WandCordPen = FreezePen(WandCordBrush, 1.3);
        private static readonly Pen BallThreadPen = FreezePen(FreezeBrush(Color.FromRgb(0x25, 0x63, 0xEB)), 1.4);
        private static readonly Pen BubbleStrokePen = FreezePen(BubbleRimBrush, 1.1);
        private static readonly Pen HarnessPen = FreezePen(Leaf1Brush, 3.6);
        private static readonly Pen ConeBackPen = FreezePen(FreezeBrush(Color.FromArgb(190, 106, 174, 255)), 1.8);
        private static readonly Pen ConeFrontPen = FreezePen(FreezeBrush(Color.FromArgb(210, 96, 168, 255)), 1.6);

        private static readonly Dictionary<string, Geometry> GeoCache = new Dictionary<string, Geometry>();

        public void Draw(DrawingContext dc, double width, double height, CatAnimMode mode, double tSec, bool hovered)
        {
            if (width <= 0 || height <= 0) return;
            long ms = (long)(tSec * 1000.0);
            double s = Math.Min(width / OverlayW, height / OverlayH);

            dc.PushTransform(new TranslateTransform((width - OverlayW * s) / 2.0, (height - OverlayH * s) / 2.0));
            dc.PushTransform(new ScaleTransform(s, s));

            if (hovered)
            {
                dc.DrawRoundedRectangle(HoverGlowBrush, null, new Rect(6, 4, OverlayW - 12, OverlayH - 8), 22, 22);
            }

            // Flutter characterOnly와 동일한 기준 오프셋
            dc.PushTransform(new TranslateTransform(-48, -20));

            switch (mode)
            {
                case CatAnimMode.Sleep:
                    DrawSleepCat(dc, ms);
                    break;
                case CatAnimMode.Walk:
                    DrawWalkCat(dc, ms);
                    break;
                case CatAnimMode.Hospital:
                    DrawHospitalCat(dc, ms);
                    break;
                case CatAnimMode.Play:
                default:
                    DrawPlayCat(dc, ms);
                    break;
            }

            dc.Pop(); // translate(-48, -20)
            dc.Pop(); // scale(s, s)
            dc.Pop(); // center translate
        }

        // ---------------- 1. 놀고 있는 치즈 ----------------

        private void DrawPlayCat(DrawingContext dc, long ms)
        {
            double tail = PingPong(ms, 1600, -8, 14);
            double wand = PingPong(ms, 2400, -9, 13);
            double pupilX = PingPong(ms, 2400, -1.8, 1.2);
            double pupilY = PingPong(ms, 2400, -1, -2);
            double ballX = PingPong(ms, 2400, 72, 98);
            double ballSpin = PingPong(ms, 2400, -210, 0);
            double paw = Keyframes(ms, 2400, new int[] { 0, 720, 1080, 1320, 1560, 1920, 2400 }, new double[] { 0, 0, -62, -48, -70, 0, 0 });
            double head = Keyframes(ms, 2400, new int[] { 0, 1080, 1560, 2400 }, new double[] { 0, -7, -7, 0 });
            double wiggle = Keyframes(ms, 2400, new int[] { 0, 720, 960, 1680, 2400 }, new double[] { 0, 0, -3, -3, 0 });

            // 그림자
            DrawOvalLtrb(dc, ShadowPlay, 108, 140, 228, 151);
            DrawOvalLtrb(dc, ShadowPlay, ballX - 9, 143, ballX + 9, 149);

            // 낚싯대 장난감
            dc.PushTransform(new RotateTransform(wand, 62, 30));
            StrokePath(dc, "M56,28 L68,38", WandStickPen);
            dc.DrawEllipse(Toy2Brush, null, new Point(56, 28), 2.8, 2.8);
            dc.DrawLine(WandCordPen, new Point(68, 38), new Point(72, 58));
            dc.PushTransform(new TranslateTransform(72, 62));
            DrawRotatedOval(dc, -5, 6, 4, 10.5, FeatherPinkBrush, 20);
            DrawRotatedOval(dc, 5, 6, 4, 10.5, ToyBrush, -20);
            DrawRotatedOval(dc, 0, 7.5, 3.5, 11.5, FeatherGoldBrush, 0);
            dc.DrawEllipse(FeatherGoldBrush, null, new Point(0, -1), 3.8, 3.8);
            dc.Pop();
            dc.Pop();

            // 꼬리
            dc.PushTransform(new RotateTransform(tail, 208, 128));
            FillPath(dc, "M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z", FurBrush);
            dc.Pop();

            // 몸통·엉덩이
            dc.PushTransform(new TranslateTransform(0, wiggle));
            DrawOvalLtrb(dc, FurBrush, 128, 94, 216, 146);
            StrokePath(dc, "M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0", FurDarkStroke3);
            DrawOvalLtrb(dc, FurBrush, 182, 134, 210, 146);
            DrawOvalLtrb(dc, CreamBrush, 137, 134, 159, 146);
            dc.Pop();

            // 앞발 휘두르기
            dc.PushTransform(new RotateTransform(paw, 128, 112));
            dc.DrawRoundedRectangle(FurBrush, null, new Rect(120, 108, 15, 34), 7.5, 7.5);
            DrawOvalLtrb(dc, CreamBrush, 118.5, 134, 136.5, 146);
            dc.Pop();

            // 머리
            DrawCatHead(dc, 122, 100, head, pupilX, pupilY, false, WhiskerPlayWalkPen, false);

            // 앞발 바로 앞 파란 털실 공
            dc.PushTransform(new TranslateTransform(ballX, 145));
            dc.PushTransform(new RotateTransform(ballSpin, 0, -9));
            dc.DrawEllipse(ToyBrush, null, new Point(0, -9), 9, 9);
            StrokePath(dc, "M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1", BallThreadPen);
            dc.Pop();
            dc.Pop();
        }

        // ---------------- 2. 자는 치즈 ----------------

        private void DrawSleepCat(DrawingContext dc, long ms)
        {
            double breath = PingPong(ms, 3200, 0, 1);
            double tail = PingPong(ms, 3800, -24, -15);
            double zFloat = (ms % 2800) / 2800.0;

            DrawOvalLtrb(dc, ShadowSleep, 80, 137, 244, 152);
            DrawOvalLtrb(dc, CushionRimBrush, 84, 128, 240, 150);
            DrawOvalLtrb(dc, CushionTopBrush, 91, 126, 233, 145);

            dc.PushTransform(new RotateTransform(tail, 206, 132));
            FillPath(dc, "M204,132 C232,130 240,108 228,94 C224,89 218,93 221,98 C227,108 221,121 202,124 Z", FurBrush);
            dc.Pop();

            DrawOvalLtrb(dc, FurBrush, 124, 98 - breath * 2.8, 218, 143);
            string stripePath = string.Format(
                CultureInfo.InvariantCulture,
                "M150,{0:F2} q8,-5 16,0 M170,{1:F2} q8,-5 16,0 M190,{2:F2} q6,-4 12,0",
                107 - breath * 2.0,
                104 - breath * 2.4,
                108 - breath * 2.0);
            StrokeDynamicPath(dc, stripePath, FurDarkStroke3);

            DrawOvalLtrb(dc, CreamBrush, 108, 131, 130, 142);
            DrawOvalLtrb(dc, CreamBrush, 132, 132, 152, 142);

            dc.PushTransform(new TranslateTransform(4, 10 - breath * 1.0));
            DrawCatHead(dc, 122, 100, -7, 0, 0, true, WhiskerSleepPen, false);

            double bubbleR = 2.4 + breath * 3.6;
            double bx = 104.0 - breath * 2.0;
            double by = 99.0 - breath * 1.5;
            dc.DrawEllipse(BubbleFillBrush, BubbleStrokePen, new Point(bx, by), bubbleR, bubbleR);
            dc.DrawEllipse(WhiteBrush, null, new Point(bx - bubbleR * 0.32, by - bubbleR * 0.32), 1.1, 1.1);
            dc.Pop();

            double z1Y = 58 - zFloat * 14;
            byte z1Alpha = (byte)ClampInt((int)Math.Round((1 - Math.Abs(zFloat * 2 - 1)) * 230), 40, 230);
            var z1Pen = new Pen(new SolidColorBrush(Color.FromArgb(z1Alpha, 107, 124, 255)), 2.3);
            z1Pen.StartLineCap = PenLineCap.Round;
            z1Pen.EndLineCap = PenLineCap.Round;
            StrokeDynamicPath(dc, string.Format(CultureInfo.InvariantCulture, "M158,{0:F2} h9 l-9,9 h9", z1Y), z1Pen);

            double z2Phase = ((ms + 1400) % 2800) / 2800.0;
            double z2Y = 46 - z2Phase * 12;
            byte z2Alpha = (byte)ClampInt((int)Math.Round((1 - Math.Abs(z2Phase * 2 - 1)) * 210), 30, 210);
            var z2Pen = new Pen(new SolidColorBrush(Color.FromArgb(z2Alpha, 120, 165, 255)), 1.9);
            z2Pen.StartLineCap = PenLineCap.Round;
            z2Pen.EndLineCap = PenLineCap.Round;
            StrokeDynamicPath(dc, string.Format(CultureInfo.InvariantCulture, "M174,{0:F2} h6.5 l-6.5,6.5 h6.5", z2Y), z2Pen);
        }

        // ---------------- 3. 산책 중인 치즈 ----------------

        private void DrawWalkCat(DrawingContext dc, long ms)
        {
            double phase = ((ms % 860) / 860.0) * 2 * Math.PI;
            double swing = Math.Sin(phase) * 21.0;
            double bob = -Math.Abs(Math.Sin(phase)) * 4.0;
            double tail = PingPong(ms, 860, 6, 18);

            DrawOvalLtrb(dc, ShadowWalk, 110, 142, 222, 150);

            double leaf1X = 92.0 + ((ms / 18) % 145);
            double leaf2X = 92.0 + (((ms + 1300) / 18) % 145);
            DrawOvalAt(dc, leaf1X, 145, 4.5, 2.2, Leaf1Brush, -15);
            DrawOvalAt(dc, leaf2X, 147, 3.8, 1.9, Leaf2Brush, 12);

            DrawWalkLeg(dc, 140, 122 + bob, swing, true);
            DrawWalkLeg(dc, 186, 122 + bob, -swing, true);

            dc.PushTransform(new TranslateTransform(0, bob));
            dc.PushTransform(new RotateTransform(tail, 204, 112));
            FillPath(dc, "M202,114 C224,104 236,74 226,55 C222,49 215,53 218,60 C224,74 216,96 200,104 Z", FurBrush);
            dc.Pop();
            dc.Pop();

            dc.PushTransform(new TranslateTransform(0, bob));
            DrawOvalLtrb(dc, FurBrush, 126, 92, 212, 136);
            StrokePath(dc, "M150,100 q8,-5 16,0 M170,97 q8,-5 16,0 M190,101 q6,-4 12,0", FurDarkStroke3);
            StrokePath(dc, "M134,98 C132,114 136,126 146,132 M148,94 C150,112 148,124 144,132", HarnessPen);
            dc.DrawEllipse(BellGoldBrush, null, new Point(131, 118), 3.6, 3.6);
            dc.DrawEllipse(BellHoleBrush, null, new Point(131, 118.5), 1.1, 1.1);
            dc.Pop();

            DrawWalkLeg(dc, 128, 122 + bob, -swing, false);
            DrawWalkLeg(dc, 196, 122 + bob, swing, false);

            dc.PushTransform(new TranslateTransform(0, bob * 0.85));
            DrawCatHead(dc, 122, 98, 3, -1.6, -1.2, false, WhiskerPlayWalkPen, false);
            dc.Pop();

            double bx = 68 + Math.Sin(ms / 360.0) * 5.0;
            double by = 62 + Math.Cos(ms / 280.0) * 6.0;
            double flap = 0.42 + PingPong(ms, 240, 0, 0.58);
            dc.PushTransform(new TranslateTransform(bx, by));
            dc.PushTransform(new ScaleTransform(flap, 1));
            DrawOvalLtrb(dc, WingTopBrush, -8, -7, 0, 2);
            DrawOvalLtrb(dc, WingTopBrush, 0, -7, 8, 2);
            DrawOvalLtrb(dc, FeatherPinkBrush, -6, 0, 0, 6.5);
            DrawOvalLtrb(dc, FeatherPinkBrush, 0, 0, 6, 6.5);
            dc.Pop();
            dc.Pop();
        }

        private void DrawWalkLeg(DrawingContext dc, double x, double y, double angle, bool dark)
        {
            dc.PushTransform(new RotateTransform(angle, x + 5.5, y));
            dc.DrawRoundedRectangle(dark ? FurDarkBrush : FurBrush, null, new Rect(x, y, 11, 23), 5.5, 5.5);
            DrawOvalLtrb(dc, CreamBrush, x - 1, y + 18, x + 12, y + 25);
            dc.Pop();
        }

        // ---------------- 4. 병원 간 치즈 ----------------

        private void DrawHospitalCat(DrawingContext dc, long ms)
        {
            double tail = PingPong(ms, 2600, -12, 2);
            double head = PingPong(ms, 3000, -2.5, 3.5);
            double pupilX = PingPong(ms, 3000, -1.8, 1.5);
            long blinkCycle = ms % 2800;
            bool blink = blinkCycle >= 2620 && blinkCycle <= 2780;
            double heartPulse = PingPong(ms, 1200, 0.9, 1.14);
            double heartBob = PingPong(ms, 1800, -3, 3);

            DrawOvalLtrb(dc, ShadowPlay, 118, 141, 218, 150);
            DrawOvalLtrb(dc, ShadowPlay, 58, 142, 92, 149);

            // 구급상자
            dc.DrawRoundedRectangle(MedHandleBrush, null, new Rect(69, 112, 12, 8), 3, 3);
            dc.DrawRoundedRectangle(MedBodyBrush, null, new Rect(59, 117, 32, 27), 6, 6);
            dc.DrawRoundedRectangle(MedShadeBrush, null, new Rect(59, 136, 32, 8), 5, 5);
            dc.DrawRoundedRectangle(RedBrush, null, new Rect(73, 123.5, 4, 13), 1.5, 1.5);
            dc.DrawRoundedRectangle(RedBrush, null, new Rect(68.5, 128, 13, 4), 1.5, 1.5);

            dc.PushTransform(new RotateTransform(tail, 198, 134));
            FillPath(dc, "M196,134 C222,132 228,112 218,98 C214,93 208,97 211,102 C217,112 211,124 194,126 Z", FurBrush);
            dc.Pop();

            DrawOvalLtrb(dc, FurBrush, 126, 98, 202, 146);
            DrawOvalLtrb(dc, CreamBrush, 140, 108, 174, 142);
            DrawOvalLtrb(dc, CreamBrush, 124, 135, 143, 146);
            DrawOvalLtrb(dc, CreamBrush, 146, 135, 165, 146);

            // 넥카라 뒤쪽 반투명 원뿔
            dc.PushTransform(new RotateTransform(head, 126, 98));
            DrawOvalLtrb(dc, ConeBackFill, 82, 54, 170, 122, ConeBackPen);
            dc.Pop();

            DrawCatHead(dc, 126, 98, head, pupilX, -0.8, blink, WhiskerHospitalPen, true);

            // 넥카라 앞쪽 턱 감싸는 반투명 테
            dc.PushTransform(new RotateTransform(head, 126, 98));
            FillPath(dc, "M90,98 C100,122 150,122 160,98 L149,104 C139,116 111,116 101,104 Z", ConeFrontFill);
            StrokePath(dc, "M90,98 C100,122 150,122 160,98", ConeFrontPen);
            dc.Pop();

            // 회복 하트
            dc.PushTransform(new TranslateTransform(172, 52 + heartBob));
            dc.PushTransform(new ScaleTransform(heartPulse, heartPulse));
            FillPath(dc, "M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z", RedBrush);
            dc.Pop();
            dc.Pop();
        }

        // ---------------- 공통 고양이 얼굴 (안드로이드·iOS 1:1) ----------------

        private void DrawCatHead(
            DrawingContext dc,
            double pivotX,
            double pivotY,
            double rot,
            double pupilX,
            double pupilY,
            bool closedEyes,
            Pen whiskerPen,
            bool hasBandage)
        {
            dc.PushTransform(new RotateTransform(rot, pivotX, pivotY));

            FillPath(dc, "M100,78 L104,52 L120,70 Z", FurBrush);
            FillPath(dc, "M104,72 L106,59 L114,68 Z", PinkBrush);
            FillPath(dc, "M134,70 L148,52 L148,78 Z", FurBrush);
            FillPath(dc, "M138,68 L146,59 L145,72 Z", PinkBrush);

            DrawOvalLtrb(dc, FurBrush, 94, 65, 154, 115);
            StrokePath(dc, "M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10", FurDarkStroke3);

            if (hasBandage)
            {
                dc.PushTransform(new RotateTransform(14, 139, 73));
                dc.DrawRoundedRectangle(BandageBrush, null, new Rect(132, 70, 14, 6), 3, 3);
                dc.DrawEllipse(RedBrush, null, new Point(139, 73), 1.4, 1.4);
                dc.Pop();
            }

            DrawOvalLtrb(dc, CreamBrush, 111, 92, 137, 110);

            if (closedEyes)
            {
                StrokePath(dc, "M106,88 q6,5 12,0 M130,88 q6,5 12,0", InkStroke22);
            }
            else
            {
                DrawOvalLtrb(dc, InkBrush, 106, 81, 118, 95);
                DrawOvalLtrb(dc, InkBrush, 130, 81, 142, 95);
                dc.DrawEllipse(WhiteBrush, null, new Point(110 + pupilX, 85 + pupilY), 2.2, 2.2);
                dc.DrawEllipse(WhiteBrush, null, new Point(134 + pupilX, 85 + pupilY), 2.2, 2.2);
            }

            FillPath(dc, "M121,97 h6 l-3,3 z", NoseBrush);
            StrokePath(dc, "M124,100 q-3,5 -7,3 M124,100 q3,5 7,3", InkStroke14);

            DrawOvalLtrb(dc, CheekBrush, 98, 95, 108, 101);
            DrawOvalLtrb(dc, CheekBrush, 140, 95, 150, 101);

            StrokePath(dc, "M96,96 h-11 M96,100 l-10,3 M152,96 h11 M152,100 l10,3", whiskerPen);

            dc.Pop();
        }

        // ---------------- 수학·도형 헬퍼 ----------------

        private static Geometry GetCachedGeo(string d)
        {
            Geometry g;
            if (!GeoCache.TryGetValue(d, out g))
            {
                g = Geometry.Parse(d);
                if (g.CanFreeze) g.Freeze();
                GeoCache[d] = g;
            }
            return g;
        }

        private static void FillPath(DrawingContext dc, string d, Brush fill)
        {
            dc.DrawGeometry(fill, null, GetCachedGeo(d));
        }

        private static void StrokePath(DrawingContext dc, string d, Pen pen)
        {
            dc.DrawGeometry(null, pen, GetCachedGeo(d));
        }

        private static void StrokeDynamicPath(DrawingContext dc, string d, Pen pen)
        {
            Geometry g = Geometry.Parse(d);
            dc.DrawGeometry(null, pen, g);
        }

        private static void DrawOvalLtrb(DrawingContext dc, Brush fill, double l, double t, double r, double b, Pen pen = null)
        {
            double cx = (l + r) * 0.5;
            double cy = (t + b) * 0.5;
            double rx = (r - l) * 0.5;
            double ry = (b - t) * 0.5;
            dc.DrawEllipse(fill, pen, new Point(cx, cy), rx, ry);
        }

        private static void DrawRotatedOval(DrawingContext dc, double cx, double cy, double rx, double ry, Brush fill, double rotDeg)
        {
            if (Math.Abs(rotDeg) > 0.001)
            {
                dc.PushTransform(new RotateTransform(rotDeg));
                dc.DrawEllipse(fill, null, new Point(cx, cy), rx, ry);
                dc.Pop();
            }
            else
            {
                dc.DrawEllipse(fill, null, new Point(cx, cy), rx, ry);
            }
        }

        private static void DrawOvalAt(DrawingContext dc, double cx, double cy, double rx, double ry, Brush fill, double rotDeg)
        {
            dc.PushTransform(new TranslateTransform(cx, cy));
            if (Math.Abs(rotDeg) > 0.001) dc.PushTransform(new RotateTransform(rotDeg));
            dc.DrawEllipse(fill, null, new Point(0, 0), rx, ry);
            if (Math.Abs(rotDeg) > 0.001) dc.Pop();
            dc.Pop();
        }

        private static double PingPong(long ms, int period, double from, double to)
        {
            double half = period / 2.0;
            long cycle = ms % period;
            double frac = cycle < half ? cycle / half : (period - cycle) / half;
            return from + (to - from) * Smooth(frac);
        }

        private static double Keyframes(long ms, int period, int[] times, double[] values)
        {
            long t = ms % period;
            for (int i = 0; i < times.Length - 1; i++)
            {
                int t0 = times[i];
                int t1 = times[i + 1];
                if (t >= t0 && t <= t1)
                {
                    double frac = t1 == t0 ? 0.0 : (double)(t - t0) / (t1 - t0);
                    return values[i] + (values[i + 1] - values[i]) * Smooth(frac);
                }
            }
            return values[values.Length - 1];
        }

        private static double Smooth(double x)
        {
            double c = x < 0.0 ? 0.0 : (x > 1.0 ? 1.0 : x);
            return c * c * (3.0 - 2.0 * c);
        }

        private static int ClampInt(int v, int min, int max)
        {
            return v < min ? min : (v > max ? max : v);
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

