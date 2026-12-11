using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Web.Script.Serialization;

namespace CatCamDesktop
{
    public enum CatAnimMode
    {
        Play,
        Sleep,
        Walk,
        Hospital,
        Home,
        Bath,
        Eat,
        Groom
    }

    public enum CatSkin
    {
        Classic,
        NanoBanana
    }

    public static class CatSkinHelper
    {
        public static CatSkin Parse(string raw)
        {
            if (string.Equals(raw, "classic", StringComparison.OrdinalIgnoreCase)) return CatSkin.Classic;
            return CatSkin.NanoBanana;
        }

        public static string Key(CatSkin skin)
        {
            return skin == CatSkin.Classic ? "classic" : "nanobanana";
        }
    }

    public static class CatStatusHelper
    {
        public static CatAnimMode FromPetStatus(string statusKey)
        {
            if (string.IsNullOrEmpty(statusKey)) return CatAnimMode.Play;
            switch (statusKey.Trim().ToLowerInvariant())
            {
                case "sleep":
                case "잠":
                case "자는 중":
                case "자리 비움":
                    return CatAnimMode.Sleep;
                case "walk":
                case "산책":
                case "산책 중":
                    return CatAnimMode.Walk;
                case "hospital":
                case "병원":
                case "병원에 있어요":
                    return CatAnimMode.Hospital;
                case "home":
                case "집":
                case "집에 있어요":
                case "캣타워":
                    return CatAnimMode.Home;
                case "bath":
                case "목욕":
                case "목욕 중":
                case "샤워":
                    return CatAnimMode.Bath;
                case "eat":
                case "밥":
                case "간식":
                case "식사":
                    return CatAnimMode.Eat;
                case "groom":
                case "그루밍":
                case "세수":
                    return CatAnimMode.Groom;
                case "play":
                default:
                    return CatAnimMode.Play;
            }
        }

        public static string DisplayTitle(string statusKey, CatAnimMode mode)
        {
            if (!string.IsNullOrEmpty(statusKey))
            {
                switch (statusKey.Trim().ToLowerInvariant())
                {
                    case "walk": return "산책 중";
                    case "home": return "집에 있어요";
                    case "bath": return "목욕 중";
                    case "hospital": return "병원에 있어요";
                    case "play": return "집에서 노는 중";
                    case "sleep": return "자는 중";
                }
            }
            switch (mode)
            {
                case CatAnimMode.Sleep: return "자는 중";
                case CatAnimMode.Walk: return "산책 중";
                case CatAnimMode.Hospital: return "병원에 있어요";
                case CatAnimMode.Home: return "캣타워에서 쉬는 중";
                case CatAnimMode.Bath: return "목욕·샤워 중";
                case CatAnimMode.Eat: return "맛있게 먹는 중";
                case CatAnimMode.Groom: return "그루밍 중";
                default: return "집에서 노는 중";
            }
        }

        public static string ShortLabel(CatAnimMode mode)
        {
            switch (mode)
            {
                case CatAnimMode.Sleep: return "자는 중";
                case CatAnimMode.Walk: return "산책";
                case CatAnimMode.Hospital: return "병원";
                case CatAnimMode.Home: return "캣타워";
                case CatAnimMode.Bath: return "목욕 중";
                case CatAnimMode.Eat: return "식사 중";
                case CatAnimMode.Groom: return "그루밍";
                default: return "놀고 있음";
            }
        }
    }

    public class PairCameraInfo
    {
        public string Id { get; set; }
        public string Key { get; set; }
        public string Ip { get; set; }
        public string Name { get; set; }
        public string RawUri { get; set; }

        public string ToUri()
        {
            if (!string.IsNullOrEmpty(RawUri)) return RawUri;
            return string.Format("catcam://pair?id={0}&key={1}&ip={2}&name={3}",
                Uri.EscapeDataString(Id ?? ""),
                Uri.EscapeDataString(Key ?? ""),
                Uri.EscapeDataString(Ip ?? ""),
                Uri.EscapeDataString(Name ?? "냥캠 카메라"));
        }
    }

    public class HomeInviteInfo
    {
        public string HomeId { get; set; }
        public string Code { get; set; }
        public bool IsLinkRequest { get; set; }
        public string RawInput { get; set; }
    }

    public class ParsedQrResult
    {
        public HomeInviteInfo Invite { get; set; }
        public PairCameraInfo Camera { get; set; }
    }

    public static class InviteParser
    {
        public static ParsedQrResult Parse(string raw)
        {
            if (string.IsNullOrWhiteSpace(raw)) return null;
            string s = raw.Trim();

            // 텍스트 메시지 속에 섞여 있는 링크 추출 (카톡 공유 문구 전체 붙여넣기 대응)
            int idx = s.IndexOf("https://", StringComparison.OrdinalIgnoreCase);
            if (idx < 0) idx = s.IndexOf("http://", StringComparison.OrdinalIgnoreCase);
            if (idx < 0) idx = s.IndexOf("catcam://", StringComparison.OrdinalIgnoreCase);
            if (idx >= 0)
            {
                int end = idx;
                while (end < s.Length && !char.IsWhiteSpace(s[end])) end++;
                s = s.Substring(idx, end - idx).TrimEnd('.', ',', ')', '>', '"', '\'');
            }

            Uri uri;
            if (!Uri.TryCreate(s, UriKind.Absolute, out uri)) return null;

            Dictionary<string, string> q = ParseQuery(uri.Query);
            string scheme = (uri.Scheme ?? "").ToLowerInvariant();
            string host = (uri.Host ?? "").ToLowerInvariant();
            string path = (uri.AbsolutePath ?? "").ToLowerInvariant();

            if (scheme == "catcam" && host == "join")
            {
                string homeId = GetDict(q, "home");
                string code = GetDict(q, "code");
                string linkFlag = GetDict(q, "link");
                if (IsHex(homeId, 32) && IsHex(code, 24))
                {
                    return new ParsedQrResult
                    {
                        Invite = new HomeInviteInfo
                        {
                            HomeId = homeId.ToLowerInvariant(),
                            Code = code.ToLowerInvariant(),
                            IsLinkRequest = linkFlag == "1" || linkFlag == "true",
                            RawInput = s
                        }
                    };
                }
            }

            if ((scheme == "https" || scheme == "http") && path.EndsWith("/join"))
            {
                string homeId = GetDict(q, "home");
                string code = GetDict(q, "code");
                if (IsHex(homeId, 32) && IsHex(code, 24))
                {
                    return new ParsedQrResult
                    {
                        Invite = new HomeInviteInfo
                        {
                            HomeId = homeId.ToLowerInvariant(),
                            Code = code.ToLowerInvariant(),
                            IsLinkRequest = true,
                            RawInput = s
                        }
                    };
                }
            }

            if (scheme == "catcam" && host == "pair")
            {
                string id = GetDict(q, "id");
                string key = GetDict(q, "key");
                if (!string.IsNullOrEmpty(id) && !string.IsNullOrEmpty(key))
                {
                    return new ParsedQrResult
                    {
                        Camera = new PairCameraInfo
                        {
                            Id = id,
                            Key = key,
                            Ip = GetDict(q, "ip"),
                            Name = string.IsNullOrEmpty(GetDict(q, "name")) ? "냥캠 카메라" : GetDict(q, "name"),
                            RawUri = s
                        }
                    };
                }
            }

            return null;
        }

        private static string GetDict(Dictionary<string, string> d, string key)
        {
            string v;
            return d.TryGetValue(key, out v) ? v : "";
        }

        private static bool IsHex(string s, int exactLen)
        {
            if (string.IsNullOrEmpty(s) || s.Length != exactLen) return false;
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                bool ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
                if (!ok) return false;
            }
            return true;
        }

        private static Dictionary<string, string> ParseQuery(string query)
        {
            var dict = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            if (string.IsNullOrEmpty(query)) return dict;
            string trimmed = query.StartsWith("?") ? query.Substring(1) : query;
            string[] parts = trimmed.Split('&');
            for (int i = 0; i < parts.Length; i++)
            {
                string p = parts[i];
                if (string.IsNullOrEmpty(p)) continue;
                int eq = p.IndexOf('=');
                if (eq < 0)
                {
                    dict[Uri.UnescapeDataString(p.Replace('+', ' '))] = "";
                }
                else
                {
                    string k = Uri.UnescapeDataString(p.Substring(0, eq).Replace('+', ' '));
                    string v = Uri.UnescapeDataString(p.Substring(eq + 1).Replace('+', ' '));
                    dict[k] = v;
                }
            }
            return dict;
        }
    }

    public class HomeSnapshot
    {
        public string HomeId { get; set; }
        public string StatusKey { get; set; }
        public string StatusByName { get; set; }
        public long StatusAtMs { get; set; }
        public bool StatusByAi { get; set; }
        public bool AiLiveDetected { get; set; }
        public string AiLiveMode { get; set; }
        public long AiLiveAtMs { get; set; }
        public string AiLiveCameraName { get; set; }
        public List<string> MemberNames { get; set; }
        public List<PairCameraInfo> Cameras { get; set; }
        public Dictionary<string, long> Totals { get; set; }

        public HomeSnapshot()
        {
            MemberNames = new List<string>();
            Cameras = new List<PairCameraInfo>();
            Totals = new Dictionary<string, long>();
        }
    }

    public class AppConfig
    {
        public string Uid { get; set; }
        public string RefreshToken { get; set; }
        public string HomeId { get; set; }
        public string PcName { get; set; }
        public double PosX { get; set; }
        public double PosY { get; set; }
        public double CatScale { get; set; }
        public bool Topmost { get; set; }
        public bool AutoStart { get; set; }
        public bool AiDeveloperMode { get; set; }
        public string ManualMode { get; set; }
        public string CatSkin { get; set; }
        public string CatBreed { get; set; }
        public List<string> LocalCameraUris { get; set; }

        public AppConfig()
        {
            PcName = Environment.MachineName + " PC";
            if (PcName.Length > 20) PcName = PcName.Substring(0, 20);
            PosX = -1;
            PosY = -1;
            CatScale = 1.0;
            Topmost = true;
            AutoStart = false;
            AiDeveloperMode = false;
            ManualMode = "play";
            CatSkin = "nanobanana";
            CatBreed = "cheese_tabby";
            LocalCameraUris = new List<string>();
        }
    }

    public static class EnvConfig
    {
        public static string ProjectId = "";
        public static string ApiKey = "";
        public static string AppEnv = "prod";

        public static bool ShowDevTools
        {
            get
            {
                return string.Equals(AppEnv, "dev", StringComparison.OrdinalIgnoreCase)
                    || string.Equals(AppEnv, "test", StringComparison.OrdinalIgnoreCase);
            }
        }

        public static bool Load(string exeDir)
        {
            string[] candidates = new string[]
            {
                Path.Combine(exeDir, "catcam.env"),
                Path.Combine(exeDir, "local.env"),
                Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "catcam.env")
            };

            foreach (string path in candidates)
            {
                if (!File.Exists(path)) continue;
                string[] lines = File.ReadAllLines(path, Encoding.UTF8);
                foreach (string rawLine in lines)
                {
                    string line = rawLine.Trim();
                    if (string.IsNullOrEmpty(line) || line.StartsWith("#")) continue;
                    int eq = line.IndexOf('=');
                    if (eq <= 0) continue;
                    string key = line.Substring(0, eq).Trim();
                    string val = line.Substring(eq + 1).Trim().Trim('"', '\'');
                    if (key == "FIREBASE_PROJECT_ID") ProjectId = val;
                    else if (key == "FIREBASE_ANDROID_API_KEY" && string.IsNullOrEmpty(ApiKey)) ApiKey = val;
                    else if (key == "FIREBASE_WEB_API_KEY" && !string.IsNullOrEmpty(val)) ApiKey = val;
                    else if (key == "APP_ENV" && !string.IsNullOrEmpty(val)) AppEnv = val;
                }
                if (!string.IsNullOrEmpty(ProjectId) && !string.IsNullOrEmpty(ApiKey)) return true;
            }
            return false;
        }
    }

    public static class ConfigStore
    {
        private static readonly JavaScriptSerializer Json = new JavaScriptSerializer();

        public static string DataDir
        {
            get
            {
                string dir = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "CatCamDesktop");
                if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);
                return dir;
            }
        }

        public static string ConfigPath
        {
            get { return Path.Combine(DataDir, "config.json"); }
        }

        public static AppConfig Load()
        {
            try
            {
                if (File.Exists(ConfigPath))
                {
                    string text = File.ReadAllText(ConfigPath, Encoding.UTF8);
                    var cfg = Json.Deserialize<AppConfig>(text);
                    if (cfg != null)
                    {
                        if (cfg.LocalCameraUris == null) cfg.LocalCameraUris = new List<string>();
                        if (string.IsNullOrEmpty(cfg.PcName)) cfg.PcName = "내 윈도우 PC";
                        if (cfg.CatScale < 0.6 || cfg.CatScale > 1.8) cfg.CatScale = 1.0;
                        return cfg;
                    }
                }
            }
            catch { }
            return new AppConfig();
        }

        public static void Save(AppConfig cfg)
        {
            try
            {
                string text = Json.Serialize(cfg);
                File.WriteAllText(ConfigPath, text, Encoding.UTF8);
            }
            catch { }
        }
    }
}
