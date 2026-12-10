$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Drawing

$csharp = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class CatAssetProcessor
{
    public static void ConvertToTransparentPng(string srcPath, string dstPath, int outW, int outH)
    {
        using (var srcOrig = new Bitmap(srcPath))
        using (var bmp = new Bitmap(srcOrig.Width, srcOrig.Height, PixelFormat.Format32bppArgb))
        {
            using (var g = Graphics.FromImage(bmp))
            {
                g.DrawImage(srcOrig, 0, 0, srcOrig.Width, srcOrig.Height);
            }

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

            Action<int, int> tryEnqueue = (x, y) =>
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

            for (int x = 0; x < w; x++) { tryEnqueue(x, 0); tryEnqueue(x, h - 1); }
            for (int y = 0; y < h; y++) { tryEnqueue(0, y); tryEnqueue(w - 1, y); }

            while (q.Count > 0)
            {
                int cur = q.Dequeue();
                int cx = cur % w;
                int cy = cur / w;
                tryEnqueue(cx - 1, cy);
                tryEnqueue(cx + 1, cy);
                tryEnqueue(cx, cy - 1);
                tryEnqueue(cx, cy + 1);
            }

            // 배경과 1~2px 인접한 경계 픽셀의 흰색 후광 제거 (Un-premultiply against white)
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
                    {
                        edge1[idx] = true;
                    }
                }
            }
            for (int y = 1; y < h - 1; y++)
            {
                for (int x = 1; x < w - 1; x++)
                {
                    int idx = y * w + x;
                    if (isBg[idx] || edge1[idx]) continue;
                    if (edge1[idx - 1] || edge1[idx + 1] || edge1[idx - w] || edge1[idx + w])
                    {
                        edge2[idx] = true;
                    }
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
                            if (a < 0.05)
                            {
                                buf[o] = 0; buf[o + 1] = 0; buf[o + 2] = 0; buf[o + 3] = 0;
                            }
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

            // 타이트 바운딩 박스 계산
            int minX = w, minY = h, maxX = -1, maxY = -1;
            for (int y = 0; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    byte a = buf[y * stride + x * 4 + 3];
                    if (a > 12)
                    {
                        if (x < minX) minX = x;
                        if (x > maxX) maxX = x;
                        if (y < minY) minY = y;
                        if (y > maxY) maxY = y;
                    }
                }
            }

            Marshal.Copy(buf, 0, data.Scan0, bytes);
            bmp.UnlockBits(data);

            if (maxX <= minX || maxY <= minY) return;

            int cropW = maxX - minX + 1;
            int cropH = maxY - minY + 1;

            using (var outBmp = new Bitmap(outW, outH, PixelFormat.Format32bppArgb))
            using (var g = Graphics.FromImage(outBmp))
            {
                g.Clear(Color.Transparent);
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.SmoothingMode = SmoothingMode.HighQuality;
                g.PixelOffsetMode = PixelOffsetMode.HighQuality;

                double pad = 0.06;
                double availW = outW * (1.0 - pad * 2);
                double availH = outH * (1.0 - pad * 2);
                double scale = Math.Min(availW / cropW, availH / cropH);
                int drawW = (int)Math.Round(cropW * scale);
                int drawH = (int)Math.Round(cropH * scale);
                int dx = (outW - drawW) / 2;
                int dy = outH - (int)(outH * pad) - drawH;

                g.DrawImage(bmp, new Rectangle(dx, dy, drawW, drawH), new Rectangle(minX, minY, cropW, cropH), GraphicsUnit.Pixel);
                outBmp.Save(dstPath, ImageFormat.Png);
            }
        }
    }

    private static int Clamp(double v)
    {
        if (v < 0) return 0;
        if (v > 255) return 255;
        return (int)Math.Round(v);
    }
}
"@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies System.Drawing

$outDir = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'assets'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$brain = 'C:\Users\lcan0\.gemini\antigravity\brain\935bad7e-6c03-4405-add7-d746c271e35b'
$pairs = @(
    @{ patterns = @('raw_play_*.jpg'); out = 'play.png' },
    @{ patterns = @('raw_sleep_*.jpg'); out = 'sleep.png' },
    @{ patterns = @('raw_walk_*.jpg'); out = 'walk.png' },
    @{ patterns = @('raw_hospital_*.jpg', 'cat_clinic_care*.jpg', '*hospital*.jpg'); out = 'hospital.png' }
)

foreach ($p in $pairs) {
    $file = $null
    foreach ($pat in $p.patterns) {
        $file = Get-ChildItem -Path $brain -Filter $pat -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($file) { break }
    }
    if ($file) {
        $dst = Join-Path $outDir $p.out
        [CatAssetProcessor]::ConvertToTransparentPng($file.FullName, $dst, 512, 420)
        Write-Host ("PROCESSED=" + $p.out + " FROM=" + $file.Name)
    } else {
        Write-Host ("MISSING=" + $p.out)
    }
}
