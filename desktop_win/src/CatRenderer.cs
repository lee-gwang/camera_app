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
    /// 나노바나나로 생성한 고해상도(512x420) 투명 PNG 에셋을 기반으로
    /// 60fps 숨쉬기·바운스·Zzz/하트/나뭇잎 모션을 입혀 그리는 고화질 치즈 고양이 렌더러.
    /// </summary>
    public class CatRenderer
    {
        public const double BaseW = 220.0;
        public const double BaseH = 182.0;

        private static readonly Dictionary<CatAnimMode, BitmapSource> Assets = new Dictionary<CatAnimMode, BitmapSource>();
        private static bool _assetsLoaded;

        private static readonly Brush ShadowBrush = FreezeBrush(Color.FromArgb(38, 25, 31, 40));
        private static readonly Brush HoverGlowBrush = FreezeBrush(Color.FromArgb(24, 0x31, 0x82, 0xF6));
        private static readonly Brush Leaf1Brush = FreezeBrush(Color.FromRgb(0x2E, 0xB8, 0x75));
        private static readonly Brush Leaf2Brush = FreezeBrush(Color.FromRgb(0x5C, 0xD6, 0x99));
        private static readonly Brush RedHeartBrush = FreezeBrush(Color.FromRgb(0xF0, 0x44, 0x52));
        private static readonly Geometry HeartGeo = FreezeGeo("M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z");

        private static void EnsureAssetsLoaded()
        {
            if (_assetsLoaded) return;
            _assetsLoaded = true;

            LoadAsset(CatAnimMode.Play, "play.png");
            LoadAsset(CatAnimMode.Sleep, "sleep.png");
            LoadAsset(CatAnimMode.Walk, "walk.png");
            LoadAsset(CatAnimMode.Hospital, "hospital.png");
        }

        private static void LoadAsset(CatAnimMode mode, string fileName)
        {
            try
            {
                Assembly asm = Assembly.GetExecutingAssembly();
                string resName = "CatCamDesktop.assets." + fileName;
                using (Stream resStream = asm.GetManifestResourceStream(resName))
                {
                    if (resStream != null)
                    {
                        Assets[mode] = DecodeFrozen(resStream);
                        return;
                    }
                }

                string exeDir = Path.GetDirectoryName(asm.Location) ?? AppDomain.CurrentDomain.BaseDirectory;
                string diskPath = Path.Combine(Path.Combine(exeDir, "assets"), fileName);
                if (File.Exists(diskPath))
                {
                    using (var fs = File.OpenRead(diskPath))
                    {
                        Assets[mode] = DecodeFrozen(fs);
                    }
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

        public void Draw(DrawingContext dc, double width, double height, CatAnimMode mode, double tSec, bool hovered)
        {
            if (width <= 0 || height <= 0) return;
            EnsureAssetsLoaded();

            double s = Math.Min(width / BaseW, height / BaseH);
            dc.PushTransform(new TranslateTransform((width - BaseW * s) / 2.0, (height - BaseH * s) / 2.0));
            dc.PushTransform(new ScaleTransform(s, s));

            if (hovered)
            {
                dc.DrawRoundedRectangle(HoverGlowBrush, null, new Rect(6, 4, BaseW - 12, BaseH - 8), 24, 24);
            }

            BitmapSource img;
            if (!Assets.TryGetValue(mode, out img) || img == null)
            {
                // 혹시 특정 에셋이 누락된 경우 Play 에셋으로 폴백
                Assets.TryGetValue(CatAnimMode.Play, out img);
            }

            double sx = 1.0;
            double sy = 1.0;
            double dy = 0.0;
            double tilt = 0.0;

            switch (mode)
            {
                case CatAnimMode.Sleep:
                {
                    double b = Math.Sin(tSec * 1.9);
                    sx = 1.0 + b * 0.018;
                    sy = 1.0 - b * 0.020;
                    break;
                }
                case CatAnimMode.Walk:
                {
                    double phase = tSec * 7.5;
                    double hop = Math.Abs(Math.Sin(phase));
                    dy = -hop * 5.0;
                    tilt = Math.Sin(phase) * 2.2;
                    sx = 1.0 - hop * 0.016;
                    sy = 1.0 + hop * 0.018;
                    break;
                }
                case CatAnimMode.Hospital:
                {
                    double b = Math.Sin(tSec * 2.2);
                    sx = 1.0 + b * 0.012;
                    sy = 1.0 - b * 0.014;
                    tilt = Math.Sin(tSec * 1.4) * 1.2;
                    break;
                }
                case CatAnimMode.Play:
                default:
                {
                    double b = Math.Sin(tSec * 4.2);
                    double bounce = Math.Max(0, Math.Sin(tSec * 5.2));
                    dy = -bounce * 3.5;
                    tilt = b * 2.0;
                    sx = 1.0 + b * 0.016;
                    sy = 1.0 - bounce * 0.015;
                    break;
                }
            }

            // 바닥 은은한 그림자
            double shadowScale = 1.0 + dy * 0.025;
            dc.DrawEllipse(ShadowBrush, null, new Point(BaseW * 0.5, BaseH * 0.93), 68 * shadowScale, 9.5 * shadowScale);

            // 산책 중 발밑 나뭇잎 흘러가기
            if (mode == CatAnimMode.Walk)
            {
                long ms = (long)(tSec * 1000.0);
                double leaf1X = 36.0 + ((ms / 16) % 148);
                double leaf2X = 36.0 + (((ms + 1200) / 16) % 148);
                DrawRotatedLeaf(dc, leaf1X, BaseH * 0.92, 4.5, 2.2, Leaf1Brush, -15);
                DrawRotatedLeaf(dc, leaf2X, BaseH * 0.94, 3.8, 1.9, Leaf2Brush, 12);
            }

            // 나노바나나 고해상도 투명 PNG 렌더링 (하단 중심 기준 호흡·바운스 변환)
            if (img != null)
            {
                double pivotX = BaseW * 0.5;
                double pivotY = BaseH * 0.90;
                dc.PushTransform(new TranslateTransform(0, dy));
                dc.PushTransform(new RotateTransform(tilt, pivotX, pivotY));
                dc.PushTransform(new ScaleTransform(sx, sy, pivotX, pivotY));
                dc.DrawImage(img, new Rect(6, 4, BaseW - 12, BaseH - 12));
                dc.Pop();
                dc.Pop();
                dc.Pop();
            }

            // 상태별 움직이는 포인트 이펙트 (자는 중 Zzz)
            if (mode == CatAnimMode.Sleep)
            {
                DrawFloatingZ(dc, BaseW * 0.72, 40, tSec, 0.0, 15);
                DrawFloatingZ(dc, BaseW * 0.81, 26, tSec, 0.5, 11);
            }

            dc.Pop(); // scale(s, s)
            dc.Pop(); // center translate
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

        private static void DrawRotatedLeaf(DrawingContext dc, double cx, double cy, double rx, double ry, Brush fill, double deg)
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

        private static Geometry FreezeGeo(string d)
        {
            Geometry g = Geometry.Parse(d);
            if (g.CanFreeze) g.Freeze();
            return g;
        }
    }
}
