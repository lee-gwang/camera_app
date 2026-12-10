using System;
using System.Collections.Generic;
using System.Globalization;
using System.Windows;
using System.Windows.Media;

namespace CatCamDesktop
{
    public enum CatBreedGroup
    {
        Tabby,
        Patterned,
        Pointed,
        Solid,
        Specialty
    }

    public enum CatEarStyle { Normal, Folded, Large, Tufted, Round }
    public enum CatBodyStyle { Normal, Fluffy, Chubby, Sleek }
    public enum CatCoatPattern
    {
        Tabby, ClassicSwirl, Tuxedo, Calico, Cow, Tortie, PointMask, Solid, Rosette, Sphynx
    }

    public sealed class CatBreedSpec
    {
        public string Id;
        public string Name;
        public string Tagline;
        public CatBreedGroup Group;
        public Color Fur;
        public Color FurSecondary;
        public Color Muzzle;
        public Color EarInner;
        public Color Nose;
        public Color Cheek;
        public Color EyeLeft;
        public Color EyeRight;
        public CatEarStyle EarStyle;
        public CatBodyStyle BodyStyle;
        public CatCoatPattern Pattern;
        public bool WhitePaws;
        public bool HasRuff;
        public bool HasVBlaze;
        public bool HasBib;
        public bool HasAltRightEar;
        public Color AltRightEarColor;
    }

    public static class CatBreeds
    {
        public static readonly List<CatBreedSpec> All = BuildAll();

        public static string GroupLabel(CatBreedGroup g)
        {
            switch (g)
            {
                case CatBreedGroup.Tabby: return "태비 · 줄무늬";
                case CatBreedGroup.Patterned: return "얼룩 · 바이컬러";
                case CatBreedGroup.Pointed: return "포인트 · 샴계";
                case CatBreedGroup.Solid: return "단색 · 클래식";
                case CatBreedGroup.Specialty: return "개성파 · 특수모";
                default: return "태비";
            }
        }

        public static List<CatBreedSpec> InGroup(CatBreedGroup g)
        {
            var outList = new List<CatBreedSpec>();
            for (int i = 0; i < All.Count; i++)
            {
                if (All[i].Group == g) outList.Add(All[i]);
            }
            return outList;
        }

        public static CatBreedSpec ById(string id)
        {
            if (string.IsNullOrEmpty(id) || string.Equals(id, "classic", StringComparison.OrdinalIgnoreCase))
                return All[0];
            for (int i = 0; i < All.Count; i++)
            {
                if (string.Equals(All[i].Id, id, StringComparison.OrdinalIgnoreCase))
                    return All[i];
            }
            return All[0];
        }

        private static Color C(int r, int g, int b)
        {
            return Color.FromRgb((byte)r, (byte)g, (byte)b);
        }

        private static List<CatBreedSpec> BuildAll()
        {
            var list = new List<CatBreedSpec>();

            // 1. 태비 · 줄무늬
            list.Add(new CatBreedSpec { Id = "cheese_tabby", Name = "치즈 태비", Tagline = "냥캠 기본 오리지널 노랑 줄무늬", Group = CatBreedGroup.Tabby, Fur = C(255, 169, 64), FurSecondary = C(223, 126, 27), Muzzle = C(255, 245, 230), EarInner = C(255, 149, 168), Nose = C(255, 122, 144), Cheek = C(255, 159, 178), EyeLeft = C(21, 27, 36), EyeRight = C(21, 27, 36), Pattern = CatCoatPattern.Tabby, WhitePaws = true });
            list.Add(new CatBreedSpec { Id = "mackerel_tabby", Name = "고등어 태비", Tagline = "은회색 등 줄무늬와 연두빛 눈", Group = CatBreedGroup.Tabby, Fur = C(154, 164, 178), FurSecondary = C(71, 81, 97), Muzzle = C(246, 248, 250), EarInner = C(255, 158, 176), Nose = C(217, 114, 130), Cheek = C(255, 168, 184), EyeLeft = C(107, 203, 119), EyeRight = C(107, 203, 119), Pattern = CatCoatPattern.Tabby, WhitePaws = true });
            list.Add(new CatBreedSpec { Id = "cream_tabby", Name = "크림 태비", Tagline = "부드러운 버터크림빛 순한 줄무늬", Group = CatBreedGroup.Tabby, Fur = C(247, 213, 156), FurSecondary = C(217, 158, 91), Muzzle = C(255, 251, 242), EarInner = C(255, 178, 191), Nose = C(255, 141, 160), Cheek = C(255, 184, 198), EyeLeft = C(217, 138, 43), EyeRight = C(217, 138, 43), Pattern = CatCoatPattern.Tabby, WhitePaws = true });
            list.Add(new CatBreedSpec { Id = "american_shorthair", Name = "아메리칸 쇼트헤어", Tagline = "실버 바탕에 굵은 클래식 소용돌이 무늬", Group = CatBreedGroup.Tabby, Fur = C(197, 204, 214), FurSecondary = C(62, 70, 82), Muzzle = C(244, 246, 249), EarInner = C(255, 163, 181), Nose = C(196, 92, 110), Cheek = C(255, 168, 184), EyeLeft = C(60, 179, 113), EyeRight = C(60, 179, 113), BodyStyle = CatBodyStyle.Chubby, Pattern = CatCoatPattern.ClassicSwirl, WhitePaws = false });

            // 2. 얼룩 · 바이컬러
            list.Add(new CatBreedSpec { Id = "calico", Name = "삼색이", Tagline = "흰 털 위 치즈·검정 패치와 짝짝이 귀", Group = CatBreedGroup.Patterned, Fur = C(253, 251, 247), FurSecondary = C(255, 148, 54), Muzzle = C(45, 51, 61), EarInner = C(255, 157, 176), Nose = C(255, 122, 144), Cheek = C(255, 166, 184), EyeLeft = C(21, 27, 36), EyeRight = C(21, 27, 36), Pattern = CatCoatPattern.Calico, WhitePaws = true, HasAltRightEar = true, AltRightEarColor = C(45, 51, 61) });
            list.Add(new CatBreedSpec { Id = "tuxedo", Name = "턱시도", Tagline = "까만 정장에 하얀 턱받이와 양말", Group = CatBreedGroup.Patterned, Fur = C(39, 45, 56), FurSecondary = C(20, 24, 32), Muzzle = C(255, 255, 255), EarInner = C(84, 94, 110), Nose = C(66, 74, 88), Cheek = C(255, 138, 160), EyeLeft = C(255, 201, 71), EyeRight = C(255, 201, 71), Pattern = CatCoatPattern.Tuxedo, WhitePaws = true, HasBib = true });
            list.Add(new CatBreedSpec { Id = "cow", Name = "젖소 냥이", Tagline = "순백 위 동글동글 먹색 얼룩무늬", Group = CatBreedGroup.Patterned, Fur = C(250, 250, 250), FurSecondary = C(37, 42, 51), Muzzle = C(255, 255, 255), EarInner = C(255, 163, 181), Nose = C(37, 42, 51), Cheek = C(255, 168, 184), EyeLeft = C(21, 27, 36), EyeRight = C(21, 27, 36), Pattern = CatCoatPattern.Cow, WhitePaws = true, HasAltRightEar = true, AltRightEarColor = C(37, 42, 51) });
            list.Add(new CatBreedSpec { Id = "tortoiseshell", Name = "카오스 (거북이)", Tagline = "진한 코코아 털 속 호박·금빛 브린들 얼룩", Group = CatBreedGroup.Patterned, Fur = C(62, 48, 40), FurSecondary = C(227, 139, 41), Muzzle = C(243, 198, 119), EarInner = C(140, 107, 93), Nose = C(46, 34, 29), Cheek = C(230, 138, 110), EyeLeft = C(245, 166, 35), EyeRight = C(245, 166, 35), Pattern = CatCoatPattern.Tortie, WhitePaws = false });

            // 3. 포인트 · 샴계
            list.Add(new CatBreedSpec { Id = "siamese", Name = "샴", Tagline = "우아한 크림 털·다크 씰포인트·사파이어 눈", Group = CatBreedGroup.Pointed, Fur = C(243, 230, 211), FurSecondary = C(74, 52, 40), Muzzle = C(74, 52, 40), EarInner = C(59, 40, 30), Nose = C(44, 29, 22), Cheek = C(201, 157, 136), EyeLeft = C(76, 168, 255), EyeRight = C(76, 168, 255), EarStyle = CatEarStyle.Large, BodyStyle = CatBodyStyle.Sleek, Pattern = CatCoatPattern.PointMask, WhitePaws = false });
            list.Add(new CatBreedSpec { Id = "ragdoll", Name = "랙돌", Tagline = "역V자 흰 무늬와 풍성한 갈기·푸른 눈", Group = CatBreedGroup.Pointed, Fur = C(247, 245, 242), FurSecondary = C(107, 83, 68), Muzzle = C(255, 255, 255), EarInner = C(140, 115, 100), Nose = C(255, 141, 160), Cheek = C(255, 178, 194), EyeLeft = C(79, 168, 255), EyeRight = C(79, 168, 255), BodyStyle = CatBodyStyle.Fluffy, Pattern = CatCoatPattern.PointMask, WhitePaws = true, HasRuff = true, HasVBlaze = true });
            list.Add(new CatBreedSpec { Id = "birman", Name = "버만", Tagline = "샴페인 아이보리 모피에 새하얀 발 장갑", Group = CatBreedGroup.Pointed, Fur = C(245, 234, 216), FurSecondary = C(93, 68, 54), Muzzle = C(255, 255, 255), EarInner = C(112, 85, 71), Nose = C(62, 43, 34), Cheek = C(221, 168, 152), EyeLeft = C(59, 130, 246), EyeRight = C(59, 130, 246), BodyStyle = CatBodyStyle.Fluffy, Pattern = CatCoatPattern.PointMask, WhitePaws = true, HasRuff = true });
            list.Add(new CatBreedSpec { Id = "himalayan", Name = "히말라얀", Tagline = "둥근 복슬 체형에 에스프레소 마스크 포인트", Group = CatBreedGroup.Pointed, Fur = C(253, 248, 238), FurSecondary = C(58, 40, 32), Muzzle = C(58, 40, 32), EarInner = C(43, 28, 22), Nose = C(36, 23, 18), Cheek = C(179, 134, 120), EyeLeft = C(89, 180, 255), EyeRight = C(89, 180, 255), EarStyle = CatEarStyle.Round, BodyStyle = CatBodyStyle.Fluffy, Pattern = CatCoatPattern.PointMask, WhitePaws = false, HasRuff = true });

            // 4. 단색 · 클래식
            list.Add(new CatBreedSpec { Id = "russian_blue", Name = "러시안 블루", Tagline = "은빛 도는 블루그레이 모피와 에메랄드 눈", Group = CatBreedGroup.Solid, Fur = C(109, 123, 141), FurSecondary = C(82, 95, 112), Muzzle = C(139, 153, 171), EarInner = C(158, 135, 153), Nose = C(71, 83, 99), Cheek = C(158, 170, 192), EyeLeft = C(46, 204, 113), EyeRight = C(46, 204, 113), BodyStyle = CatBodyStyle.Sleek, Pattern = CatCoatPattern.Solid, WhitePaws = false });
            list.Add(new CatBreedSpec { Id = "bombay", Name = "봄베이 블랙", Tagline = "작은 흑표범 같은 윤기와 구리빛 금안", Group = CatBreedGroup.Solid, Fur = C(31, 36, 45), FurSecondary = C(18, 21, 27), Muzzle = C(43, 49, 61), EarInner = C(59, 66, 82), Nose = C(17, 19, 24), Cheek = C(71, 78, 94), EyeLeft = C(255, 176, 32), EyeRight = C(255, 176, 32), Pattern = CatCoatPattern.Solid, WhitePaws = false });
            list.Add(new CatBreedSpec { Id = "turkish_angora", Name = "터키시 앙고라 (오드아이)", Tagline = "순백 장모에 파랑·노랑 양쪽 눈이 다른 오드아이", Group = CatBreedGroup.Solid, Fur = C(252, 252, 253), FurSecondary = C(229, 234, 240), Muzzle = C(255, 255, 255), EarInner = C(255, 168, 186), Nose = C(255, 136, 158), Cheek = C(255, 182, 196), EyeLeft = C(59, 158, 255), EyeRight = C(255, 193, 51), BodyStyle = CatBodyStyle.Fluffy, Pattern = CatCoatPattern.Solid, WhitePaws = true, HasRuff = true });
            list.Add(new CatBreedSpec { Id = "british_shorthair", Name = "브리티시 쇼트헤어", Tagline = "통통한 곰돌이 볼살과 호박빛 코퍼 눈", Group = CatBreedGroup.Solid, Fur = C(125, 137, 151), FurSecondary = C(93, 104, 117), Muzzle = C(154, 165, 178), EarInner = C(142, 130, 142), Nose = C(80, 89, 102), Cheek = C(171, 160, 174), EyeLeft = C(230, 126, 34), EyeRight = C(230, 126, 34), EarStyle = CatEarStyle.Round, BodyStyle = CatBodyStyle.Chubby, Pattern = CatCoatPattern.Solid, WhitePaws = false });

            // 5. 개성파 · 특수모
            list.Add(new CatBreedSpec { Id = "scottish_fold", Name = "스코티시 폴드", Tagline = "앞으로 쏙 접힌 작은 귀와 동글동글 얼굴", Group = CatBreedGroup.Specialty, Fur = C(230, 223, 213), FurSecondary = C(181, 170, 155), Muzzle = C(255, 252, 247), EarInner = C(255, 163, 181), Nose = C(255, 136, 158), Cheek = C(255, 181, 194), EyeLeft = C(217, 130, 43), EyeRight = C(217, 130, 43), EarStyle = CatEarStyle.Folded, BodyStyle = CatBodyStyle.Chubby, Pattern = CatCoatPattern.Tabby, WhitePaws = true });
            list.Add(new CatBreedSpec { Id = "persian", Name = "페르시안 친칠라", Tagline = "풍성한 갈기와 은백색 솜사탕 같은 몸매", Group = CatBreedGroup.Specialty, Fur = C(243, 246, 250), FurSecondary = C(188, 197, 209), Muzzle = C(255, 255, 255), EarInner = C(255, 175, 192), Nose = C(229, 115, 136), Cheek = C(255, 181, 196), EyeLeft = C(40, 180, 133), EyeRight = C(40, 180, 133), EarStyle = CatEarStyle.Round, BodyStyle = CatBodyStyle.Fluffy, Pattern = CatCoatPattern.Solid, WhitePaws = true, HasRuff = true });
            list.Add(new CatBreedSpec { Id = "bengal", Name = "뱅갈", Tagline = "황금빛 털 위 야생 표범 로제트 무늬", Group = CatBreedGroup.Specialty, Fur = C(240, 162, 59), FurSecondary = C(92, 51, 20), Muzzle = C(255, 240, 217), EarInner = C(230, 145, 122), Nose = C(196, 92, 70), Cheek = C(232, 154, 132), EyeLeft = C(57, 181, 107), EyeRight = C(57, 181, 107), Pattern = CatCoatPattern.Rosette, WhitePaws = false });
            list.Add(new CatBreedSpec { Id = "sphynx", Name = "스핑크스", Tagline = "매끈한 복숭아 피부·큼직한 귀·주름 포인트", Group = CatBreedGroup.Specialty, Fur = C(242, 207, 194), FurSecondary = C(201, 150, 132), Muzzle = C(251, 231, 223), EarInner = C(232, 152, 152), Nose = C(223, 130, 136), Cheek = C(240, 150, 158), EyeLeft = C(76, 168, 255), EyeRight = C(76, 168, 255), EarStyle = CatEarStyle.Large, BodyStyle = CatBodyStyle.Sleek, Pattern = CatCoatPattern.Sphynx, WhitePaws = false });

            return list;
        }
    }

    /// <summary>
    /// 순수 WPF 벡터(DrawingContext/Geometry)로 20종 품종 × 8가지 활동을 그려내는 렌더러.
    /// </summary>
    public static class VectorCatRenderer
    {
        private static readonly Color InkColor = Color.FromRgb(0x15, 0x1B, 0x24);
        private static readonly Brush InkBrush = FreezeBrush(InkColor);
        private static readonly Brush ToyBrush = FreezeBrush(Color.FromRgb(0x59, 0xA5, 0xFF));
        private static readonly Brush Toy2Brush = FreezeBrush(Color.FromRgb(0x31, 0x82, 0xF6));
        private static readonly Brush WhiteBrush = FreezeBrush(Colors.White);
        private static readonly Pen WhiteOutlinePen = FreezePen(FreezeBrush(Color.FromRgb(0xD0, 0xD7, 0xE2)), 1.2);

        public static void Draw(DrawingContext dc, double width, double height, CatAnimMode mode, string breedId, double tSec, bool hovered)
        {
            if (width <= 0 || height <= 0) return;
            const double viewW = 216.0;
            const double viewH = 136.0;
            double s = Math.Min(width / viewW, height / viewH);
            dc.PushTransform(new TranslateTransform((width - viewW * s) / 2.0, (height - viewH * s) / 2.0));
            dc.PushTransform(new ScaleTransform(s, s));
            if (hovered)
            {
                dc.DrawRoundedRectangle(FreezeBrush(Color.FromArgb(24, 0x31, 0x82, 0xF6)), null, new Rect(4, 4, viewW - 8, viewH - 8), 20, 20);
            }
            dc.PushTransform(new TranslateTransform(-48, -20));

            CatBreedSpec b = CatBreeds.ById(breedId);
            long ms = (long)(tSec * 1000.0);
            switch (mode)
            {
                case CatAnimMode.Sleep: DrawSleep(dc, ms, b); break;
                case CatAnimMode.Walk: DrawWalk(dc, ms, b); break;
                case CatAnimMode.Hospital: DrawHospital(dc, ms, b); break;
                case CatAnimMode.Home: DrawHome(dc, ms, b); break;
                case CatAnimMode.Bath: DrawBath(dc, ms, b); break;
                case CatAnimMode.Eat: DrawEat(dc, ms, b); break;
                case CatAnimMode.Groom: DrawGroom(dc, ms, b); break;
                case CatAnimMode.Play:
                default:
                    DrawPlay(dc, ms, b);
                    break;
            }

            dc.Pop();
            dc.Pop();
            dc.Pop();
        }

        private static Brush B(Color c) { return FreezeBrush(c); }

        private static bool IsVeryBright(Color c)
        {
            return (0.299 * c.R + 0.587 * c.G + 0.114 * c.B) > 220.0;
        }

        private static bool IsVeryDark(Color c)
        {
            return (0.299 * c.R + 0.587 * c.G + 0.114 * c.B) < 55.0;
        }

        private static Color PawColor(CatBreedSpec b)
        {
            if (b.Pattern == CatCoatPattern.PointMask && !b.WhitePaws) return b.FurSecondary;
            if (b.WhitePaws) return b.Pattern == CatCoatPattern.Calico ? Colors.White : b.Muzzle;
            return b.Fur;
        }

        private static Color TailColor(CatBreedSpec b)
        {
            if (b.Pattern == CatCoatPattern.PointMask || b.Pattern == CatCoatPattern.Calico || b.Pattern == CatCoatPattern.Cow)
                return b.FurSecondary;
            return b.Fur;
        }

        private static void DrawTorsoMarkings(DrawingContext dc, CatBreedSpec b, bool compact)
        {
            switch (b.Pattern)
            {
                case CatCoatPattern.Tabby:
                    Stroke(dc, "M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0", b.FurSecondary, 3);
                    break;
                case CatCoatPattern.ClassicSwirl:
                    Stroke(dc, "M148,103 q10,-8 20,0 M170,99 q10,-8 20,0", b.FurSecondary, 3.6);
                    dc.DrawEllipse(null, FreezePen(B(b.FurSecondary), 3.2), new Point(175, 121), 17, 13);
                    dc.DrawEllipse(B(b.FurSecondary), null, new Point(175, 121), 5, 5);
                    break;
                case CatCoatPattern.Tuxedo:
                    if (b.HasBib) Oval(dc, 128, 104, 154, 136, b.Muzzle);
                    break;
                case CatCoatPattern.Calico:
                    Oval(dc, 156, 95, 194, 124, b.FurSecondary);
                    Oval(dc, 176, 110, 212, 138, b.Muzzle);
                    Oval(dc, 142, 112, 166, 130, b.FurSecondary);
                    break;
                case CatCoatPattern.Cow:
                    Oval(dc, 152, 98, 182, 126, b.FurSecondary);
                    Oval(dc, 184, 108, 210, 132, b.FurSecondary);
                    dc.DrawEllipse(B(b.FurSecondary), null, new Point(146, 125), 7, 7);
                    break;
                case CatCoatPattern.Tortie:
                    Oval(dc, 150, 102, 166, 115, b.FurSecondary);
                    Oval(dc, 175, 98, 194, 114, b.FurSecondary);
                    Oval(dc, 162, 120, 180, 134, b.FurSecondary);
                    Oval(dc, 190, 118, 206, 131, b.FurSecondary);
                    dc.DrawEllipse(B(b.Muzzle), null, new Point(170, 110), 4.5, 4.5);
                    break;
                case CatCoatPattern.Rosette:
                    double[] xs = new double[] { 154, 174, 192, 164, 183 };
                    double[] ys = new double[] { 112, 106, 116, 126, 128 };
                    Brush spotInner = B(Color.FromRgb(0xD6, 0x82, 0x27));
                    for (int i = 0; i < 5; i++)
                    {
                        dc.DrawEllipse(B(b.FurSecondary), null, new Point(xs[i], ys[i]), 6.2, 6.2);
                        dc.DrawEllipse(spotInner, null, new Point(xs[i], ys[i]), 3.2, 3.2);
                    }
                    break;
                case CatCoatPattern.Sphynx:
                    Color wCol = Color.FromArgb(140, b.FurSecondary.R, b.FurSecondary.G, b.FurSecondary.B);
                    Stroke(dc, "M146,102 q10,4 20,0 M152,110 q12,4 24,0 M182,102 q8,4 16,0", wCol, 1.6);
                    break;
                case CatCoatPattern.PointMask:
                case CatCoatPattern.Solid:
                    if (b.Id == "persian")
                    {
                        Stroke(dc, "M152,102 q10,-4 20,0 M174,100 q10,-4 20,0", b.FurSecondary, 2.2);
                    }
                    if (b.HasRuff)
                    {
                        Color rc = (b.Pattern == CatCoatPattern.PointMask && b.Muzzle == b.FurSecondary)
                            ? Color.FromRgb(0xFF, 0xF8, 0xEE)
                            : b.Muzzle;
                        if (compact) Oval(dc, 126, 104, 156, 136, rc);
                        else Oval(dc, 124, 102, 158, 138, rc);
                    }
                    break;
            }
        }

        private static void DrawTail(DrawingContext dc, CatBreedSpec b, string normalD, string strokeD, double strokeBaseWidth)
        {
            Color tc = TailColor(b);
            if (b.BodyStyle == CatBodyStyle.Fluffy)
            {
                Stroke(dc, strokeD, tc, strokeBaseWidth);
            }
            else if (b.BodyStyle == CatBodyStyle.Sleek)
            {
                Stroke(dc, strokeD, tc, strokeBaseWidth * 0.48);
            }
            else
            {
                Fill(dc, normalD, tc);
            }
        }

        private static void DrawPlay(DrawingContext dc, long ms, CatBreedSpec b)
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

            Brush sh = FreezeBrush(Color.FromArgb(42, 25, 31, 40));
            dc.DrawEllipse(sh, null, new Point(168, 145.5), 60, 5.5);
            dc.DrawEllipse(sh, null, new Point(ballX, 146), 9, 3);

            dc.PushTransform(new RotateTransform(wand, 62, 30));
            Stroke(dc, "M56,28 L68,38", Color.FromRgb(0x8B, 0x95, 0xA1), 3.2);
            dc.DrawEllipse(Toy2Brush, null, new Point(56, 28), 2.8, 2.8);
            dc.DrawLine(FreezePen(FreezeBrush(Color.FromArgb(210, 180, 190, 205)), 1.3), new Point(68, 38), new Point(72, 58));
            dc.PushTransform(new TranslateTransform(72, 62));
            OvalAt(dc, -5, 6, 4, 10.5, Color.FromRgb(0xFF, 0x7E, 0x95), 20);
            OvalAt(dc, 5, 6, 4, 10.5, Color.FromRgb(0x59, 0xA5, 0xFF), -20);
            OvalAt(dc, 0, 7.5, 3.5, 11.5, Color.FromRgb(0xFF, 0xC2, 0x47), 0);
            dc.DrawEllipse(FreezeBrush(Color.FromRgb(0xFF, 0xC2, 0x47)), null, new Point(0, -1), 3.8, 3.8);
            dc.Pop();
            dc.Pop();

            dc.PushTransform(new RotateTransform(tail, 208, 128));
            DrawTail(dc, b, "M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z", "M205,123 C232,118 240,94 230,78", 14);
            dc.Pop();

            dc.PushTransform(new TranslateTransform(0, wiggle));
            double tl = b.BodyStyle == CatBodyStyle.Chubby || b.BodyStyle == CatBodyStyle.Fluffy ? 124 : (b.BodyStyle == CatBodyStyle.Sleek ? 132 : 128);
            double tt = b.BodyStyle == CatBodyStyle.Chubby ? 90 : (b.BodyStyle == CatBodyStyle.Fluffy ? 92 : (b.BodyStyle == CatBodyStyle.Sleek ? 97 : 94));
            double tr = b.BodyStyle == CatBodyStyle.Chubby ? 220 : (b.BodyStyle == CatBodyStyle.Fluffy ? 219 : (b.BodyStyle == CatBodyStyle.Sleek ? 212 : 216));
            double tb = b.BodyStyle == CatBodyStyle.Sleek ? 145 : 147;
            Oval(dc, tl, tt, tr, tb, b.Fur, IsVeryBright(b.Fur));
            DrawTorsoMarkings(dc, b, false);
            Oval(dc, 182, 134, 210, 146, PawColor(b));
            Oval(dc, 137, 134, 159, 146, PawColor(b));
            dc.Pop();

            dc.PushTransform(new RotateTransform(paw, 128, 112));
            Color armC = b.Pattern == CatCoatPattern.PointMask ? b.FurSecondary : b.Fur;
            dc.DrawRoundedRectangle(B(armC), null, new Rect(120, 108, 15, 34), 7.5, 7.5);
            Oval(dc, 118.5, 134, 136.5, 146, PawColor(b));
            dc.Pop();

            DrawHead(dc, b, 122, 100, head, pupilX, pupilY, false, Color.FromArgb(220, 120, 130, 145), false);

            dc.PushTransform(new TranslateTransform(ballX, 145));
            dc.PushTransform(new RotateTransform(ballSpin));
            dc.DrawEllipse(ToyBrush, null, new Point(0, -9), 9, 9);
            Stroke(dc, "M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1", Color.FromRgb(0x25, 0x63, 0xEB), 1.4);
            dc.Pop();
            dc.Pop();
        }

        private static void DrawSleep(DrawingContext dc, long ms, CatBreedSpec b)
        {
            double breath = PingPong(ms, 3200, 0, 1);
            double tail = PingPong(ms, 3800, -24, -15);
            double zFloat = (ms % 2800) / 2800.0;

            dc.DrawEllipse(FreezeBrush(Color.FromArgb(45, 20, 26, 36)), null, new Point(162, 144.5), 82, 7.5);
            Oval(dc, 84, 128, 240, 150, Color.FromRgb(0xCF, 0xD9, 0xE6));
            Oval(dc, 91, 126, 233, 145, Color.FromRgb(0xEB, 0xF1, 0xF8));

            dc.PushTransform(new RotateTransform(tail, 206, 132));
            DrawTail(dc, b, "M204,132 C232,130 240,108 228,94 C224,89 218,93 221,98 C227,108 221,121 202,124 Z", "M203,128 C230,126 238,108 228,94", 13);
            dc.Pop();

            Oval(dc, 124, 98 - breath * 2.8, 218, 143, b.Fur, IsVeryBright(b.Fur));
            DrawTorsoMarkings(dc, b, true);
            Oval(dc, 108, 131, 130, 142, PawColor(b));
            Oval(dc, 132, 132, 152, 142, PawColor(b));

            dc.PushTransform(new TranslateTransform(4, 10 - breath * 1.0));
            DrawHead(dc, b, 122, 100, -7, 0, 0, true, Color.FromArgb(200, 140, 150, 165), false);
            double bubR = 2.4 + breath * 3.6;
            double bx = 104.0 - breath * 2.0;
            double by = 99.0 - breath * 1.5;
            dc.DrawEllipse(FreezeBrush(Color.FromArgb(135, 210, 234, 255)), FreezePen(FreezeBrush(Color.FromArgb(210, 255, 255, 255)), 1.1), new Point(bx, by), bubR, bubR);
            dc.DrawEllipse(WhiteBrush, null, new Point(bx - bubR * 0.32, by - bubR * 0.32), 1.1, 1.1);
            dc.Pop();

            double z1Y = 58 - zFloat * 14;
            byte z1A = (byte)Math.Max(40, Math.Min(230, (int)((1 - Math.Abs(zFloat * 2 - 1)) * 230)));
            Stroke(dc, string.Format(CultureInfo.InvariantCulture, "M158,{0} h9 l-9,9 h9", z1Y), Color.FromArgb(z1A, 107, 124, 255), 2.3);
            double z2P = ((ms + 1400) % 2800) / 2800.0;
            double z2Y = 46 - z2P * 12;
            byte z2A = (byte)Math.Max(30, Math.Min(210, (int)((1 - Math.Abs(z2P * 2 - 1)) * 210)));
            Stroke(dc, string.Format(CultureInfo.InvariantCulture, "M174,{0} h6.5 l-6.5,6.5 h6.5", z2Y), Color.FromArgb(z2A, 120, 165, 255), 1.9);
        }

        private static void DrawWalk(DrawingContext dc, long ms, CatBreedSpec b)
        {
            double phase = ((ms % 860) / 860.0) * 2 * Math.PI;
            double swing = Math.Sin(phase) * 21.0;
            double bob = -Math.Abs(Math.Sin(phase)) * 4.0;
            double tail = PingPong(ms, 860, 6, 18);

            dc.DrawEllipse(FreezeBrush(Color.FromArgb(40, 25, 31, 40)), null, new Point(166, 146), 56, 4);
            OvalAt(dc, 92 + ((ms / 18) % 145), 145, 4.5, 2.2, Color.FromRgb(0x2E, 0xB8, 0x75), -15);
            OvalAt(dc, 92 + (((ms + 1300) / 18) % 145), 147, 3.8, 1.9, Color.FromRgb(0x5C, 0xD6, 0x99), 12);

            DrawWalkLeg(dc, b, 140, 122 + bob, swing, true);
            DrawWalkLeg(dc, b, 186, 122 + bob, -swing, true);

            dc.PushTransform(new TranslateTransform(0, bob));
            dc.PushTransform(new RotateTransform(tail, 204, 112));
            DrawTail(dc, b, "M202,114 C224,104 236,74 226,55 C222,49 215,53 218,60 C224,74 216,96 200,104 Z", "M202,110 C224,102 234,74 224,56", 13);
            dc.Pop();
            dc.Pop();

            dc.PushTransform(new TranslateTransform(0, bob));
            Oval(dc, 126, 92, 212, 136, b.Fur, IsVeryBright(b.Fur));
            DrawTorsoMarkings(dc, b, true);
            Stroke(dc, "M134,98 C132,114 136,126 146,132 M148,94 C150,112 148,124 144,132", Color.FromRgb(0x2E, 0xB8, 0x75), 3.6);
            dc.DrawEllipse(FreezeBrush(Color.FromRgb(0xFF, 0xC2, 0x33)), null, new Point(131, 118), 3.6, 3.6);
            dc.DrawEllipse(FreezeBrush(Color.FromRgb(0xB8, 0x74, 0x00)), null, new Point(131, 118.5), 1.1, 1.1);
            dc.Pop();

            DrawWalkLeg(dc, b, 128, 122 + bob, -swing, false);
            DrawWalkLeg(dc, b, 196, 122 + bob, swing, false);

            dc.PushTransform(new TranslateTransform(0, bob * 0.85));
            DrawHead(dc, b, 122, 98, 3, -1.6, -1.2, false, Color.FromArgb(220, 120, 130, 145), false);
            dc.Pop();

            double bx = 68 + Math.Sin(ms / 360.0) * 5.0;
            double by = 62 + Math.Cos(ms / 280.0) * 6.0;
            double flap = 0.42 + PingPong(ms, 240, 0, 0.58);
            dc.PushTransform(new TranslateTransform(bx, by));
            dc.PushTransform(new ScaleTransform(flap, 1));
            Brush wGold = FreezeBrush(Color.FromRgb(0xFF, 0xC8, 0x3D));
            Brush wPink = FreezeBrush(Color.FromRgb(0xFF, 0x7E, 0x95));
            dc.DrawEllipse(wGold, null, new Point(-4, -2.5), 4, 4.5);
            dc.DrawEllipse(wGold, null, new Point(4, -2.5), 4, 4.5);
            dc.DrawEllipse(wPink, null, new Point(-3, 3.25), 3, 3.25);
            dc.DrawEllipse(wPink, null, new Point(3, 3.25), 3, 3.25);
            dc.Pop();
            dc.Pop();
        }

        private static void DrawWalkLeg(DrawingContext dc, CatBreedSpec b, double x, double y, double angle, bool dark)
        {
            Color legCol = dark
                ? Color.FromRgb((byte)(b.Fur.R * 0.84), (byte)(b.Fur.G * 0.84), (byte)(b.Fur.B * 0.84))
                : (b.Pattern == CatCoatPattern.PointMask ? b.FurSecondary : b.Fur);
            dc.PushTransform(new RotateTransform(angle, x + 5.5, y));
            dc.DrawRoundedRectangle(B(legCol), null, new Rect(x, y, 11, 23), 5.5, 5.5);
            Oval(dc, x - 1, y + 18, x + 12, y + 25, PawColor(b));
            dc.Pop();
        }

        private static void DrawHospital(DrawingContext dc, long ms, CatBreedSpec b)
        {
            double tail = PingPong(ms, 2600, -12, 2);
            double head = PingPong(ms, 3000, -2.5, 3.5);
            double pupilX = PingPong(ms, 3000, -1.8, 1.5);
            long blinkC = ms % 2800;
            bool blink = blinkC >= 2620 && blinkC <= 2780;
            double heartPulse = PingPong(ms, 1200, 0.9, 1.14);
            double heartBob = PingPong(ms, 1800, -3, 3);

            Brush sh = FreezeBrush(Color.FromArgb(42, 25, 31, 40));
            dc.DrawEllipse(sh, null, new Point(168, 145.5), 50, 4.5);
            dc.DrawEllipse(sh, null, new Point(75, 145.5), 17, 3.5);

            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0xD0, 0xD8, 0xE4)), null, new Rect(69, 112, 12, 8), 3, 3);
            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0xF2, 0xF5, 0xFA)), null, new Rect(59, 117, 32, 27), 6, 6);
            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0xDC, 0xE3, 0xEE)), null, new Rect(59, 136, 32, 8), 5, 5);
            Brush red = FreezeBrush(Color.FromRgb(0xF0, 0x44, 0x52));
            dc.DrawRoundedRectangle(red, null, new Rect(73, 123.5, 4, 13), 1.5, 1.5);
            dc.DrawRoundedRectangle(red, null, new Rect(68.5, 128, 13, 4), 1.5, 1.5);

            dc.PushTransform(new RotateTransform(tail, 198, 134));
            Fill(dc, "M196,134 C222,132 228,112 218,98 C214,93 208,97 211,102 C217,112 211,124 194,126 Z", TailColor(b));
            dc.Pop();

            Oval(dc, 126, 98, 202, 146, b.Fur, IsVeryBright(b.Fur));
            Oval(dc, 140, 108, 174, 142, b.Muzzle);
            Oval(dc, 124, 135, 143, 146, PawColor(b));
            Oval(dc, 146, 135, 165, 146, PawColor(b));

            dc.PushTransform(new RotateTransform(head, 126, 98));
            Oval(dc, 82, 54, 170, 122, Color.FromArgb(115, 196, 224, 255));
            dc.DrawEllipse(null, FreezePen(FreezeBrush(Color.FromArgb(190, 106, 174, 255)), 1.8), new Point(126, 88), 44, 34);
            dc.Pop();

            DrawHead(dc, b, 126, 98, head, pupilX, -0.8, blink, Color.FromArgb(200, 135, 148, 165), true);

            dc.PushTransform(new RotateTransform(head, 126, 98));
            Fill(dc, "M90,98 C100,122 150,122 160,98 L149,104 C139,116 111,116 101,104 Z", Color.FromArgb(165, 225, 240, 255));
            Stroke(dc, "M90,98 C100,122 150,122 160,98", Color.FromArgb(210, 96, 168, 255), 1.6);
            dc.Pop();

            dc.PushTransform(new TranslateTransform(172, 52 + heartBob));
            dc.PushTransform(new ScaleTransform(heartPulse, heartPulse));
            Fill(dc, "M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z", Color.FromRgb(0xF0, 0x44, 0x52));
            dc.Pop();
            dc.Pop();
        }

        private static void DrawHome(DrawingContext dc, long ms, CatBreedSpec b)
        {
            double tail = PingPong(ms, 2800, -7, 8);
            double pomSwing = PingPong(ms, 2200, -10, 10);
            long bc = ms % 3200;
            bool blink = bc >= 2950 && bc <= 3140;
            double pupilX = PingPong(ms, 3400, -1.5, 1.5);

            dc.DrawEllipse(FreezeBrush(Color.FromArgb(40, 25, 31, 40)), null, new Point(163, 147), 73, 5);
            Brush woodLight = FreezeBrush(Color.FromRgb(0xD6, 0xA8, 0x7C));
            Brush woodMid = FreezeBrush(Color.FromRgb(0xC4, 0x92, 0x63));
            Brush creamTop = FreezeBrush(Color.FromRgb(0xF5, 0xEB, 0xDC));

            dc.DrawRoundedRectangle(woodLight, null, new Rect(94, 134, 140, 14), 6, 6);
            dc.DrawRoundedRectangle(creamTop, null, new Rect(94, 134, 140, 5), 4, 4);
            dc.DrawRoundedRectangle(woodMid, null, new Rect(116, 108, 13, 28), 3, 3);
            dc.DrawRoundedRectangle(woodMid, null, new Rect(196, 108, 13, 28), 3, 3);
            Pen ropePen = FreezePen(FreezeBrush(Color.FromRgb(0x9E, 0x70, 0x47)), 1.6);
            for (double sy = 113; sy <= 131; sy += 6)
            {
                dc.DrawLine(ropePen, new Point(117, sy), new Point(128, sy));
                dc.DrawLine(ropePen, new Point(197, sy), new Point(208, sy));
            }
            dc.DrawRoundedRectangle(woodLight, null, new Rect(98, 99, 136, 12), 5.5, 5.5);
            dc.DrawRoundedRectangle(creamTop, null, new Rect(98, 96, 136, 7), 4, 4);

            dc.PushTransform(new RotateTransform(pomSwing, 224, 110));
            dc.DrawLine(FreezePen(FreezeBrush(Color.FromRgb(0x9C, 0xA3, 0xAF)), 1.4), new Point(224, 110), new Point(224, 128));
            dc.DrawEllipse(ToyBrush, null, new Point(224, 131), 5.5, 5.5);
            dc.Pop();

            dc.PushTransform(new RotateTransform(tail, 206, 94));
            Fill(dc, "M204,94 C228,96 234,116 226,128 C223,133 217,129 219,124 C224,114 218,103 202,102 Z", TailColor(b));
            dc.Pop();

            dc.PushTransform(new TranslateTransform(0, -37));
            Oval(dc, 126, 95, 214, 139, b.Fur, IsVeryBright(b.Fur));
            DrawTorsoMarkings(dc, b, true);
            Oval(dc, 133, 127, 152, 139, PawColor(b));
            Oval(dc, 154, 127, 173, 139, PawColor(b));
            dc.Pop();

            dc.PushTransform(new TranslateTransform(2, -35));
            DrawHead(dc, b, 122, 98, PingPong(ms, 3400, -2.5, 2.5), pupilX, 0, blink, Color.FromArgb(210, 120, 130, 145), false);
            dc.Pop();
        }

        private static void DrawBath(DrawingContext dc, long ms, CatBreedSpec b)
        {
            double headBob = PingPong(ms, 1600, -2.0, 2.0);
            double headTilt = PingPong(ms, 1800, -4.0, 4.0);
            double duckBob = PingPong(ms, 1400, -1.8, 1.8);
            double pupilX = PingPong(ms, 2200, -1.4, 1.4);

            dc.DrawEllipse(FreezeBrush(Color.FromArgb(40, 25, 31, 40)), null, new Point(163, 146.5), 69, 5.5);
            Stroke(dc, "M62,38 L78,38 L88,48", Color.FromRgb(0x94, 0xA3, 0xB8), 4.0);
            dc.PushTransform(new TranslateTransform(90, 50));
            dc.PushTransform(new RotateTransform(-32));
            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0xCB, 0xD5, 0xE1)), null, new Rect(-9, -4, 18, 9), 4, 4);
            dc.Pop();
            dc.Pop();

            for (int i = 0; i < 4; i++)
            {
                double cyc = ((ms + i * 175) % 700) / 700.0;
                double dx = 94.0 + i * 7.5 + cyc * 14.0;
                double dy = 56.0 + cyc * 44.0;
                byte a = (byte)Math.Max(40, Math.Min(210, (int)((1 - cyc) * 210)));
                dc.DrawEllipse(FreezeBrush(Color.FromArgb(a, 96, 185, 255)), null, new Point(dx, dy), 1.5, 2.75);
            }

            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0x5F, 0xA8, 0xF5)), null, new Rect(104, 98, 120, 28), 14, 14);
            Oval(dc, 126, 76, 198, 122, b.Fur, IsVeryBright(b.Fur));

            Pen foamPen = FreezePen(FreezeBrush(Color.FromRgb(0x93, 0xC5, 0xFD)), 1.2);
            dc.PushTransform(new TranslateTransform(4, -12 + headBob));
            DrawHead(dc, b, 124, 96, headTilt, pupilX, -0.6, (ms % 2600) > 2400, Color.FromArgb(210, 120, 130, 145), false);
            dc.PushTransform(new RotateTransform(headTilt, 124, 96));
            dc.DrawEllipse(WhiteBrush, foamPen, new Point(116, 62), 6.2, 6.2);
            dc.DrawEllipse(WhiteBrush, foamPen, new Point(124, 58), 6.2, 6.2);
            dc.DrawEllipse(WhiteBrush, foamPen, new Point(132, 62), 6.2, 6.2);
            dc.Pop();
            dc.Pop();

            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0x8C, 0xC4, 0xFF)), null, new Rect(100, 104, 128, 42), 18, 18);
            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0xF8, 0xFA, 0xFC)), FreezePen(FreezeBrush(Color.FromRgb(0xBF, 0xDB, 0xFE)), 1.4), new Rect(96, 99, 136, 11), 6, 6);

            double[] fx = new double[] { 112, 126, 142, 158, 172, 186 };
            double[] fy = new double[] { 101, 99, 101, 98, 101, 99 };
            for (int i = 0; i < 6; i++)
            {
                dc.DrawEllipse(WhiteBrush, foamPen, new Point(fx[i], fy[i]), 7.2, 7.2);
            }

            dc.PushTransform(new TranslateTransform(206, 95 + duckBob));
            Brush duckYellow = FreezeBrush(Color.FromRgb(0xFF, 0xD4, 0x3B));
            dc.DrawEllipse(duckYellow, null, new Point(0, 1.5), 8, 4.5);
            dc.DrawEllipse(duckYellow, null, new Point(-4, -5), 4.5, 4.5);
            Fill(dc, "M-8,-5 l-4,1.5 l4,1.5 z", Color.FromRgb(0xFF, 0x88, 0x11));
            dc.DrawEllipse(InkBrush, null, new Point(-5.5, -5.8), 1.0, 1.0);
            dc.Pop();
        }

        private static void DrawEat(DrawingContext dc, long ms, CatBreedSpec b)
        {
            double nod = PingPong(ms, 700, -4.0, 4.5);
            double tail = PingPong(ms, 1300, -8, 16);
            double bob = PingPong(ms, 700, 0, 1.8);

            Brush sh = FreezeBrush(Color.FromArgb(40, 25, 31, 40));
            dc.DrawEllipse(sh, null, new Point(171, 145.5), 53, 4.5);
            dc.DrawEllipse(sh, null, new Point(92, 145), 26, 4);

            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0xE2, 0xE8, 0xF0)), null, new Rect(66, 128, 24, 12), 5, 5);
            Oval(dc, 69, 127, 87, 133, Color.FromRgb(0x93, 0xC5, 0xFD));
            Oval(dc, 86, 128, 112, 137, Color.FromRgb(0xD9, 0x8A, 0x3C));
            dc.DrawRoundedRectangle(ToyBrush, null, new Rect(82, 133, 34, 13), 6, 6);
            dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0x93, 0xC5, 0xFD)), null, new Rect(84, 132, 30, 5), 3, 3);

            dc.PushTransform(new RotateTransform(tail, 206, 128));
            DrawTail(dc, b, "M204,128 C234,124 242,96 230,78 C226,72 220,76 224,82 C232,96 224,114 202,118 Z", "M203,124 C230,120 238,94 228,78", 13);
            dc.Pop();

            Oval(dc, 128, 98 + bob, 214, 145, b.Fur, IsVeryBright(b.Fur));
            DrawTorsoMarkings(dc, b, true);
            Oval(dc, 132, 134, 154, 146, PawColor(b));
            Oval(dc, 180, 134, 206, 146, PawColor(b));

            dc.PushTransform(new TranslateTransform(-6, 14 + nod * 0.4));
            DrawHead(dc, b, 122, 100, -12 + nod, -1.5, 1.5, true, Color.FromArgb(210, 120, 130, 145), false);
            dc.Pop();

            double hY = 62.0 - ((ms % 1600) / 1600.0) * 14.0;
            dc.PushTransform(new TranslateTransform(154, hY));
            dc.PushTransform(new ScaleTransform(0.8, 0.8));
            Fill(dc, "M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z", Color.FromRgb(0xFF, 0x7A, 0x90));
            dc.Pop();
            dc.Pop();
        }

        private static void DrawGroom(DrawingContext dc, long ms, CatBreedSpec b)
        {
            double headRot = PingPong(ms, 1200, -9, -1);
            double pawRub = PingPong(ms, 1200, 108, 130);
            double tail = PingPong(ms, 2600, -10, 8);

            dc.DrawEllipse(FreezeBrush(Color.FromArgb(40, 25, 31, 40)), null, new Point(163, 146), 65, 6);
            Oval(dc, 104, 130, 224, 150, Color.FromRgb(0xFF, 0xE4, 0xC4));
            Oval(dc, 112, 128, 216, 145, Color.FromRgb(0xFF, 0xF3, 0xE4));

            dc.PushTransform(new RotateTransform(tail, 198, 132));
            Fill(dc, "M196,132 C222,128 228,108 218,95 C214,90 208,94 211,99 C217,108 211,120 194,124 Z", TailColor(b));
            dc.Pop();

            Oval(dc, 126, 94, 204, 143, b.Fur, IsVeryBright(b.Fur));
            DrawTorsoMarkings(dc, b, true);
            Oval(dc, 144, 132, 166, 143, PawColor(b));
            Oval(dc, 176, 132, 200, 143, PawColor(b));

            dc.PushTransform(new TranslateTransform(4, 2));
            DrawHead(dc, b, 124, 98, headRot, -1, 0, true, Color.FromArgb(210, 120, 130, 145), false);
            dc.Pop();

            dc.PushTransform(new RotateTransform(pawRub, 122, 118));
            Color armC = b.Pattern == CatCoatPattern.PointMask ? b.FurSecondary : b.Fur;
            dc.DrawRoundedRectangle(B(armC), null, new Rect(116, 114, 12, 30), 6, 6);
            Oval(dc, 114.5, 138, 129.5, 148, PawColor(b), IsVeryBright(PawColor(b)));
            dc.Pop();
        }

        private static void DrawHead(
            DrawingContext dc,
            CatBreedSpec b,
            double pivotX, double pivotY, double rot,
            double pupilX, double pupilY,
            bool closedEyes, Color whiskerColor, bool hasBandage)
        {
            Color leftEar = (b.Pattern == CatCoatPattern.Calico || b.Pattern == CatCoatPattern.PointMask) ? b.FurSecondary : b.Fur;
            Color rightEar = b.HasAltRightEar ? b.AltRightEarColor : (b.Pattern == CatCoatPattern.PointMask ? b.FurSecondary : b.Fur);

            dc.PushTransform(new RotateTransform(rot, pivotX, pivotY));

            switch (b.EarStyle)
            {
                case CatEarStyle.Folded:
                    Fill(dc, "M96,80 C94,64 106,62 118,71 Z", leftEar);
                    Fill(dc, "M130,71 C142,62 154,64 152,80 Z", rightEar);
                    break;
                case CatEarStyle.Large:
                    Fill(dc, "M97,79 L98,46 L120,69 Z", leftEar);
                    Fill(dc, "M102,73 L103,53 L114,68 Z", b.EarInner);
                    Fill(dc, "M128,69 L150,46 L151,79 Z", rightEar);
                    Fill(dc, "M134,68 L145,53 L146,73 Z", b.EarInner);
                    break;
                case CatEarStyle.Tufted:
                    Fill(dc, "M100,78 L102,48 L120,70 Z", leftEar);
                    Fill(dc, "M104,72 L105,56 L114,68 Z", b.EarInner);
                    Stroke(dc, "M102,48 l-3,-5 M102,48 l2,-6", leftEar, 2.0);
                    Fill(dc, "M128,70 L146,48 L148,78 Z", rightEar);
                    Fill(dc, "M134,68 L143,56 L144,72 Z", b.EarInner);
                    Stroke(dc, "M146,48 l3,-5 M146,48 l-2,-6", rightEar, 2.0);
                    break;
                case CatEarStyle.Round:
                    Fill(dc, "M100,77 C99,57 107,51 119,69 Z", leftEar);
                    Fill(dc, "M104,72 C104,61 109,58 115,69 Z", b.EarInner);
                    Fill(dc, "M129,69 C141,51 149,57 148,77 Z", rightEar);
                    Fill(dc, "M133,69 C139,58 144,61 144,72 Z", b.EarInner);
                    break;
                case CatEarStyle.Normal:
                default:
                    Fill(dc, "M100,78 L104,52 L120,70 Z", leftEar);
                    Fill(dc, "M104,72 L106,59 L114,68 Z", b.EarInner);
                    Fill(dc, "M134,70 L148,52 L148,78 Z", rightEar);
                    Fill(dc, "M138,68 L146,59 L145,72 Z", b.EarInner);
                    break;
            }

            double hl = b.BodyStyle == CatBodyStyle.Chubby ? 90 : (b.BodyStyle == CatBodyStyle.Fluffy ? 91 : (b.BodyStyle == CatBodyStyle.Sleek ? 96 : 94));
            double ht = b.BodyStyle == CatBodyStyle.Chubby ? 64 : (b.BodyStyle == CatBodyStyle.Sleek ? 66 : 65);
            double hr = b.BodyStyle == CatBodyStyle.Chubby ? 158 : (b.BodyStyle == CatBodyStyle.Fluffy ? 157 : (b.BodyStyle == CatBodyStyle.Sleek ? 152 : 154));
            double hb = (b.BodyStyle == CatBodyStyle.Chubby || b.BodyStyle == CatBodyStyle.Fluffy) ? 117 : (b.BodyStyle == CatBodyStyle.Sleek ? 114 : 115);
            Oval(dc, hl, ht, hr, hb, b.Fur, IsVeryBright(b.Fur));

            if (b.HasRuff)
            {
                Color rc = (b.Pattern == CatCoatPattern.PointMask && b.Muzzle == b.FurSecondary) ? Color.FromRgb(0xFF, 0xF8, 0xEE) : b.Muzzle;
                Oval(dc, 96, 98, 152, 120, rc);
            }

            switch (b.Pattern)
            {
                case CatCoatPattern.Tabby:
                case CatCoatPattern.ClassicSwirl:
                    Stroke(dc, "M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10", b.FurSecondary, 2.8);
                    break;
                case CatCoatPattern.Calico:
                    Oval(dc, 97, 67, 122, 87, b.FurSecondary);
                    Oval(dc, 127, 67, 150, 86, b.Muzzle);
                    break;
                case CatCoatPattern.Cow:
                    Oval(dc, 124, 66, 151, 88, b.FurSecondary);
                    break;
                case CatCoatPattern.Tortie:
                    Oval(dc, 103, 70, 122, 83, b.FurSecondary);
                    dc.DrawEllipse(B(b.Muzzle), null, new Point(138, 76), 5, 5);
                    break;
                case CatCoatPattern.Rosette:
                    Stroke(dc, "M114,68 q3,5 0,9 M124,67 v9 M134,68 q-3,5 0,9", b.FurSecondary, 2.5);
                    dc.DrawEllipse(B(b.FurSecondary), null, new Point(104, 78), 3, 3);
                    dc.DrawEllipse(B(b.FurSecondary), null, new Point(144, 78), 3, 3);
                    break;
                case CatCoatPattern.PointMask:
                    Oval(dc, 101, 76, 147, 108, b.FurSecondary);
                    if (b.HasVBlaze) Fill(dc, "M124,78 L107,108 L141,108 Z", b.Muzzle);
                    break;
                case CatCoatPattern.Sphynx:
                    Color wCol = Color.FromArgb(153, b.FurSecondary.R, b.FurSecondary.G, b.FurSecondary.B);
                    Stroke(dc, "M116,71 q8,3 16,0 M114,75 q10,3 20,0", wCol, 1.4);
                    break;
                default:
                    if (b.Id == "persian")
                    {
                        Stroke(dc, "M114,68 q3,4 0,7 M124,67 v7 M134,68 q-3,4 0,7", b.FurSecondary, 2.2);
                    }
                    break;
            }

            if (hasBandage)
            {
                dc.PushTransform(new RotateTransform(14, 139, 73));
                dc.DrawRoundedRectangle(FreezeBrush(Color.FromRgb(0xFF, 0xFA, 0xF5)), null, new Rect(132, 70, 14, 6), 3, 3);
                dc.DrawEllipse(FreezeBrush(Color.FromRgb(0xF0, 0x44, 0x52)), null, new Point(139, 73), 1.4, 1.4);
                dc.Pop();
            }

            Color muzzleCol = b.Pattern == CatCoatPattern.Calico ? Colors.White : b.Muzzle;
            Oval(dc, 111, 92, 137, 110, muzzleCol);

            if (closedEyes)
            {
                Color lineCol = IsVeryDark(b.Fur) ? Color.FromRgb(0xE5, 0xE8, 0xEB) : InkColor;
                Stroke(dc, "M106,88 q6,5 12,0 M130,88 q6,5 12,0", lineCol, 2.2);
            }
            else
            {
                DrawSingleEye(dc, 106, 81, 118, 95, b.EyeLeft, pupilX, pupilY);
                DrawSingleEye(dc, 130, 81, 142, 95, b.EyeRight, pupilX, pupilY);
            }

            Fill(dc, "M121,97 h6 l-3,3 z", b.Nose);
            Color mouthCol = (b.Pattern == CatCoatPattern.PointMask && !b.HasVBlaze && IsVeryDark(b.FurSecondary))
                ? Color.FromRgb(0xFD, 0xF2, 0xE9)
                : InkColor;
            Stroke(dc, "M124,100 q-3,5 -7,3 M124,100 q3,5 7,3", mouthCol, 1.4);
            Oval(dc, 98, 95, 108, 101, Color.FromArgb(140, b.Cheek.R, b.Cheek.G, b.Cheek.B));
            Oval(dc, 140, 95, 150, 101, Color.FromArgb(140, b.Cheek.R, b.Cheek.G, b.Cheek.B));
            Stroke(dc, "M96,96 h-11 M96,100 l-10,3 M152,96 h11 M152,100 l10,3", whiskerColor, 1.1);
            dc.Pop();
        }

        private static void DrawSingleEye(DrawingContext dc, double l, double t, double r, double btm, Color iris, double pupilX, double pupilY)
        {
            double cx = (l + r) * 0.5;
            double cy = (t + btm) * 0.5;
            double rx = (r - l) * 0.5;
            double ry = (btm - t) * 0.5;
            bool isDark = (iris.R == InkColor.R && iris.G == InkColor.G && iris.B == InkColor.B);
            dc.DrawEllipse(B(iris), isDark ? null : FreezePen(InkBrush, 1.2), new Point(cx, cy), rx, ry);
            if (!isDark)
            {
                dc.DrawEllipse(InkBrush, null, new Point(cx + pupilX * 0.35, cy + pupilY * 0.35), 2.7, 4.3);
            }
            dc.DrawEllipse(WhiteBrush, null, new Point(l + 4 + pupilX, t + 4 + pupilY), 2.1, 2.1);
        }

        private static void Fill(DrawingContext dc, string d, Color c)
        {
            dc.DrawGeometry(B(c), null, Geometry.Parse(d));
        }

        private static void Stroke(DrawingContext dc, string d, Color c, double w)
        {
            dc.DrawGeometry(null, FreezePen(B(c), w), Geometry.Parse(d));
        }

        private static void Oval(DrawingContext dc, double l, double t, double r, double btm, Color c, bool outline = false)
        {
            dc.DrawEllipse(B(c), outline ? WhiteOutlinePen : null, new Point((l + r) * 0.5, (t + btm) * 0.5), (r - l) * 0.5, (btm - t) * 0.5);
        }

        private static void OvalAt(DrawingContext dc, double cx, double cy, double rx, double ry, Color c, double rot)
        {
            dc.PushTransform(new TranslateTransform(cx, cy));
            if (Math.Abs(rot) > 0.001) dc.PushTransform(new RotateTransform(rot));
            dc.DrawEllipse(B(c), null, new Point(0, 0), rx, ry);
            if (Math.Abs(rot) > 0.001) dc.Pop();
            dc.Pop();
        }

        private static double PingPong(long ms, int period, double from, double to)
        {
            double half = period * 0.5;
            long cycle = ms % period;
            double frac = cycle < half ? cycle / half : (period - cycle) / half;
            return from + (to - from) * Smooth(frac);
        }

        private static double Keyframes(long ms, int period, int[] times, double[] values)
        {
            long t = ms % period;
            for (int i = 0; i < times.Length - 1; i++)
            {
                int t0 = times[i], t1 = times[i + 1];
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
            if (x < 0) x = 0;
            if (x > 1) x = 1;
            return x * x * (3 - 2 * x);
        }

        private static Brush FreezeBrush(Color c)
        {
            var br = new SolidColorBrush(c);
            br.Freeze();
            return br;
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
