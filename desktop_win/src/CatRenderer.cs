using System;
using System.Globalization;
using System.Windows;
using System.Windows.Media;

namespace CatCamDesktop
{
    /// <summary>
    /// 토스 스타일 치즈 고양이 4종(놀고 있음 / 자는 중 / 산책 / 병원)을
    /// 배경 없이 투명 바탕화면 위에서 60fps 벡터로 그리는 렌더러.
    /// </summary>
    public class CatRenderer
    {
        private static readonly Brush FurBrush = Freeze(Color.FromRgb(0xFF, 0xA9, 0x40));
        private static readonly Brush FurDarkBrush = Freeze(Color.FromRgb(0xDF, 0x7E, 0x1B));
        private static readonly Brush CreamBrush = Freeze(Color.FromRgb(0xFF, 0xF5, 0xE6));
        private static readonly Brush PinkBrush = Freeze(Color.FromRgb(0xFF, 0x95, 0xA8));
        private static readonly Brush CheekBrush = Freeze(Color.FromArgb(145, 0xFF, 0x95, 0xA8));
        private static readonly Brush EyeBrush = Freeze(Color.FromRgb(0x15, 0x1B, 0x24));
        private static readonly Brush WhiteBrush = Freeze(Colors.White);
        private static readonly Brush ShadowBrush = Freeze(Color.FromArgb(42, 0x19, 0x1F, 0x28));

        private static readonly Brush BallBrush = Freeze(Color.FromRgb(0x59, 0xA5, 0xFF));
        private static readonly Brush BallLightBrush = Freeze(Color.FromRgb(0x99, 0xCA, 0xFF));
        private static readonly Brush ToyStickBrush = Freeze(Color.FromRgb(0x31, 0x82, 0xF6));
        private static readonly Brush FeatherBrush = Freeze(Color.FromRgb(0xFF, 0x7B, 0x9C));

        private static readonly Brush CushionBrush = Freeze(Color.FromRgb(0xDC, 0xEE, 0xFF));
        private static readonly Brush CushionRimBrush = Freeze(Color.FromRgb(0xB8, 0xDA, 0xFF));
        private static readonly Brush BubbleBrush = Freeze(Color.FromArgb(175, 0xE6, 0xF4, 0xFF));
        private static readonly Brush BubbleStrokeBrush = Freeze(Color.FromArgb(210, 0x8F, 0xC8, 0xFF));
        private static readonly Brush SleepZBrush = Freeze(Color.FromRgb(0x6B, 0x7C, 0xFF));

        private static readonly Brush HarnessBrush = Freeze(Color.FromRgb(0x2E, 0xB8, 0x75));
        private static readonly Brush ButterflyBrush = Freeze(Color.FromRgb(0x4D, 0xA3, 0xFF));

        private static readonly Brush ConeBrush = Freeze(Color.FromArgb(135, 0xE3, 0xF1, 0xFF));
        private static readonly Brush ConeBorderBrush = Freeze(Color.FromArgb(200, 0x80, 0xB8, 0xF8));
        private static readonly Brush MedRedBrush = Freeze(Color.FromRgb(0xF0, 0x44, 0x52));
        private static readonly Brush BandageBrush = Freeze(Color.FromRgb(0xFF, 0xFB, 0xF2));

        private static readonly Pen FurDarkPen2 = FreezePen(FurDarkBrush, 2.4);
        private static readonly Pen FurDarkPen18 = FreezePen(FurDarkBrush, 1.8);
        private static readonly Pen EyePen22 = FreezePen(EyeBrush, 2.2);
        private static readonly Pen CheekLinePen = FreezePen(Freeze(Color.FromArgb(120, 0xFF, 0x6B, 0x8B)), 1.6);
        private static readonly Pen StickPen = FreezePen(ToyStickBrush, 2.4);
        private static readonly Pen CordPen = FreezePen(Freeze(Color.FromArgb(160, 0x31, 0x82, 0xF6)), 1.4);
        private static readonly Pen ConePen = FreezePen(ConeBorderBrush, 1.8);
        private static readonly Pen HarnessPen = FreezePen(HarnessBrush, 3.2);
        private static readonly Pen BallLinePen = FreezePen(WhiteBrush, 1.4);

        private static Brush Freeze(Color c)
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

        public void Draw(DrawingContext dc, double width, double height, CatAnimMode mode, double tSec, bool hovered)
        {
            double s = Math.Min(width, height) / 180.0;
            dc.PushTransform(new ScaleTransform(s, s));

            if (hovered)
            {
                dc.DrawEllipse(Freeze(Color.FromArgb(22, 0x31, 0x82, 0xF6)), null, new Point(90, 96), 72, 66);
            }

            switch (mode)
            {
                case CatAnimMode.Sleep:
                    DrawSleep(dc, tSec);
                    break;
                case CatAnimMode.Walk:
                    DrawWalk(dc, tSec);
                    break;
                case CatAnimMode.Hospital:
                    DrawHospital(dc, tSec);
                    break;
                case CatAnimMode.Play:
                default:
                    DrawPlay(dc, tSec);
                    break;
            }

            dc.Pop();
        }

        private void DrawPlay(DrawingContext dc, double t)
        {
            double breath = Math.Sin(t * 2.6) * 2.0;
            double tailWag = Math.Sin(t * 4.2) * 8.0;
            double pawBat = Math.Max(0, Math.Sin(t * 5.2));
            double ballOffset = Math.Sin(t * 2.6) * 5.0;

            // 바닥 그림자
            dc.DrawEllipse(ShadowBrush, null, new Point(90, 152), 48, 9);

            // 위쪽 깃털 낚싯대 (가볍게 흔들림)
            double wandTipX = 34 + Math.Sin(t * 3.1) * 5.0;
            double wandTipY = 58 + Math.Cos(t * 3.1) * 4.0;
            dc.DrawLine(StickPen, new Point(12, 22), new Point(36, 36));
            dc.DrawLine(CordPen, new Point(36, 36), new Point(wandTipX, wandTipY));
            dc.PushTransform(new RotateTransform(Math.Sin(t * 4.0) * 14.0, wandTipX, wandTipY));
            dc.DrawEllipse(FeatherBrush, null, new Point(wandTipX, wandTipY + 6), 5.5, 9.5);
            dc.DrawEllipse(PinkBrush, null, new Point(wandTipX - 3, wandTipY + 4), 3.5, 6.5);
            dc.Pop();

            // 살랑이는 꼬리 (뒤쪽)
            var tailGeo = new StreamGeometry();
            using (var ctx = tailGeo.Open())
            {
                ctx.BeginFigure(new Point(118, 134), false, false);
                ctx.QuadraticBezierTo(new Point(150, 118 + tailWag * 0.5), new Point(146 + tailWag * 0.4, 88 + tailWag), true, false);
            }
            var tailPen = new Pen(FurDarkBrush, 12);
            tailPen.StartLineCap = PenLineCap.Round;
            tailPen.EndLineCap = PenLineCap.Round;
            dc.DrawGeometry(null, tailPen, tailGeo);

            // 몸통 (약간 숨쉬기)
            dc.DrawEllipse(FurBrush, null, new Point(94, 116 + breath * 0.5), 32, 34);
            dc.DrawEllipse(CreamBrush, null, new Point(91, 123 + breath * 0.5), 18, 23);

            // 뒷다리
            dc.DrawEllipse(FurDarkBrush, null, new Point(116, 138), 11, 13);
            dc.DrawEllipse(CreamBrush, null, new Point(116, 146), 8, 5);

            // 머리
            DrawCatHead(dc, 88, 68 + breath, t, happyEyes: false, lookLeft: true, hasBandage: false);

            // 앞발 (왼발은 지탱, 오른발은 앞쪽 실타래 공 톡톡 건드림)
            dc.DrawEllipse(FurBrush, null, new Point(98, 140), 8, 13);
            dc.DrawEllipse(CreamBrush, null, new Point(98, 148), 8, 5.5);

            double rightPawX = 72 - pawBat * 9.0;
            double rightPawY = 135 - pawBat * 10.0;
            dc.DrawEllipse(FurBrush, null, new Point(rightPawX, rightPawY), 7.5, 11.5);
            dc.DrawEllipse(CreamBrush, null, new Point(rightPawX - 1, rightPawY + 7), 7.5, 5.5);

            // 앞발 바로 앞에 놓인 파란 실타래 공!
            double bx = 46 + ballOffset;
            double by = 141 - Math.Abs(Math.Sin(t * 5.2)) * 4.0;
            dc.DrawEllipse(ShadowBrush, null, new Point(bx, 151), 11, 3.5);
            dc.DrawEllipse(BallBrush, null, new Point(bx, by), 12.5, 12.5);
            dc.DrawEllipse(BallLightBrush, null, new Point(bx - 3.5, by - 4), 4.5, 3.5);
            dc.PushTransform(new RotateTransform(t * 75.0, bx, by));
            dc.DrawArc(BallLinePen, bx, by, 9, 25, 145);
            dc.DrawArc(BallLinePen, bx, by, 7, 200, 320);
            dc.Pop();
        }

        private void DrawSleep(DrawingContext dc, double t)
        {
            double breath = Math.Sin(t * 1.7) * 2.2;

            // 바닥 그림자 + 폭신한 하늘색 쿠션
            dc.DrawEllipse(ShadowBrush, null, new Point(92, 150), 62, 11);
            dc.DrawEllipse(CushionRimBrush, null, new Point(92, 134), 60, 22);
            dc.DrawEllipse(CushionBrush, null, new Point(92, 130), 56, 18);

            // 둥글게 말린 치즈 몸통
            dc.DrawEllipse(FurBrush, null, new Point(102, 114 + breath * 0.6), 34 + breath * 0.5, 24 - breath * 0.3);
            // 등 줄무늬 3개
            dc.DrawEllipse(FurDarkBrush, null, new Point(98, 94 + breath * 0.6), 3.2, 8);
            dc.DrawEllipse(FurDarkBrush, null, new Point(108, 95 + breath * 0.6), 3.2, 8.5);
            dc.DrawEllipse(FurDarkBrush, null, new Point(118, 99 + breath * 0.6), 3.0, 7);

            // 감싼 꼬리
            var tailPen = new Pen(FurDarkBrush, 10.5);
            tailPen.StartLineCap = PenLineCap.Round;
            tailPen.EndLineCap = PenLineCap.Round;
            var tail = new StreamGeometry();
            using (var ctx = tail.Open())
            {
                ctx.BeginFigure(new Point(132, 120), false, false);
                ctx.QuadraticBezierTo(new Point(144, 136), new Point(106, 136), true, false);
            }
            dc.DrawGeometry(null, tailPen, tail);

            // 폭신하게 내려놓은 머리
            double hx = 68;
            double hy = 104 + breath * 0.4;
            DrawEars(dc, hx, hy, 22);
            dc.DrawEllipse(FurBrush, null, new Point(hx, hy), 25, 22);
            dc.DrawEllipse(CreamBrush, null, new Point(hx, hy + 8), 16, 11);
            // 이마 줄무늬
            dc.DrawRectangle(FurDarkBrush, null, new Rect(hx - 2, hy - 20, 4, 8));
            dc.DrawRectangle(FurDarkBrush, null, new Rect(hx - 9, hy - 18, 3.2, 6));
            dc.DrawRectangle(FurDarkBrush, null, new Rect(hx + 6, hy - 18, 3.2, 6));

            // 감은 눈 (U자 곡선)
            dc.DrawArc(EyePen22, hx - 10, hy - 1, 5.5, 15, 165);
            dc.DrawArc(EyePen22, hx + 10, hy - 1, 5.5, 15, 165);
            dc.DrawEllipse(PinkBrush, null, new Point(hx, hy + 5), 3.2, 2.3);
            dc.DrawEllipse(CheekBrush, null, new Point(hx - 15, hy + 5), 4.5, 3);
            dc.DrawEllipse(CheekBrush, null, new Point(hx + 15, hy + 5), 4.5, 3);

            // 앞발 살짝 쏙
            dc.DrawEllipse(CreamBrush, null, new Point(56, 124), 8, 5.5);
            dc.DrawEllipse(CreamBrush, null, new Point(78, 126), 8, 5.5);

            // 커졌다 작아지는 코 방울
            double bubR = 5.5 + (Math.Sin(t * 1.7 - 0.5) + 1.0) * 4.5;
            dc.DrawEllipse(BubbleBrush, new Pen(BubbleStrokeBrush, 1.4), new Point(hx - 8, hy + 11), bubR, bubR);
            dc.DrawEllipse(WhiteBrush, null, new Point(hx - 8 - bubR * 0.3, hy + 11 - bubR * 0.3), bubR * 0.25, bubR * 0.25);

            // 떠다니는 Zzz
            DrawFloatingZ(dc, 108, 70, t, 0.0, 16);
            DrawFloatingZ(dc, 125, 52, t, 1.2, 12);
        }

        private void DrawWalk(DrawingContext dc, double t)
        {
            double step = t * 6.0;
            double bob = Math.Abs(Math.Sin(step)) * -3.5;

            dc.DrawEllipse(ShadowBrush, null, new Point(92, 152), 46, 8);

            // 뒤쪽 다리들
            double legA = Math.Sin(step) * 9.0;
            double legB = -legA;
            DrawLeg(dc, 74 + legB * 0.6, 134 + bob * 0.3, FurDarkBrush);
            DrawLeg(dc, 108 + legA * 0.6, 134 + bob * 0.3, FurDarkBrush);

            // 씩씩하게 올라간 꼬리
            double tailWave = Math.Sin(step * 0.8) * 6.0;
            var tail = new StreamGeometry();
            using (var ctx = tail.Open())
            {
                ctx.BeginFigure(new Point(118, 106 + bob), false, false);
                ctx.QuadraticBezierTo(new Point(144, 84 + tailWave), new Point(136, 66 + tailWave), true, false);
            }
            var tailPen = new Pen(FurDarkBrush, 10.5);
            tailPen.StartLineCap = PenLineCap.Round;
            tailPen.EndLineCap = PenLineCap.Round;
            dc.DrawGeometry(null, tailPen, tail);

            // 옆으로 걷는 몸통
            dc.DrawEllipse(FurBrush, null, new Point(96, 112 + bob), 31, 20);
            dc.DrawEllipse(CreamBrush, null, new Point(94, 121 + bob), 21, 10);
            // 등 무늬
            dc.DrawEllipse(FurDarkBrush, null, new Point(96, 95 + bob), 3, 6);
            dc.DrawEllipse(FurDarkBrush, null, new Point(106, 96 + bob), 3, 6);

            // 민트 하네스 + 산책줄
            dc.DrawLine(HarnessPen, new Point(80, 96 + bob), new Point(84, 126 + bob));
            dc.DrawLine(HarnessPen, new Point(82, 110 + bob), new Point(104, 110 + bob));
            var leash = new StreamGeometry();
            using (var ctx = leash.Open())
            {
                ctx.BeginFigure(new Point(82, 96 + bob), false, false);
                ctx.QuadraticBezierTo(new Point(110, 62), new Point(150, 42), true, false);
            }
            dc.DrawGeometry(null, new Pen(PinkBrush, 2.2), leash);

            // 앞쪽 다리들
            DrawLeg(dc, 78 + legA, 136 + bob * 0.2, FurBrush);
            DrawLeg(dc, 112 + legB, 136 + bob * 0.2, FurBrush);

            // 머리 (왼쪽을 바라보며 총총)
            DrawCatHead(dc, 62, 74 + bob, t, happyEyes: true, lookLeft: true, hasBandage: false);

            // 앞쪽에서 팔랑이는 하늘색 나비
            double bfx = 26 + Math.Sin(t * 2.5) * 4.0;
            double bfy = 46 + Math.Cos(t * 3.8) * 5.0;
            double wingScale = 0.5 + 0.5 * Math.Abs(Math.Sin(t * 14.0));
            dc.DrawEllipse(ButterflyBrush, null, new Point(bfx - 4 * wingScale, bfy), 5.5 * wingScale + 1.5, 4.5);
            dc.DrawEllipse(ButterflyBrush, null, new Point(bfx + 4 * wingScale, bfy), 5.5 * wingScale + 1.5, 4.5);
            dc.DrawEllipse(EyeBrush, null, new Point(bfx, bfy), 1.4, 4.0);
        }

        private void DrawHospital(DrawingContext dc, double t)
        {
            double breath = Math.Sin(t * 2.2) * 1.4;
            double pulse = 1.0 + 0.14 * Math.Sin(t * 4.8);

            // 바닥 그림자
            dc.DrawEllipse(ShadowBrush, null, new Point(92, 152), 50, 9);

            // 작은 구급상자 (오른쪽 앞)
            dc.DrawRoundedRectangle(WhiteBrush, FreezePen(Freeze(Color.FromRgb(0xD8, 0xE2, 0xEC)), 1.5), new Rect(124, 126, 26, 20), 5, 5);
            dc.DrawRoundedRectangle(MedRedBrush, null, new Rect(135, 130, 4, 12), 1.5, 1.5);
            dc.DrawRoundedRectangle(MedRedBrush, null, new Rect(131, 134, 12, 4), 1.5, 1.5);

            // 얌전히 앉은 꼬리 & 몸통
            var tail = new StreamGeometry();
            using (var ctx = tail.Open())
            {
                ctx.BeginFigure(new Point(114, 136), false, false);
                ctx.QuadraticBezierTo(new Point(136, 136), new Point(132, 114), true, false);
            }
            var tailPen = new Pen(FurDarkBrush, 10);
            tailPen.StartLineCap = PenLineCap.Round;
            tailPen.EndLineCap = PenLineCap.Round;
            dc.DrawGeometry(null, tailPen, tail);

            dc.DrawEllipse(FurBrush, null, new Point(88, 118 + breath * 0.5), 29, 31);
            dc.DrawEllipse(CreamBrush, null, new Point(88, 124 + breath * 0.5), 17, 21);
            dc.DrawEllipse(FurBrush, null, new Point(76, 141), 7.5, 11);
            dc.DrawEllipse(CreamBrush, null, new Point(76, 147), 7.5, 5);
            dc.DrawEllipse(FurBrush, null, new Point(100, 141), 7.5, 11);
            dc.DrawEllipse(CreamBrush, null, new Point(100, 147), 7.5, 5);

            // 반투명 넥카라 (뒤쪽 반원)
            var coneBack = new StreamGeometry();
            using (var ctx = coneBack.Open())
            {
                ctx.BeginFigure(new Point(50, 80 + breath), true, true);
                ctx.LineTo(new Point(126, 80 + breath), true, false);
                ctx.LineTo(new Point(114, 106 + breath), true, false);
                ctx.LineTo(new Point(62, 106 + breath), true, false);
            }
            dc.DrawGeometry(ConeBrush, ConePen, coneBack);

            // 머리 + 이마 반창고
            DrawCatHead(dc, 88, 68 + breath, t, happyEyes: false, lookLeft: false, hasBandage: true);

            // 넥카라 앞테두리 살짝
            dc.DrawArc(ConePen, 88, 96 + breath, 26, 15, 165);

            // 머리 위 두근두근 핑크 하트
            dc.PushTransform(new TranslateTransform(132, 42 + Math.Sin(t * 2.5) * 3));
            dc.PushTransform(new ScaleTransform(pulse, pulse));
            DrawHeart(dc, PinkBrush);
            dc.Pop();
            dc.Pop();
        }

        private void DrawCatHead(DrawingContext dc, double cx, double cy, double t, bool happyEyes, bool lookLeft, bool hasBandage)
        {
            DrawEars(dc, cx, cy, 24);
            dc.DrawEllipse(FurBrush, null, new Point(cx, cy), 28, 24);

            // 이마 줄무늬
            dc.DrawRectangle(FurDarkBrush, null, new Rect(cx - 2, cy - 23, 4, 9));
            dc.DrawRectangle(FurDarkBrush, null, new Rect(cx - 9, cy - 21, 3.2, 7));
            dc.DrawRectangle(FurDarkBrush, null, new Rect(cx + 6, cy - 21, 3.2, 7));

            // 볼따구 & 주둥이 크림
            double lookOffset = lookLeft ? -2.0 : 0.0;
            dc.DrawEllipse(CreamBrush, null, new Point(cx + lookOffset, cy + 9), 15, 10.5);
            dc.DrawEllipse(CheekBrush, null, new Point(cx - 17 + lookOffset, cy + 6), 5, 3.2);
            dc.DrawEllipse(CheekBrush, null, new Point(cx + 17 + lookOffset, cy + 6), 5, 3.2);

            // 깜빡임 계산
            double blinkPhase = t % 4.0;
            bool blinking = blinkPhase > 3.84;

            if (happyEyes || blinking)
            {
                dc.DrawArc(EyePen22, cx - 10 + lookOffset, cy + 1, 5, 200, 340);
                dc.DrawArc(EyePen22, cx + 10 + lookOffset, cy + 1, 5, 200, 340);
            }
            else
            {
                dc.DrawEllipse(EyeBrush, null, new Point(cx - 10 + lookOffset, cy), 4.2, 4.6);
                dc.DrawEllipse(EyeBrush, null, new Point(cx + 10 + lookOffset, cy), 4.2, 4.6);
                dc.DrawEllipse(WhiteBrush, null, new Point(cx - 11.4 + lookOffset, cy - 1.6), 1.6, 1.6);
                dc.DrawEllipse(WhiteBrush, null, new Point(cx + 8.6 + lookOffset, cy - 1.6), 1.6, 1.6);
            }

            // 코 & 입 (w 모양)
            dc.DrawEllipse(PinkBrush, null, new Point(cx + lookOffset, cy + 6), 3.3, 2.3);
            dc.DrawArc(FurDarkPen18, cx - 3.5 + lookOffset, cy + 9.5, 3.5, 10, 170);
            dc.DrawArc(FurDarkPen18, cx + 3.5 + lookOffset, cy + 9.5, 3.5, 10, 170);

            // 수염
            dc.DrawLine(FurDarkPen18, new Point(cx - 21 + lookOffset, cy + 4), new Point(cx - 32 + lookOffset, cy + 2));
            dc.DrawLine(FurDarkPen18, new Point(cx - 21 + lookOffset, cy + 8), new Point(cx - 31 + lookOffset, cy + 10));
            dc.DrawLine(FurDarkPen18, new Point(cx + 21 + lookOffset, cy + 4), new Point(cx + 32 + lookOffset, cy + 2));
            dc.DrawLine(FurDarkPen18, new Point(cx + 21 + lookOffset, cy + 8), new Point(cx + 31 + lookOffset, cy + 10));

            if (hasBandage)
            {
                dc.PushTransform(new RotateTransform(-16, cx + 11, cy - 12));
                dc.DrawRoundedRectangle(BandageBrush, CheekLinePen, new Rect(cx + 3, cy - 16, 16, 7), 2.5, 2.5);
                dc.DrawRectangle(PinkBrush, null, new Rect(cx + 9.5, cy - 14.5, 3, 4));
                dc.Pop();
            }
        }

        private void DrawEars(DrawingContext dc, double cx, double cy, double offset)
        {
            DrawSingleEar(dc, new Point(cx - offset, cy - 11), new Point(cx - offset + 4, cy - 33), new Point(cx - 6, cy - 19), true);
            DrawSingleEar(dc, new Point(cx + offset, cy - 11), new Point(cx + offset - 4, cy - 33), new Point(cx + 6, cy - 19), false);
        }

        private void DrawSingleEar(DrawingContext dc, Point p1, Point tip, Point p2, bool left)
        {
            var outer = new StreamGeometry();
            using (var ctx = outer.Open())
            {
                ctx.BeginFigure(p1, true, true);
                ctx.LineTo(tip, true, false);
                ctx.LineTo(p2, true, false);
            }
            dc.DrawGeometry(FurBrush, null, outer);

            double dx = left ? 2.5 : -2.5;
            var inner = new StreamGeometry();
            using (var ctx = inner.Open())
            {
                ctx.BeginFigure(new Point(p1.X + dx, p1.Y - 2), true, true);
                ctx.LineTo(new Point(tip.X + dx * 0.2, tip.Y + 6), true, false);
                ctx.LineTo(new Point(p2.X - dx, p2.Y + 2), true, false);
            }
            dc.DrawGeometry(PinkBrush, null, inner);
        }

        private void DrawLeg(DrawingContext dc, double x, double y, Brush fur)
        {
            dc.DrawEllipse(fur, null, new Point(x, y - 4), 6.5, 11);
            dc.DrawEllipse(CreamBrush, null, new Point(x - 1, y + 6), 6.5, 4.5);
        }

        private void DrawFloatingZ(DrawingContext dc, double baseX, double baseY, double t, double phase, double size)
        {
            double cycle = ((t * 0.45 + phase) % 1.0);
            byte alpha = (byte)(Math.Sin(cycle * Math.PI) * 230);
            var b = new SolidColorBrush(Color.FromArgb(alpha, 0x6B, 0x7C, 0xFF));
            b.Freeze();
            var ft = new FormattedText(
                "Z",
                CultureInfo.InvariantCulture,
                FlowDirection.LeftToRight,
                new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.Bold, FontStretches.Normal),
                size,
                b,
                1.0);
            dc.DrawText(ft, new Point(baseX + cycle * 6.0, baseY - cycle * 18.0));
        }

        private void DrawHeart(DrawingContext dc, Brush brush)
        {
            var geo = new StreamGeometry();
            using (var ctx = geo.Open())
            {
                ctx.BeginFigure(new Point(0, 4), true, true);
                ctx.BezierTo(new Point(-10, -4), new Point(-10, -14), new Point(0, -7), true, false);
                ctx.BezierTo(new Point(10, -14), new Point(10, -4), new Point(0, 4), true, false);
            }
            dc.DrawGeometry(brush, null, geo);
        }
    }

    internal static class DrawingContextExtensions
    {
        public static void DrawArc(this DrawingContext dc, Pen pen, double cx, double cy, double r, double startDeg, double endDeg)
        {
            double a1 = startDeg * Math.PI / 180.0;
            double a2 = endDeg * Math.PI / 180.0;
            var p1 = new Point(cx + r * Math.Cos(a1), cy + r * Math.Sin(a1));
            var p2 = new Point(cx + r * Math.Cos(a2), cy + r * Math.Sin(a2));
            bool largeArc = Math.Abs(endDeg - startDeg) > 180.0;
            var geo = new StreamGeometry();
            using (var ctx = geo.Open())
            {
                ctx.BeginFigure(p1, false, false);
                ctx.ArcTo(p2, new Size(r, r), 0, largeArc, SweepDirection.Clockwise, true, false);
            }
            dc.DrawGeometry(null, pen, geo);
        }
    }
}
