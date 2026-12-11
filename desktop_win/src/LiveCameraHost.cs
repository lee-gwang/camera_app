using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

namespace CatCamDesktop
{
    /// <summary>
    /// 연결된 카메라(catcam://pair)를 Edge 앱 창(WebRTC)으로 보여주는 초경량 로컬 브리지.
    /// Firestore 시그널링은 FirebaseHomeClient를 통해 안전하게 중계한다.
    /// </summary>
    public class LiveCameraHost : IDisposable
    {
        private static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
        private readonly FirebaseHomeClient _fb;
        private HttpListener _listener;
        private int _port;
        private string _sessionToken = "";
        private PairCameraInfo _activeCam;
        private PairCameraInfo _dcCam;
        private string _pcName;
        private bool _running;
        private Process _dcEdgeProc;
        private string _dcCamKey = "";

        public bool IsDataChannelConnected { get; private set; }
        public event Action<bool> DataChannelStateChanged;
        public event Action<bool, string, string, string, long> AiEventReceived;

        public LiveCameraHost(FirebaseHomeClient fb)
        {
            _fb = fb;
        }

        public void OpenViewer(PairCameraInfo cam, string pcName)
        {
            _activeCam = cam;
            _pcName = string.IsNullOrWhiteSpace(pcName) ? "윈도우 PC" : pcName;
            EnsureStarted();
            string url = string.Format("http://127.0.0.1:{0}/", _port);
            LaunchAppWindow(url);
        }

        /// <summary>
        /// 영상 트랙 없이 WebRTC DataChannel 전용 백그라운드 연결을 유지한다.
        /// 연결되면 AI 행동 변화가 Firebase 폴링 없이 P2P로 즉시 수신된다.
        /// </summary>
        public void StartBackgroundDataChannel(PairCameraInfo cam, string pcName)
        {
            if (cam == null || string.IsNullOrEmpty(cam.Id) || string.IsNullOrEmpty(cam.Key)) return;
            string camKey = cam.Id + ":" + cam.Key;
            if (_dcCamKey == camKey && _dcEdgeProc != null && !_dcEdgeProc.HasExited) return;

            StopBackgroundDataChannel();
            _dcCam = cam;
            _dcCamKey = camKey;
            _pcName = string.IsNullOrWhiteSpace(pcName) ? "윈도우 PC" : pcName;
            EnsureStarted();

            string exe = FindEdgeExecutable();
            if (string.IsNullOrEmpty(exe)) return;

            try
            {
                string profileDir = Path.Combine(Path.GetTempPath(), "CatCamEdgeDc");
                string url = string.Format("http://127.0.0.1:{0}/dc", _port);
                string args = string.Format(
                    "--headless=new --disable-gpu --no-first-run --no-default-browser-check --disable-extensions --user-data-dir=\"{0}\" \"{1}\"",
                    profileDir, url);
                _dcEdgeProc = Process.Start(new ProcessStartInfo(exe, args)
                {
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    WindowStyle = ProcessWindowStyle.Hidden
                });
            }
            catch
            {
                _dcEdgeProc = null;
            }
        }

        public void StopBackgroundDataChannel()
        {
            _dcCamKey = "";
            SetDataChannelConnected(false);
            try
            {
                if (_dcEdgeProc != null && !_dcEdgeProc.HasExited)
                {
                    _dcEdgeProc.Kill();
                }
            }
            catch { }
            finally
            {
                _dcEdgeProc = null;
            }
        }

        private void SetDataChannelConnected(bool connected)
        {
            if (IsDataChannelConnected == connected) return;
            IsDataChannelConnected = connected;
            Action<bool> handler = DataChannelStateChanged;
            if (handler != null) handler(connected);
        }

        private void EnsureStarted()
        {
            if (_running && _listener != null && _listener.IsListening) return;
            _port = FindFreePort();
            _sessionToken = Guid.NewGuid().ToString("N");
            _listener = new HttpListener();
            _listener.Prefixes.Add(string.Format("http://127.0.0.1:{0}/", _port));
            _listener.Start();
            _running = true;
            Task.Run(delegate { AcceptLoopAsync(); });
        }

        private async Task AcceptLoopAsync()
        {
            while (_running && _listener != null && _listener.IsListening)
            {
                try
                {
                    HttpListenerContext ctx = await _listener.GetContextAsync();
                    Task unused = Task.Run(delegate { HandleRequestAsync(ctx); });
                }
                catch
                {
                    if (!_running) break;
                }
            }
        }

        private async Task HandleRequestAsync(HttpListenerContext ctx)
        {
            try
            {
                string hostHdr = ctx.Request.Headers["Host"] ?? "";
                if (!hostHdr.Equals("127.0.0.1:" + _port, StringComparison.OrdinalIgnoreCase))
                {
                    WriteText(ctx.Response, 403, "text/plain", "Forbidden Host");
                    return;
                }

                string path = ctx.Request.Url.AbsolutePath ?? "/";
                if (path == "/" || path == "/index.html")
                {
                    WriteText(ctx.Response, 200, "text/html; charset=utf-8", BuildHtml(_activeCam, _sessionToken));
                    return;
                }

                if (path == "/dc")
                {
                    WriteText(ctx.Response, 200, "text/html; charset=utf-8", BuildDataChannelHtml(_sessionToken));
                    return;
                }

                if ((path == "/api/signal" || path == "/api/signal-dc") && ctx.Request.HttpMethod == "POST")
                {
                    if (!ValidateLocalPost(ctx)) return;
                    string reqBody;
                    using (var sr = new StreamReader(ctx.Request.InputStream, Encoding.UTF8))
                    {
                        reqBody = sr.ReadToEnd();
                    }
                    var reqMap = Json.Deserialize<Dictionary<string, object>>(reqBody);
                    string offerSdp = reqMap != null && reqMap.ContainsKey("offer") ? Convert.ToString(reqMap["offer"]) : "";
                    bool isDc = path == "/api/signal-dc";
                    PairCameraInfo targetCam = isDc ? _dcCam : _activeCam;
                    if (targetCam == null || string.IsNullOrEmpty(offerSdp))
                    {
                        WriteText(ctx.Response, 400, "application/json", "{\"error\":\"invalid\"}");
                        return;
                    }

                    string resultJson = await ExchangeOfferAsync(targetCam, offerSdp, isDc);
                    WriteText(ctx.Response, 200, "application/json; charset=utf-8", resultJson);
                    return;
                }

                if (path == "/api/dc-state" && ctx.Request.HttpMethod == "POST")
                {
                    if (!ValidateLocalPost(ctx)) return;
                    string reqBody;
                    using (var sr = new StreamReader(ctx.Request.InputStream, Encoding.UTF8))
                    {
                        reqBody = sr.ReadToEnd();
                    }
                    var reqMap = Json.Deserialize<Dictionary<string, object>>(reqBody);
                    bool connected = reqMap != null && reqMap.ContainsKey("connected") && Convert.ToBoolean(reqMap["connected"]);
                    SetDataChannelConnected(connected);
                    WriteText(ctx.Response, 200, "application/json", "{\"ok\":true}");
                    return;
                }

                if (path == "/api/ai-event" && ctx.Request.HttpMethod == "POST")
                {
                    if (!ValidateLocalPost(ctx)) return;
                    string reqBody;
                    using (var sr = new StreamReader(ctx.Request.InputStream, Encoding.UTF8))
                    {
                        reqBody = sr.ReadToEnd();
                    }
                    var reqMap = Json.Deserialize<Dictionary<string, object>>(reqBody);
                    if (reqMap != null)
                    {
                        bool detected = reqMap.ContainsKey("detected") && Convert.ToBoolean(reqMap["detected"]);
                        string mode = reqMap.ContainsKey("mode") ? Convert.ToString(reqMap["mode"]) : "none";
                        string summary = reqMap.ContainsKey("summary") ? Convert.ToString(reqMap["summary"]) : "";
                        string camName = reqMap.ContainsKey("cameraName") ? Convert.ToString(reqMap["cameraName"]) : "";
                        long atMs = reqMap.ContainsKey("at") ? Convert.ToInt64(reqMap["at"]) : DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                        Action<bool, string, string, string, long> handler = AiEventReceived;
                        if (handler != null) handler(detected, mode, summary, camName, atMs);
                    }
                    WriteText(ctx.Response, 200, "application/json", "{\"ok\":true}");
                    return;
                }

                WriteText(ctx.Response, 404, "text/plain", "Not Found");
            }
            catch (Exception ex)
            {
                try
                {
                    WriteText(ctx.Response, 500, "application/json; charset=utf-8",
                        Json.Serialize(new Dictionary<string, object> { { "error", ex.Message } }));
                }
                catch { }
            }
        }

        private bool ValidateLocalPost(HttpListenerContext ctx)
        {
            string origin = ctx.Request.Headers["Origin"] ?? "";
            string expectedOrigin = "http://127.0.0.1:" + _port;
            if (!string.IsNullOrEmpty(origin) && !origin.Equals(expectedOrigin, StringComparison.OrdinalIgnoreCase))
            {
                WriteText(ctx.Response, 403, "application/json", "{\"error\":\"forbidden origin\"}");
                return false;
            }
            string tok = ctx.Request.Headers["X-CatCam-Token"] ?? "";
            if (!tok.Equals(_sessionToken, StringComparison.Ordinal))
            {
                WriteText(ctx.Response, 403, "application/json", "{\"error\":\"forbidden token\"}");
                return false;
            }
            return true;
        }

        private async Task<string> ExchangeOfferAsync(PairCameraInfo cam, string offerSdp, bool isDataChannelOnly)
        {
            await _fb.EnsureAuthAsync();
            string room = ComputeRoomId(cam.Id, cam.Key);
            string viewerId = isDataChannelOnly ? (_fb.Uid + "-dc") : _fb.Uid;
            string offerId = Guid.NewGuid().ToString("D");
            long nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            string docPath = string.Format("rooms/{0}/viewers/{1}", room, viewerId);

            var fields = new Dictionary<string, object>
            {
                { "name", FirebaseHomeClient.StrVal(_pcName) },
                { "offer", FirebaseHomeClient.StrVal(offerSdp) },
                { "offerId", FirebaseHomeClient.StrVal(offerId) },
                { "at", FirebaseHomeClient.IntVal(nowMs) },
                { "device", FirebaseHomeClient.StrVal("Windows PC") }
            };

            bool ok = await _fb.SendFirestorePatchAsync(docPath, fields);
            if (!ok)
            {
                return Json.Serialize(new Dictionary<string, object> { { "error", "카메라 방에 연결하지 못했습니다." } });
            }

            // 최대 20초간 카메라 answer 대기
            DateTime deadline = DateTime.UtcNow.AddSeconds(20);
            while (DateTime.UtcNow < deadline)
            {
                await Task.Delay(700);
                string raw = await _fb.GetFirestoreDocRawAsync(docPath);
                if (string.IsNullOrEmpty(raw)) continue;
                var doc = Json.Deserialize<Dictionary<string, object>>(raw);
                var f = doc != null && doc.ContainsKey("fields") ? doc["fields"] as Dictionary<string, object> : null;
                if (f == null) continue;

                string answerFor = GetFsStr(f, "answerFor");
                if (answerFor != offerId) continue;

                string rejected = GetFsStr(f, "error");
                if (!string.IsNullOrEmpty(rejected))
                {
                    return Json.Serialize(new Dictionary<string, object> { { "error", "카메라 거절: " + rejected } });
                }

                string answerSdp = GetFsStr(f, "answer");
                if (!string.IsNullOrEmpty(answerSdp))
                {
                    return Json.Serialize(new Dictionary<string, object>
                    {
                        { "answer", answerSdp },
                        { "cameraName", GetFsStr(f, "cameraName") }
                    });
                }
            }

            return Json.Serialize(new Dictionary<string, object> { { "error", "카메라가 꺼져 있거나 응답이 없습니다 (20초 초과)." } });
        }

        private static string GetFsStr(Dictionary<string, object> fields, string key)
        {
            object wrap;
            if (!fields.TryGetValue(key, out wrap)) return "";
            var d = wrap as Dictionary<string, object>;
            if (d == null) return "";
            object sv;
            return d.TryGetValue("stringValue", out sv) && sv != null ? sv.ToString() : "";
        }

        private static string ComputeRoomId(string id, string key)
        {
            using (var sha = SHA256.Create())
            {
                byte[] bytes = Encoding.UTF8.GetBytes((id ?? "") + ":" + (key ?? ""));
                byte[] hash = sha.ComputeHash(bytes);
                var sb = new StringBuilder(hash.Length * 2);
                for (int i = 0; i < hash.Length; i++)
                {
                    sb.Append(hash[i].ToString("x2"));
                }
                return sb.ToString();
            }
        }

        private static int FindFreePort()
        {
            var l = new TcpListener(IPAddress.Loopback, 0);
            l.Start();
            int p = ((IPEndPoint)l.LocalEndpoint).Port;
            l.Stop();
            return p;
        }

        private static void WriteText(HttpListenerResponse resp, int code, string contentType, string body)
        {
            byte[] buf = Encoding.UTF8.GetBytes(body ?? "");
            resp.StatusCode = code;
            resp.ContentType = contentType;
            resp.ContentLength64 = buf.Length;
            resp.OutputStream.Write(buf, 0, buf.Length);
            resp.OutputStream.Close();
        }

        private static string FindEdgeExecutable()
        {
            string[] edgePaths = new string[]
            {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), @"Microsoft\Edge\Application\msedge.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"Microsoft\Edge\Application\msedge.exe")
            };
            foreach (string exe in edgePaths)
            {
                if (File.Exists(exe)) return exe;
            }
            return "";
        }

        private static void LaunchAppWindow(string url)
        {
            string exe = FindEdgeExecutable();
            if (!string.IsNullOrEmpty(exe))
            {
                Process.Start(new ProcessStartInfo(exe, "--app=\"" + url + "\" --window-size=900,620") { UseShellExecute = false });
                return;
            }
            Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
        }

        private static string BuildDataChannelHtml(string sessionToken)
        {
            string safeToken = WebUtility.HtmlEncode(sessionToken ?? "");
            return @"<!doctype html>
<html lang='ko'>
<head><meta charset='utf-8'><title>CatCam DC</title></head>
<body>
<script>
const TOKEN = '" + safeToken + @"';
let pc = null;
let dc = null;
let retryMs = 10000;
let retryTimer = null;

async function postJson(path, body) {
  try {
    await fetch(path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-CatCam-Token': TOKEN },
      body: JSON.stringify(body)
    });
  } catch (e) {}
}

function scheduleReconnect() {
  if (retryTimer) return;
  postJson('/api/dc-state', { connected: false });
  retryTimer = setTimeout(() => {
    retryTimer = null;
    connectDc();
  }, retryMs);
  retryMs = Math.min(60000, retryMs * 2);
}

async function connectDc() {
  if (pc) { try { pc.close(); } catch(e){} pc = null; dc = null; }
  try {
    pc = new RTCPeerConnection({ iceServers: [{ urls: 'stun:stun.l.google.com:19302' }] });
    dc = pc.createDataChannel('catcam-ai', { ordered: true });
    dc.onopen = () => {
      retryMs = 10000;
      postJson('/api/dc-state', { connected: true });
    };
    dc.onmessage = (ev) => {
      try {
        const msg = JSON.parse(ev.data);
        if (msg && msg.type === 'ai') postJson('/api/ai-event', msg);
      } catch (e) {}
    };
    dc.onclose = () => scheduleReconnect();
    pc.oniceconnectionstatechange = () => {
      const s = pc.iceConnectionState;
      if (s === 'disconnected' || s === 'failed' || s === 'closed') scheduleReconnect();
    };
    const offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    await new Promise(resolve => {
      if (pc.iceGatheringState === 'complete') return resolve();
      const check = () => {
        if (pc.iceGatheringState === 'complete') {
          pc.removeEventListener('icegatheringstatechange', check);
          resolve();
        }
      };
      pc.addEventListener('icegatheringstatechange', check);
      setTimeout(resolve, 3500);
    });
    const res = await fetch('/api/signal-dc', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-CatCam-Token': TOKEN },
      body: JSON.stringify({ offer: pc.localDescription.sdp })
    });
    const data = await res.json();
    if (data.error || !data.answer) {
      scheduleReconnect();
      return;
    }
    await pc.setRemoteDescription({ type: 'answer', sdp: data.answer });
  } catch (e) {
    scheduleReconnect();
  }
}
connectDc();
</script>
</body>
</html>";
        }

        private static string BuildHtml(PairCameraInfo cam, string sessionToken)
        {
            string title = WebUtility.HtmlEncode(cam != null ? (cam.Name ?? "냥캠 카메라") : "냥캠 카메라");
            string safeToken = WebUtility.HtmlEncode(sessionToken ?? "");
            return @"<!doctype html>
<html lang='ko'>
<head>
<meta charset='utf-8'>
<title>냥캠 라이브 - " + title + @"</title>
<style>
  body { margin:0; background:#12151C; color:#fff; font-family:'Malgun Gothic',sans-serif; display:flex; flex-direction:column; height:100vh; }
  header { padding:14px 20px; display:flex; align-items:center; justify-content:space-between; background:#191F28; }
  .title { font-size:16px; font-weight:700; display:flex; align-items:center; gap:8px; }
  .badge { font-size:12px; background:#3182F6; color:#fff; padding:4px 10px; border-radius:99px; }
  main { flex:1; display:flex; align-items:center; justify-content:center; position:relative; overflow:hidden; }
  video { width:100%; height:100%; object-fit:contain; background:#000; }
  #msg { position:absolute; background:rgba(25,31,40,.85); padding:14px 22px; border-radius:14px; font-size:14px; }
  button { background:#3182F6; color:#fff; border:none; border-radius:10px; padding:8px 14px; font-weight:700; cursor:pointer; }
</style>
</head>
<body>
<header>
  <div class='title'><span>" + title + @"</span><span id='st' class='badge'>연결 중...</span></div>
  <button onclick='connect()'>다시 연결</button>
</header>
<main>
  <video id='v' autoplay playsinline controls></video>
  <div id='msg'>카메라 폰과 P2P 연결을 맺고 있어요...</div>
</main>
<script>
let pc = null;
function setMsg(t, show) {
  const m = document.getElementById('msg');
  m.textContent = t;
  m.style.display = show ? 'block' : 'none';
}
async function connect() {
  if (pc) { try { pc.close(); } catch(e){} }
  document.getElementById('st').textContent = '연결 중...';
  setMsg('카메라 폰과 연결하는 중...', true);
  try {
    pc = new RTCPeerConnection({ iceServers: [{ urls: 'stun:stun.l.google.com:19302' }] });
    pc.addTransceiver('video', { direction: 'recvonly' });
    pc.addTransceiver('audio', { direction: 'recvonly' });
    pc.ontrack = (ev) => {
      const v = document.getElementById('v');
      if (ev.streams && ev.streams[0]) v.srcObject = ev.streams[0];
      setMsg('', false);
      document.getElementById('st').textContent = 'LIVE';
    };
    const offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    await new Promise(resolve => {
      if (pc.iceGatheringState === 'complete') return resolve();
      const check = () => { if (pc.iceGatheringState === 'complete') { pc.removeEventListener('icegatheringstatechange', check); resolve(); } };
      pc.addEventListener('icegatheringstatechange', check);
      setTimeout(resolve, 3500);
    });
    const res = await fetch('/api/signal', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-CatCam-Token': '" + safeToken + @"' },
      body: JSON.stringify({ offer: pc.localDescription.sdp })
    });
    const data = await res.json();
    if (data.error) {
      document.getElementById('st').textContent = '연결 안 됨';
      setMsg(data.error, true);
      return;
    }
    await pc.setRemoteDescription({ type: 'answer', sdp: data.answer });
  } catch (e) {
    document.getElementById('st').textContent = '오류';
    setMsg('연결 오류: ' + e, true);
  }
}
connect();
</script>
</body>
</html>";
        }

        public void Dispose()
        {
            _running = false;
            StopBackgroundDataChannel();
            try
            {
                if (_listener != null) _listener.Stop();
            }
            catch { }
        }
    }
}
