$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$code = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class SpritePartExtractor
{
    public static Bitmap RemoveWhiteBgAndClean(string srcPath)
    {
        using (var orig = new Bitmap(srcPath))
        {
            var bmp = new Bitmap(orig.Width, orig.Height, PixelFormat.Format32bppArgb);
            using (var g = Graphics.FromImage(bmp)) g.DrawImage(orig, 0, 0, orig.Width, orig.Height);

            int w = bmp.Width;
            int h = bmp.Height;
            var rect = new Rectangle(0, 0, w, h);
            BitmapData data = bmp.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
            int bytes = Math.Abs(data.Stride) * h;
            byte[] buf = new byte[bytes];
            Marshal.Copy(data.Scan0, buf, 0, bytes);
            int stride = data.Stride;

            bool[] isBg = new bool[w * h];
            var q = new Queue<int>();

            Action<int, int> enqueue = (x, y) =>
            {
                if (x < 0 || x >= w || y < 0 || y >= h) return;
                int idx = y * w + x;
                if (isBg[idx]) return;
                int o = y * stride + x * 4;
                byte b = buf[o], gr = buf[o + 1], r = buf[o + 2];
                int minC = Math.Min(r, Math.Min(gr, b));
                int maxC = Math.Max(r, Math.Max(gr, b));
                if (minC >= 240 && (maxC - minC) <= 16)
                {
                    isBg[idx] = true;
                    q.Enqueue(idx);
                }
            };

            for (int x = 0; x < w; x++) { enqueue(x, 0); enqueue(x, h - 1); }
            for (int y = 0; y < h; y++) { enqueue(0, y); enqueue(w - 1, y); }

            while (q.Count > 0)
            {
                int cur = q.Dequeue();
                int cx = cur % w, cy = cur / w;
                enqueue(cx - 1, cy); enqueue(cx + 1, cy);
                enqueue(cx, cy - 1); enqueue(cx, cy + 1);
            }

            bool[] edge1 = new bool[w * h];
            bool[] edge2 = new bool[w * h];
            for (int y = 1; y < h - 1; y++)
            {
                for (int x = 1; x < w - 1; x++)
                {
                    int idx = y * w + x;
                    if (isBg[idx]) continue;
                    if (isBg[idx - 1] || isBg[idx + 1] || isBg[idx - w] || isBg[idx + w] ||
                        isBg[idx - w - 1] || isBg[idx - w + 1] || isBg[idx + w - 1] || isBg[idx + w + 1])
                        edge1[idx] = true;
                }
            }
            for (int y = 1; y < h - 1; y++)
            {
                for (int x = 1; x < w - 1; x++)
                {
                    int idx = y * w + x;
                    if (isBg[idx] || edge1[idx]) continue;
                    if (edge1[idx - 1] || edge1[idx + 1] || edge1[idx - w] || edge1[idx + w])
                        edge2[idx] = true;
                }
            }

            for (int y = 0; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    int idx = y * w + x;
                    int o = y * stride + x * 4;
                    if (isBg[idx])
                    {
                        buf[o] = 0; buf[o + 1] = 0; buf[o + 2] = 0; buf[o + 3] = 0;
                        continue;
                    }
                    if (edge1[idx] || edge2[idx])
                    {
                        double b = buf[o], gr = buf[o + 1], r = buf[o + 2];
                        double minC = Math.Min(r, Math.Min(gr, b));
                        double maxC = Math.Max(r, Math.Max(gr, b));
                        double cutoff = edge1[idx] ? 165.0 : 210.0;
                        double range = edge1[idx] ? 80.0 : 40.0;
                        if (minC > cutoff && (maxC - minC) < 34)
                        {
                            double a = Math.Max(0.0, Math.Min(1.0, (245.0 - minC) / range));
                            if (a < 0.05) { buf[o] = 0; buf[o + 1] = 0; buf[o + 2] = 0; buf[o + 3] = 0; }
                            else
                            {
                                buf[o] = (byte)Clamp((b - (1.0 - a) * 255.0) / a);
                                buf[o + 1] = (byte)Clamp((gr - (1.0 - a) * 255.0) / a);
                                buf[o + 2] = (byte)Clamp((r - (1.0 - a) * 255.0) / a);
                                buf[o + 3] = (byte)Math.Round(a * 255.0);
                            }
                        }
                    }
                }
            }

            Marshal.Copy(buf, 0, data.Scan0, bytes);
            bmp.UnlockBits(data);
            return bmp;
        }
    }

    /// <summary>
    /// 지정 사각형 내부에서 가장 큰 연결 요소(또는 지정 영역 내 모든 분리된 연결 요소)만 남기고 나머지 픽셀은 제거한다.
    /// 수염처럼 1~2px 떨어진 세부는 keepRadius 내 작은 컴포넌트도 유지하고, 멀리 떨어진 타 부위는 제외한다.
    /// </summary>
    public static void CropLargestComponentInBox(Bitmap sheet, int x0, int y0, int x1, int y1, string outPath, int maxDim, int bridgeDist)
    {
        if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0;
        if (x1 > sheet.Width) x1 = sheet.Width; if (y1 > sheet.Height) y1 = sheet.Height;
        int cw = x1 - x0, ch = y1 - y0;
        if (cw <= 0 || ch <= 0) return;

        bool[,] opaque = new bool[cw, ch];
        for (int y = 0; y < ch; y++)
            for (int x = 0; x < cw; x++)
                opaque[x, y] = sheet.GetPixel(x0 + x, y0 + y).A > 14;

        int[,] comp = new int[cw, ch];
        var compSizes = new List<int> { 0 };
        var compBoxes = new List<Rectangle> { Rectangle.Empty };
        int cid = 0;

        for (int sy = 0; sy < ch; sy++)
        {
            for (int sx = 0; sx < cw; sx++)
            {
                if (!opaque[sx, sy] || comp[sx, sy] != 0) continue;
                cid++;
                var q = new Queue<int>();
                q.Enqueue(sy * cw + sx);
                comp[sx, sy] = cid;
                int count = 0;
                int bx0 = sx, bx1 = sx, by0 = sy, by1 = sy;

                while (q.Count > 0)
                {
                    int cur = q.Dequeue();
                    int cx = cur % cw, cy = cur / cw;
                    count++;
                    if (cx < bx0) bx0 = cx; if (cx > bx1) bx1 = cx;
                    if (cy < by0) by0 = cy; if (cy > by1) by1 = cy;

                    for (int dy = -bridgeDist; dy <= bridgeDist; dy++)
                    {
                        for (int dx = -bridgeDist; dx <= bridgeDist; dx++)
                        {
                            int nx = cx + dx, ny = cy + dy;
                            if (nx >= 0 && nx < cw && ny >= 0 && ny < ch && opaque[nx, ny] && comp[nx, ny] == 0)
                            {
                                comp[nx, ny] = cid;
                                q.Enqueue(ny * cw + nx);
                            }
                        }
                    }
                }
                compSizes.Add(count);
                compBoxes.Add(Rectangle.FromLTRB(bx0, by0, bx1 + 1, by1 + 1));
            }
        }

        if (cid == 0) return;
        int mainId = 1;
        for (int i = 2; i <= cid; i++)
            if (compSizes[i] > compSizes[mainId]) mainId = i;

        Rectangle mainBox = compBoxes[mainId];
        int minX = mainBox.Left, minY = mainBox.Top, maxX = mainBox.Right - 1, maxY = mainBox.Bottom - 1;
        int tw = maxX - minX + 1, th = maxY - minY + 1;
        double s = Math.Min(1.0, (double)maxDim / Math.Max(tw, th));
        int outW = Math.Max(4, (int)Math.Round(tw * s) + 8);
        int outH = Math.Max(4, (int)Math.Round(th * s) + 8);

        using (var isolated = new Bitmap(tw, th, PixelFormat.Format32bppArgb))
        {
            for (int y = 0; y < th; y++)
            {
                for (int x = 0; x < tw; x++)
                {
                    if (comp[minX + x, minY + y] == mainId)
                    {
                        isolated.SetPixel(x, y, sheet.GetPixel(x0 + minX + x, y0 + minY + y));
                    }
                }
            }
            using (var dst = new Bitmap(outW, outH, PixelFormat.Format32bppArgb))
            using (var g = Graphics.FromImage(dst))
            {
                g.Clear(Color.Transparent);
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.SmoothingMode = SmoothingMode.HighQuality;
                g.DrawImage(isolated, new Rectangle(4, 4, outW - 8, outH - 8), new Rectangle(0, 0, tw, th), GraphicsUnit.Pixel);
                dst.Save(outPath, ImageFormat.Png);
            }
        }
    }

    public static void CropBlueYarnBall(Bitmap sheet, int x0, int y0, int x1, int y1, string outPath, int maxDim)
    {
        if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0;
        if (x1 > sheet.Width) x1 = sheet.Width; if (y1 > sheet.Height) y1 = sheet.Height;
        int cw = x1 - x0, ch = y1 - y0;

        using (var work = new Bitmap(cw, ch, PixelFormat.Format32bppArgb))
        {
            int minX = cw, minY = ch, maxX = -1, maxY = -1;
            for (int y = 0; y < ch; y++)
            {
                for (int x = 0; x < cw; x++)
                {
                    Color c = sheet.GetPixel(x0 + x, y0 + y);
                    if (c.A <= 14) continue;
                    bool isBlueish = c.B >= c.R + 4;
                    bool isOutline = c.R < 115 && c.G < 95 && c.B < 90;
                    if (x > cw * 0.68 && y < ch * 0.70 && !isBlueish) continue;
                    if (!isBlueish && !isOutline && c.R > c.B + 15) continue;

                    work.SetPixel(x, y, c);
                    if (x < minX) minX = x; if (x > maxX) maxX = x;
                    if (y < minY) minY = y; if (y > maxY) maxY = y;
                }
            }
            if (maxX <= minX || maxY <= minY) return;

            // 발에 살짝 가렸던 공 윗부분을 공 중심 기준으로 둥글게 보완
            int ballDiam = (maxY - minY);
            int padTop = Math.Max(8, (int)(ballDiam * 0.14));
            int tw = maxX - minX + 1;
            int th = maxY - minY + 1 + padTop;

            using (var round = new Bitmap(tw, th, PixelFormat.Format32bppArgb))
            using (var g = Graphics.FromImage(round))
            {
                g.Clear(Color.Transparent);
                g.SmoothingMode = SmoothingMode.AntiAlias;
                int circleDiam = (int)(ballDiam * 0.96);
                int cx = (int)(circleDiam * 0.04);
                int cy = 2;
                using (var br = new SolidBrush(Color.FromArgb(255, 134, 184, 232)))
                using (var pen = new Pen(Color.FromArgb(255, 74, 44, 22), 3.4f))
                using (var threadPen = new Pen(Color.FromArgb(255, 68, 118, 174), 2.0f))
                {
                    g.FillEllipse(br, cx, cy, circleDiam, circleDiam);
                    g.DrawArc(threadPen, cx + 12, cy + 10, circleDiam - 24, circleDiam - 24, 200, 140);
                    g.DrawEllipse(pen, cx, cy, circleDiam, circleDiam);
                }
                // 윗부분 공 평평한 컷(발 닿던 y<22)은 보완된 원형 위로 안 덮게 y>=20부터 합성
                int clipTop = Math.Max(0, (int)((maxY - minY) * 0.14));
                g.DrawImage(work, new Rectangle(0, padTop + clipTop, tw, (maxY - minY + 1) - clipTop), new Rectangle(minX, minY + clipTop, tw, (maxY - minY + 1) - clipTop), GraphicsUnit.Pixel);

                double s = Math.Min(1.0, (double)maxDim / Math.Max(tw, th));
                int outW = Math.Max(4, (int)Math.Round(tw * s) + 8);
                int outH = Math.Max(4, (int)Math.Round(th * s) + 8);
                using (var dst = new Bitmap(outW, outH, PixelFormat.Format32bppArgb))
                using (var dg = Graphics.FromImage(dst))
                {
                    dg.Clear(Color.Transparent);
                    dg.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    dg.SmoothingMode = SmoothingMode.HighQuality;
                    dg.DrawImage(round, new Rectangle(4, 4, outW - 8, outH - 8), new Rectangle(0, 0, tw, th), GraphicsUnit.Pixel);
                    dst.Save(outPath, ImageFormat.Png);
                }
            }
        }
    }

    public static void CropMedkitClean(Bitmap sheet, int x0, int y0, int x1, int y1, string outPath, int maxDim)
    {
        if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0;
        if (x1 > sheet.Width) x1 = sheet.Width; if (y1 > sheet.Height) y1 = sheet.Height;
        int cw = x1 - x0, ch = y1 - y0;
        using (var work = new Bitmap(cw, ch, PixelFormat.Format32bppArgb))
        {
            for (int y = 0; y < ch; y++)
            {
                for (int x = 0; x < cw; x++)
                {
                    Color c = sheet.GetPixel(x0 + x, y0 + y);
                    if (c.A <= 14) continue;
                    // 맨 오른쪽 여백 바깥쪽 고양이 발 접촉 부분(x > 0.86*cw)만 제외하고 구급상자 본체는 전부 보존
                    bool isBlueRedOrNeutral = (Math.Max(c.R, Math.Max(c.G, c.B)) - Math.Min(c.R, Math.Min(c.G, c.B))) <= 26 || (c.R > 190 && c.G < 115 && c.B < 115);
                    if (x > cw * 0.86 && !isBlueRedOrNeutral) continue;
                    work.SetPixel(x, y, c);
                }
            }
            CropLargestComponentInBox(work, 0, 0, cw, ch, outPath, maxDim, 2);
        }
    }

    public static void CropCleanTorso(Bitmap sheet, int x0, int y0, int x1, int y1, string outPath, int maxDim)
    {
        // 몸통 아래쪽 튀어나온 작은 앞다리 절단 그루터기를 크림색 가슴선으로 부드럽게 정리
        CropLargestComponentInBox(sheet, x0, y0, x1, y1, outPath, maxDim, 3);
        using (var src = new Bitmap(outPath))
        using (var clean = new Bitmap(src.Width, src.Height, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(clean))
        {
            g.DrawImage(src, 0, 0, src.Width, src.Height);
            int w = clean.Width, h = clean.Height;
            // 하단 앞쪽 (x: 0.24~0.50, y > 0.85*h)의 작은 원통 다리 밑동 제거 후 아랫배 곡선으로 이어줌
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (var fillBr = new SolidBrush(Color.FromArgb(255, 250, 224, 190)))
            using (var pen = new Pen(Color.FromArgb(255, 74, 44, 22), 2.8f))
            {
                for (int y = (int)(h * 0.87); y < h; y++)
                    for (int x = (int)(w * 0.24); x < (int)(w * 0.50); x++)
                        clean.SetPixel(x, y, Color.Transparent);

                g.DrawBezier(pen,
                    new PointF(w * 0.23f, h * 0.855f),
                    new PointF(w * 0.32f, h * 0.885f),
                    new PointF(w * 0.42f, h * 0.875f),
                    new PointF(w * 0.51f, h * 0.855f));
            }
            clean.Save(outPath + ".tmp", ImageFormat.Png);
        }
        System.IO.File.Delete(outPath);
        System.IO.File.Move(outPath + ".tmp", outPath);
    }

    private static int Clamp(double v) { return v < 0 ? 0 : (v > 255 ? 255 : (int)Math.Round(v)); }
}
"@

Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing

$brain = 'C:\Users\lcan0\.gemini\antigravity\brain\935bad7e-6c03-4405-add7-d746c271e35b'
$outDir = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'parts'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$bodySheet = [SpritePartExtractor]::RemoveWhiteBgAndClean((Join-Path $brain 'cat_modular_spritesheet_v2_1796912734379.jpg'))
$bw = $bodySheet.Width
$bh = $bodySheet.Height
$midY = [int]($bh * 0.49)
$c1 = [int]($bw * 0.37)
$c2 = [int]($bw * 0.69)

# bridgeDist=6 이므로 머리의 수염(1~2px 간격)도 모두 같은 연결 요소로 안전하게 포함됨
[SpritePartExtractor]::CropLargestComponentInBox($bodySheet, 0, 0, $c1, $midY, (Join-Path $outDir 'head.png'), 280, 6)
[SpritePartExtractor]::CropLargestComponentInBox($bodySheet, $c1, 0, $c2, $midY, (Join-Path $outDir 'head_sleep.png'), 280, 6)
[SpritePartExtractor]::CropLargestComponentInBox($bodySheet, $c2, 0, $bw, $midY, (Join-Path $outDir 'tail.png'), 240, 3)
[SpritePartExtractor]::CropCleanTorso($bodySheet, 0, $midY, $c1, $bh, (Join-Path $outDir 'torso.png'), 280)
[SpritePartExtractor]::CropLargestComponentInBox($bodySheet, $c1, $midY, $c2, $bh, (Join-Path $outDir 'leg_front.png'), 190, 3)
[SpritePartExtractor]::CropLargestComponentInBox($bodySheet, $c2, $midY, $bw, $bh, (Join-Path $outDir 'leg_hind.png'), 190, 3)
$bodySheet.Dispose()

$playBmp = [SpritePartExtractor]::RemoveWhiteBgAndClean((Join-Path $brain 'raw_play_1796912126361.jpg'))
[SpritePartExtractor]::CropLargestComponentInBox($playBmp, 0, 0, [int]($playBmp.Width * 0.42), [int]($playBmp.Height * 0.56), (Join-Path $outDir 'wand.png'), 220, 4)
[SpritePartExtractor]::CropBlueYarnBall($playBmp, [int]($playBmp.Width * 0.16), [int]($playBmp.Height * 0.69), [int]($playBmp.Width * 0.48), [int]($playBmp.Height * 0.96), (Join-Path $outDir 'ball.png'), 170)
$playBmp.Dispose()

$walkBmp = [SpritePartExtractor]::RemoveWhiteBgAndClean((Join-Path $brain 'raw_walk_1796912168520.jpg'))
[SpritePartExtractor]::CropLargestComponentInBox($walkBmp, [int]($walkBmp.Width * 0.08), [int]($walkBmp.Height * 0.10), [int]($walkBmp.Width * 0.34), [int]($walkBmp.Height * 0.38), (Join-Path $outDir 'butterfly.png'), 120, 6)
$walkBmp.Dispose()

$hospBmp = [SpritePartExtractor]::RemoveWhiteBgAndClean((Join-Path $brain 'cat_clinic_care_1796912466918.jpg'))
[SpritePartExtractor]::CropMedkitClean($hospBmp, [int]($hospBmp.Width * 0.145), [int]($hospBmp.Height * 0.56), [int]($hospBmp.Width * 0.352), [int]($hospBmp.Height * 0.815), (Join-Path $outDir 'medkit.png'), 150)
[SpritePartExtractor]::CropLargestComponentInBox($hospBmp, [int]($hospBmp.Width * 0.65), [int]($hospBmp.Height * 0.18), [int]($hospBmp.Width * 0.78), [int]($hospBmp.Height * 0.33), (Join-Path $outDir 'heart.png'), 96, 3)
$hospBmp.Dispose()
