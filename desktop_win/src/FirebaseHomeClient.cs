using System;
using System.Collections;
using System.Collections.Generic;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

namespace CatCamDesktop
{
    public class PcPairingSession
    {
        public string Sid { get; set; }
        public string Sec { get; set; }
        public string QrUri { get; set; }
        public DateTime ExpiresAtUtc { get; set; }
    }

    public class PcPairingPollResult
    {
        public string State { get; set; }
        public string HomeId { get; set; }
    }

    public class FirebaseHomeClient
    {
        private static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
        private readonly HttpClient _http = new HttpClient();
        private string _idToken;
        private DateTime _tokenExpiresAt = DateTime.MinValue;
        private readonly AppConfig _cfg;

        public FirebaseHomeClient(AppConfig cfg)
        {
            _cfg = cfg;
            _http.Timeout = TimeSpan.FromSeconds(15);
            Json.MaxJsonLength = 4 * 1024 * 1024;
        }

        public string Uid { get { return _cfg.Uid; } }
        public string IdToken { get { return _idToken; } }
        public bool IsConfigured { get { return !string.IsNullOrEmpty(EnvConfig.ProjectId) && !string.IsNullOrEmpty(EnvConfig.ApiKey); } }

        public async Task<bool> EnsureAuthAsync()
        {
            if (!IsConfigured) return false;
            if (!string.IsNullOrEmpty(_idToken) && DateTime.UtcNow < _tokenExpiresAt.AddMinutes(-3))
            {
                return true;
            }

            if (!string.IsNullOrEmpty(_cfg.RefreshToken))
            {
                if (await RefreshTokenAsync()) return true;
            }

            return await SignUpAnonymousAsync();
        }

        private async Task<bool> SignUpAnonymousAsync()
        {
            string url = "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=" + Uri.EscapeDataString(EnvConfig.ApiKey);
            var content = new StringContent("{\"returnSecureToken\":true}", Encoding.UTF8, "application/json");
            HttpResponseMessage resp = await _http.PostAsync(url, content);
            string body = await resp.Content.ReadAsStringAsync();
            if (!resp.IsSuccessStatusCode)
            {
                throw new InvalidOperationException("익명 인증 실패: " + ExtractErrorMessage(body));
            }
            var map = Json.Deserialize<Dictionary<string, object>>(body);
            _idToken = GetStr(map, "idToken");
            _cfg.RefreshToken = GetStr(map, "refreshToken");
            _cfg.Uid = GetStr(map, "localId");
            int expSec = 3600;
            int.TryParse(GetStr(map, "expiresIn"), out expSec);
            _tokenExpiresAt = DateTime.UtcNow.AddSeconds(expSec > 0 ? expSec : 3600);
            ConfigStore.Save(_cfg);
            return !string.IsNullOrEmpty(_idToken);
        }

        private async Task<bool> RefreshTokenAsync()
        {
            try
            {
                string url = "https://securetoken.googleapis.com/v1/token?key=" + Uri.EscapeDataString(EnvConfig.ApiKey);
                string form = "grant_type=refresh_token&refresh_token=" + Uri.EscapeDataString(_cfg.RefreshToken);
                var content = new StringContent(form, Encoding.UTF8, "application/x-www-form-urlencoded");
                HttpResponseMessage resp = await _http.PostAsync(url, content);
                string body = await resp.Content.ReadAsStringAsync();
                if (!resp.IsSuccessStatusCode) return false;

                var map = Json.Deserialize<Dictionary<string, object>>(body);
                string newToken = GetStr(map, "id_token");
                if (string.IsNullOrEmpty(newToken)) return false;

                _idToken = newToken;
                string newRefresh = GetStr(map, "refresh_token");
                if (!string.IsNullOrEmpty(newRefresh)) _cfg.RefreshToken = newRefresh;
                string newUid = GetStr(map, "user_id");
                if (!string.IsNullOrEmpty(newUid)) _cfg.Uid = newUid;
                int expSec = 3600;
                int.TryParse(GetStr(map, "expires_in"), out expSec);
                _tokenExpiresAt = DateTime.UtcNow.AddSeconds(expSec > 0 ? expSec : 3600);
                ConfigStore.Save(_cfg);
                return true;
            }
            catch
            {
                return false;
            }
        }

        // ---- PC가 QR을 띄우고 폰이 스캔해 승인하는 1회용 보안 세션 ----

        public async Task<PcPairingSession> CreatePcPairingSessionAsync(string pcName)
        {
            await EnsureAuthAsync();
            string safeName = string.IsNullOrWhiteSpace(pcName) ? "윈도우 PC" : pcName.Trim();
            if (safeName.Length > 40) safeName = safeName.Substring(0, 40);

            string sid = RandomHex(16); // 32 hex chars
            string sec = RandomHex(12); // 24 hex chars
            DateTime expiresUtc = DateTime.UtcNow.AddMinutes(3);
            string expiresRfc3339 = expiresUtc.ToString("yyyy-MM-ddTHH:mm:ssZ");

            string url = string.Format(
                "https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents/pc_pairings/{1}?currentDocument.exists=false",
                EnvConfig.ProjectId, sid);

            var payload = new Dictionary<string, object>
            {
                {
                    "fields", new Dictionary<string, object>
                    {
                        { "pcUid", StrVal(_cfg.Uid) },
                        { "pcName", StrVal(safeName) },
                        { "sec", StrVal(sec) },
                        { "state", StrVal("wait") },
                        { "expiresAt", new Dictionary<string, object> { { "timestampValue", expiresRfc3339 } } }
                    }
                }
            };

            HttpResponseMessage resp = await SendAuthAsync(new HttpMethod("PATCH"), url, Json.Serialize(payload));
            string body = await resp.Content.ReadAsStringAsync();
            if (!resp.IsSuccessStatusCode)
            {
                throw new InvalidOperationException("QR 세션 생성 실패: " + ExtractErrorMessage(body));
            }

            string qrUri = string.Format("catcam://pc?sid={0}&sec={1}&uid={2}&pc={3}",
                sid,
                sec,
                Uri.EscapeDataString(_cfg.Uid),
                Uri.EscapeDataString(safeName));

            return new PcPairingSession
            {
                Sid = sid,
                Sec = sec,
                QrUri = qrUri,
                ExpiresAtUtc = expiresUtc
            };
        }

        public async Task<PcPairingPollResult> PollPcPairingAsync(string sid)
        {
            if (string.IsNullOrEmpty(sid)) return null;
            await EnsureAuthAsync();

            string url = string.Format(
                "https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents/pc_pairings/{1}",
                EnvConfig.ProjectId, sid);

            HttpResponseMessage resp = await SendAuthAsync(HttpMethod.Get, url, null);
            if (!resp.IsSuccessStatusCode) return null;

            string body = await resp.Content.ReadAsStringAsync();
            var doc = Json.Deserialize<Dictionary<string, object>>(body);
            var fields = GetDictObj(doc, "fields");
            if (fields == null) return null;

            return new PcPairingPollResult
            {
                State = ReadFsString(fields, "state"),
                HomeId = ReadFsString(fields, "homeId")
            };
        }

        public async Task DeletePcPairingAsync(string sid)
        {
            if (string.IsNullOrEmpty(sid)) return;
            try
            {
                await EnsureAuthAsync();
                string url = string.Format(
                    "https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents/pc_pairings/{1}",
                    EnvConfig.ProjectId, sid);
                await SendAuthAsync(HttpMethod.Delete, url, null);
            }
            catch { }
        }

        /// <summary>
        /// PC 연결 끊기: 서버 pcViewers에서 내 UID를 지우고 로컬 자격 증명도 새로 교체(토큰 회전)한다.
        /// </summary>
        public async Task LeaveHomeAndRotateAsync()
        {
            string oldHome = _cfg.HomeId;
            string oldUid = _cfg.Uid;
            if (!string.IsNullOrEmpty(oldHome) && !string.IsNullOrEmpty(oldUid) && IsConfigured)
            {
                try
                {
                    await EnsureAuthAsync();
                    string url = string.Format(
                        "https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents/homes/{1}?updateMask.fieldPaths={2}",
                        EnvConfig.ProjectId,
                        oldHome,
                        Uri.EscapeDataString("pcViewers." + oldUid));
                    await SendAuthAsync(new HttpMethod("PATCH"), url, "{\"fields\":{}}");
                }
                catch { }
            }

            _cfg.HomeId = "";
            _cfg.Uid = "";
            _cfg.RefreshToken = "";
            _idToken = null;
            _tokenExpiresAt = DateTime.MinValue;
            ConfigStore.Save(_cfg);

            try
            {
                if (IsConfigured) await EnsureAuthAsync();
            }
            catch { }
        }

        // ---- 보조: 기존 가족 초대 (QR/카톡 링크) 호환 유지 ----

        public async Task JoinByQrAsync(string homeId, string code, string pcName)
        {
            await EnsureAuthAsync();
            string docPath = string.Format("projects/{0}/databases/(default)/documents/homes/{1}", EnvConfig.ProjectId, homeId);

            var nameFields = new Dictionary<string, object>();
            nameFields[_cfg.Uid] = StrVal(string.IsNullOrWhiteSpace(pcName) ? "윈도우 PC" : pcName.Trim());

            var payload = new Dictionary<string, object>
            {
                {
                    "writes", new object[]
                    {
                        new Dictionary<string, object>
                        {
                            { "updateMask", new Dictionary<string, object> { { "fieldPaths", new string[] { "names." + _cfg.Uid, "joinCode" } } } },
                            {
                                "update", new Dictionary<string, object>
                                {
                                    { "name", docPath },
                                    {
                                        "fields", new Dictionary<string, object>
                                        {
                                            { "names", MapVal(nameFields) },
                                            { "joinCode", StrVal(code) }
                                        }
                                    }
                                }
                            },
                            {
                                "updateTransforms", new object[]
                                {
                                    new Dictionary<string, object>
                                    {
                                        { "fieldPath", "members" },
                                        { "appendMissingElements", new Dictionary<string, object> { { "values", new object[] { StrVal(_cfg.Uid) } } } }
                                    }
                                }
                            }
                        }
                    }
                }
            };

            string url = string.Format("https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents:commit", EnvConfig.ProjectId);
            HttpResponseMessage resp = await SendAuthAsync(HttpMethod.Post, url, Json.Serialize(payload));
            string body = await resp.Content.ReadAsStringAsync();
            if (!resp.IsSuccessStatusCode)
            {
                string msg = ExtractErrorMessage(body);
                if (msg.Contains("PERMISSION_DENIED"))
                {
                    throw new InvalidOperationException("초대 코드가 만료(10분)되었거나 가족 정원(최대 3명)이 가득 찼습니다.");
                }
                throw new InvalidOperationException("집 연결 실패: " + msg);
            }

            _cfg.HomeId = homeId;
            if (!string.IsNullOrWhiteSpace(pcName)) _cfg.PcName = pcName.Trim();
            ConfigStore.Save(_cfg);
        }

        public async Task RequestJoinByLinkAsync(string homeId, string code, string pcName)
        {
            await EnsureAuthAsync();
            long nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            string url = string.Format(
                "https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents/homes/{1}/requests/{2}",
                EnvConfig.ProjectId, homeId, _cfg.Uid);

            var payload = new Dictionary<string, object>
            {
                {
                    "fields", new Dictionary<string, object>
                    {
                        { "name", StrVal(string.IsNullOrWhiteSpace(pcName) ? "윈도우 PC" : pcName.Trim()) },
                        { "code", StrVal(code) },
                        { "at", IntVal(nowMs) },
                        { "state", StrVal("wait") }
                    }
                }
            };

            HttpResponseMessage resp = await SendAuthAsync(new HttpMethod("PATCH"), url, Json.Serialize(payload));
            string body = await resp.Content.ReadAsStringAsync();
            if (!resp.IsSuccessStatusCode)
            {
                string msg = ExtractErrorMessage(body);
                if (msg.Contains("PERMISSION_DENIED"))
                {
                    throw new InvalidOperationException("초대 링크가 만료(10분)되었거나 유효하지 않습니다.");
                }
                throw new InvalidOperationException("연결 요청 실패: " + msg);
            }
        }

        public async Task<string> PollLinkRequestStateAsync(string homeId)
        {
            await EnsureAuthAsync();
            string url = string.Format(
                "https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents/homes/{1}/requests/{2}",
                EnvConfig.ProjectId, homeId, _cfg.Uid);

            HttpResponseMessage resp = await SendAuthAsync(HttpMethod.Get, url, null);
            if (!resp.IsSuccessStatusCode) return "wait";

            string body = await resp.Content.ReadAsStringAsync();
            var doc = Json.Deserialize<Dictionary<string, object>>(body);
            var fields = GetDictObj(doc, "fields");
            string state = ReadFsString(fields, "state");
            return string.IsNullOrEmpty(state) ? "wait" : state;
        }

        public async Task<HomeSnapshot> GetHomeAsync(string homeId, bool includeAiState = true)
        {
            if (string.IsNullOrEmpty(homeId)) return null;
            await EnsureAuthAsync();

            string url = string.Format(
                "https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents/homes/{1}",
                EnvConfig.ProjectId, homeId);

            HttpResponseMessage resp = await SendAuthAsync(HttpMethod.Get, url, null);
            if (!resp.IsSuccessStatusCode)
            {
                if ((int)resp.StatusCode == 403 || (int)resp.StatusCode == 404)
                {
                    // 폰에서 이 PC 연결을 해제했거나 집이 없어짐
                    return new HomeSnapshot { HomeId = "" };
                }
                string errBody = await resp.Content.ReadAsStringAsync();
                throw new InvalidOperationException("집 정보 조회 실패: " + ExtractErrorMessage(errBody));
            }

            string body = await resp.Content.ReadAsStringAsync();
            var doc = Json.Deserialize<Dictionary<string, object>>(body);
            var fields = GetDictObj(doc, "fields");
            if (fields == null) return null;

            var snap = new HomeSnapshot { HomeId = homeId };

            var namesMap = ReadFsMap(fields, "names");
            if (namesMap != null)
            {
                foreach (var kv in namesMap)
                {
                    string n = AsFsString(kv.Value);
                    if (!string.IsNullOrEmpty(n)) snap.MemberNames.Add(n);
                }
            }

            var statusMap = ReadFsMap(fields, "status");
            if (statusMap != null)
            {
                snap.StatusKey = ReadFsString(statusMap, "k");
                snap.StatusByName = ReadFsString(statusMap, "n");
                snap.StatusAtMs = ReadFsInt(statusMap, "at");
                snap.StatusByAi = ReadFsString(statusMap, "src") == "ai";
            }

            var camsArr = ReadFsArray(fields, "cameras");
            if (camsArr != null)
            {
                foreach (object item in camsArr)
                {
                    string uriStr = AsFsString(item);
                    ParsedQrResult parsed = InviteParser.Parse(uriStr);
                    if (parsed != null && parsed.Camera != null)
                    {
                        snap.Cameras.Add(parsed.Camera);
                    }
                }
            }

            var totalsMap = ReadFsMap(fields, "totals");
            if (totalsMap != null)
            {
                foreach (var kv in totalsMap)
                {
                    snap.Totals[kv.Key] = AsFsInt(kv.Value);
                }
            }

            if (includeAiState && snap.Cameras.Count > 0)
            {
                try
                {
                    string aiRaw = await GetFirestoreDocRawAsync("rooms/" + snap.Cameras[0].Id + "/viewers/ai-state-v1");
                    if (!string.IsNullOrEmpty(aiRaw))
                    {
                        var aiDoc = Json.Deserialize<Dictionary<string, object>>(aiRaw);
                        var aiFields = GetDictObj(aiDoc, "fields");
                        if (aiFields != null)
                        {
                            string mode = ReadFsString(aiFields, "device");
                            string errState = ReadFsString(aiFields, "error");
                            long atMs = ReadFsInt(aiFields, "at");
                            string camName = ReadFsString(aiFields, "cameraName");
                            long nowMs = (long)(DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalMilliseconds;
                            bool fresh = errState == "detected" && !string.IsNullOrEmpty(mode) && mode != "none" && atMs > 0 && (nowMs - atMs) < 180000;
                            snap.AiLiveDetected = fresh;
                            snap.AiLiveMode = fresh ? mode : "walk";
                            snap.AiLiveAtMs = atMs;
                            snap.AiLiveCameraName = camName;
                        }
                    }
                }
                catch { }
            }

            return snap;
        }

        public async Task<bool> SendFirestorePatchAsync(string docRelativePath, Dictionary<string, object> fields)
        {
            await EnsureAuthAsync();
            string url = string.Format(
                "https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents/{1}",
                EnvConfig.ProjectId, docRelativePath);
            var payload = new Dictionary<string, object> { { "fields", fields } };
            HttpResponseMessage resp = await SendAuthAsync(new HttpMethod("PATCH"), url, Json.Serialize(payload));
            return resp.IsSuccessStatusCode;
        }

        public async Task<string> GetFirestoreDocRawAsync(string docRelativePath)
        {
            await EnsureAuthAsync();
            string url = string.Format(
                "https://firestore.googleapis.com/v1/projects/{0}/databases/(default)/documents/{1}",
                EnvConfig.ProjectId, docRelativePath);
            HttpResponseMessage resp = await SendAuthAsync(HttpMethod.Get, url, null);
            if (!resp.IsSuccessStatusCode) return null;
            return await resp.Content.ReadAsStringAsync();
        }

        private async Task<HttpResponseMessage> SendAuthAsync(HttpMethod method, string url, string jsonBody)
        {
            var req = new HttpRequestMessage(method, url);
            req.Headers.TryAddWithoutValidation("Authorization", "Bearer " + _idToken);
            if (jsonBody != null)
            {
                req.Content = new StringContent(jsonBody, Encoding.UTF8, "application/json");
            }
            return await _http.SendAsync(req);
        }

        private static string RandomHex(int byteCount)
        {
            var buf = new byte[byteCount];
            using (var rng = RandomNumberGenerator.Create())
            {
                rng.GetBytes(buf);
            }
            var sb = new StringBuilder(byteCount * 2);
            for (int i = 0; i < buf.Length; i++) sb.Append(buf[i].ToString("x2"));
            return sb.ToString();
        }

        // ---- Firestore REST Value Helpers ----

        public static Dictionary<string, object> StrVal(string s)
        {
            return new Dictionary<string, object> { { "stringValue", s ?? "" } };
        }

        public static Dictionary<string, object> IntVal(long v)
        {
            return new Dictionary<string, object> { { "integerValue", v.ToString() } };
        }

        public static Dictionary<string, object> MapVal(Dictionary<string, object> fields)
        {
            return new Dictionary<string, object>
            {
                { "mapValue", new Dictionary<string, object> { { "fields", fields } } }
            };
        }

        private static string GetStr(Dictionary<string, object> d, string key)
        {
            if (d == null) return "";
            object v;
            return d.TryGetValue(key, out v) && v != null ? v.ToString() : "";
        }

        private static Dictionary<string, object> GetDictObj(Dictionary<string, object> d, string key)
        {
            if (d == null) return null;
            object v;
            return d.TryGetValue(key, out v) ? v as Dictionary<string, object> : null;
        }

        private static Dictionary<string, object> ReadFsMap(Dictionary<string, object> fields, string key)
        {
            var wrap = GetDictObj(fields, key);
            var mapVal = GetDictObj(wrap, "mapValue");
            return GetDictObj(mapVal, "fields");
        }

        private static object[] ReadFsArray(Dictionary<string, object> fields, string key)
        {
            var wrap = GetDictObj(fields, key);
            var arrVal = GetDictObj(wrap, "arrayValue");
            if (arrVal == null) return null;
            object vals;
            if (!arrVal.TryGetValue("values", out vals) || vals == null) return null;
            var arr = vals as object[];
            if (arr != null) return arr;
            var list = vals as ArrayList;
            if (list != null) return list.ToArray();
            var enumerable = vals as IEnumerable;
            if (enumerable != null)
            {
                var items = new List<object>();
                foreach (object item in enumerable) items.Add(item);
                return items.ToArray();
            }
            return null;
        }

        private static string ReadFsString(Dictionary<string, object> fields, string key)
        {
            if (fields == null) return "";
            object v;
            if (!fields.TryGetValue(key, out v)) return "";
            return AsFsString(v);
        }

        private static string AsFsString(object fsVal)
        {
            var d = fsVal as Dictionary<string, object>;
            return d != null ? GetStr(d, "stringValue") : "";
        }

        private static long ReadFsInt(Dictionary<string, object> fields, string key)
        {
            if (fields == null) return 0;
            object v;
            if (!fields.TryGetValue(key, out v)) return 0;
            return AsFsInt(v);
        }

        private static long AsFsInt(object fsVal)
        {
            var d = fsVal as Dictionary<string, object>;
            if (d == null) return 0;
            long res;
            if (long.TryParse(GetStr(d, "integerValue"), out res)) return res;
            double dbl;
            if (double.TryParse(GetStr(d, "doubleValue"), out dbl)) return (long)dbl;
            return 0;
        }

        private static string ExtractErrorMessage(string body)
        {
            try
            {
                var d = Json.Deserialize<Dictionary<string, object>>(body);
                var err = GetDictObj(d, "error");
                string m = GetStr(err, "message");
                if (!string.IsNullOrEmpty(m)) return m;
            }
            catch { }
            return body != null && body.Length > 120 ? body.Substring(0, 120) : (body ?? "알 수 없는 오류");
        }
    }
}
