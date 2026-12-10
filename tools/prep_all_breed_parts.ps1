$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$code = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class BreedPartExtractor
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
                if (minC >= 243 && (maxC - minC) <= 12)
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
                        double cutoff = edge1[idx] ? 175.0 : 215.0;
                        double range = edge1[idx] ? 70.0 : 35.0;
                        bool neutralFringe = minC > cutoff && (maxC - minC) < 30;
                        if (neutralFringe)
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

    public static bool CropLargestComponentInBox(Bitmap sheet, int x0, int y0, int x1, int y1, string outPath, int maxDim, int bridgeDist)
    {
        if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0;
        if (x1 > sheet.Width) x1 = sheet.Width; if (y1 > sheet.Height) y1 = sheet.Height;
        int cw = x1 - x0, ch = y1 - y0;
        if (cw <= 0 || ch <= 0) return false;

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

        if (cid == 0) return false;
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
        return true;
    }

    private static int Clamp(double v) { return v < 0 ? 0 : (v > 255 ? 255 : (int)Math.Round(v)); }
}
"@

Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing

$repoRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$brain = 'C:\Users\lcan0\.gemini\antigravity\brain\5f6c4db0-5c90-4ec4-952a-4fa3acc76143'
$winPartsRoot = Join-Path $repoRoot 'desktop_win\parts'
$flutterPartsRoot = Join-Path $repoRoot 'flutter_app\assets\cat_parts'
$iosAssetsRoot = Join-Path $repoRoot 'flutter_app\ios\CatCamWidgets\Assets.xcassets'

$sheets = [ordered]@{
    'mackerel_tabby'    = Join-Path $brain 'cat_mackerel_tabby_sprite_sheet_1796932406148.jpg'
    'cream_tabby'       = Join-Path $brain 'cream_tabby_modular_sprite_sheet_1796932405884.jpg'
    'american_shorthair'= Join-Path $brain 'american_shorthair_sprite_sheet_1796932404818.jpg'
    'calico'            = Join-Path $brain 'calico_cat_modular_sprite_sheet_1796932415239.jpg'
    'tuxedo'            = Join-Path $brain 'tuxedo_cat_modular_sprite_sheet_1796932408566.jpg'
    'cow'               = Join-Path $brain 'cow_cat_modular_sprite_sheet_1796932472319.jpg'
    'tortoiseshell'     = Join-Path $brain 'tortoiseshell_cat_modular_sprite_sheet_1796932462006.jpg'
    'siamese'           = Join-Path $brain 'siamese_cat_modular_sprite_sheet_v2_1796932488071.jpg'
    'ragdoll'           = Join-Path $brain 'ragdoll_modular_sprite_sheet_closed_1796932486317.jpg'
    'birman'            = Join-Path $brain 'birman_modular_sprite_sheet_v2_1796932495984.jpg'
    'himalayan'         = Join-Path $brain 'himalayan_modular_sprite_sheet_v2_1796932545309.jpg'
    'russian_blue'      = Join-Path $brain 'russian_blue_modular_sprite_sheet_1796932528836.jpg'
    'bombay'            = Join-Path $brain 'bombay_black_cat_modular_sprite_sheet_1796932531153.jpg'
    'turkish_angora'    = Join-Path $brain 'turkish_angora_oddeye_sprite_sheet_v2_1796932556432.jpg'
    'british_shorthair' = Join-Path $brain 'british_shorthair_modular_sprite_sheet_1796932530336.jpg'
    'scottish_fold'     = Join-Path $brain 'scottish_fold_modular_sprite_sheet_closed_1796932562949.jpg'
    'persian'           = Join-Path $brain 'persian_chinchilla_modular_sprite_sheet_v2_1796932557578.jpg'
    'bengal'            = Join-Path $brain 'bengal_modular_sprite_sheet_1796932539132.jpg'
    'sphynx'            = Join-Path $brain 'sphynx_modular_sprite_sheet_v2_1796932586312.jpg'
}

$partNames = @('head', 'head_sleep', 'tail', 'torso', 'leg_front', 'leg_hind')

function Write-IosImageset($breedId, $partName, $srcPng) {
    $setName = "cat_part_${breedId}_${partName}.imageset"
    $setDir = Join-Path $iosAssetsRoot $setName
    New-Item -ItemType Directory -Force -Path $setDir | Out-Null
    Copy-Item $srcPng (Join-Path $setDir "${partName}.png") -Force
    $json = '{"images":[{"filename":"' + $partName + '.png","idiom":"universal"}],"info":{"author":"xcode","version":1}}'
    Set-Content -Path (Join-Path $setDir 'Contents.json') -Value $json -Encoding ASCII
}

# 1. cheese_tabby: 기존 파츠를 breed 디렉터리로도 복사해 20종 일관성 유지
$cheeseWinDir = Join-Path $winPartsRoot 'cheese_tabby'
$cheeseFlDir = Join-Path $flutterPartsRoot 'cheese_tabby'
New-Item -ItemType Directory -Force -Path $cheeseWinDir, $cheeseFlDir | Out-Null
foreach ($p in $partNames) {
    $src = Join-Path $winPartsRoot "$p.png"
    Copy-Item $src (Join-Path $cheeseWinDir "$p.png") -Force
    Copy-Item $src (Join-Path $cheeseFlDir "$p.png") -Force
    Write-IosImageset 'cheese_tabby' $p $src
}
Write-Host "[OK] cheese_tabby (copied existing 6 parts)"

# 2. 19종 신규 시트 슬라이스 및 배포
foreach ($breed in $sheets.Keys) {
    $srcPath = $sheets[$breed]
    if (-not (Test-Path $srcPath)) {
        throw "Missing sprite sheet for ${breed}: $srcPath"
    }
    $winDir = Join-Path $winPartsRoot $breed
    $flDir = Join-Path $flutterPartsRoot $breed
    New-Item -ItemType Directory -Force -Path $winDir, $flDir | Out-Null

    $sheet = [BreedPartExtractor]::RemoveWhiteBgAndClean($srcPath)
    $bw = $sheet.Width
    $bh = $sheet.Height
    $midY = [int]($bh * 0.48)
    $c1 = [int]($bw * 0.37)
    $c2 = [int]($bw * 0.70)
    $r1c1 = [int]($bw * 0.44)
    $r1c2 = [int]($bw * 0.68)

    $ok1 = [BreedPartExtractor]::CropLargestComponentInBox($sheet, 0, 0, $c1, $midY, (Join-Path $winDir 'head.png'), 280, 6)
    $ok2 = [BreedPartExtractor]::CropLargestComponentInBox($sheet, $c1, 0, $c2, $midY, (Join-Path $winDir 'head_sleep.png'), 280, 6)
    $ok3 = [BreedPartExtractor]::CropLargestComponentInBox($sheet, $c2, 0, $bw, $midY, (Join-Path $winDir 'tail.png'), 240, 3)
    $ok4 = [BreedPartExtractor]::CropLargestComponentInBox($sheet, 0, $midY, $r1c1, $bh, (Join-Path $winDir 'torso.png'), 300, 3)
    $ok5 = [BreedPartExtractor]::CropLargestComponentInBox($sheet, $r1c1, $midY, $r1c2, $bh, (Join-Path $winDir 'leg_front.png'), 190, 3)
    $ok6 = [BreedPartExtractor]::CropLargestComponentInBox($sheet, $r1c2, $midY, $bw, $bh, (Join-Path $winDir 'leg_hind.png'), 190, 3)
    $sheet.Dispose()

    if (-not ($ok1 -and $ok2 -and $ok3 -and $ok4 -and $ok5 -and $ok6)) {
        throw "Slice failed for $breed ($ok1,$ok2,$ok3,$ok4,$ok5,$ok6)"
    }

    foreach ($p in $partNames) {
        $src = Join-Path $winDir "$p.png"
        Copy-Item $src (Join-Path $flDir "$p.png") -Force
        Write-IosImageset $breed $p $src
    }
    Write-Host "[OK] $breed (6 parts sliced -> win, flutter, ios)"
}

Write-Host "ALL 20 BREEDS SLICED AND DISTRIBUTED!"
