package com.example.cat_cam.camera

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.view.WindowManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleOwner
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material3.TextButton
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.mutableStateMapOf
import com.example.cat_cam.pairing.Admission
import com.example.cat_cam.pairing.PairingStore
import com.example.cat_cam.pairing.ViewerMember
import com.example.cat_cam.ui.NameDialog
import com.example.cat_cam.ui.TossIcon
import com.example.cat_cam.ui.TossIconKind
import com.example.cat_cam.ui.theme.TossBlueText
import com.example.cat_cam.ui.theme.TossGreen
import com.example.cat_cam.ui.theme.TossRed
import com.example.cat_cam.webrtc.CameraReply
import com.example.cat_cam.webrtc.RejectCode
import com.example.cat_cam.webrtc.ViewerOffer
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import com.example.cat_cam.pairing.Qr
import com.example.cat_cam.webrtc.CameraStreamer
import com.example.cat_cam.webrtc.CloudSignaling
import com.example.cat_cam.webrtc.LanSignalingServer
import com.example.cat_cam.webrtc.Rtc
import com.example.cat_cam.webrtc.VideoView
import com.example.cat_cam.webrtc.rememberVideoRenderer
import org.webrtc.PeerConnection.PeerConnectionState

/**
 * 공기계(카메라 역할) 화면.
 * 2단계: 후면 카메라를 WebRTC로 내보내고, 같은 와이파이의 뷰어가 이 폰 IP로 접속하면 영상을 보낸다.
 */
@Composable
fun CameraModeScreen(onChangeRole: () -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    var granted by remember {
        mutableStateOf(
            ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) ==
                PackageManager.PERMISSION_GRANTED,
        )
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        granted = it
    }
    LaunchedEffect(Unit) { if (!granted) permission.launch(Manifest.permission.CAMERA) }

    // CCTV는 계속 켜져 있어야 하니까 이 화면에 있는 동안 화면 꺼짐 방지.
    DisposableEffect(Unit) {
        val window = (context as? Activity)?.window
        window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        onDispose { window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
    }

    Box(modifier.fillMaxSize().background(Color.Black)) {
        if (granted) {
            LiveCamera(Modifier.fillMaxSize())
        } else {
            Column(
                Modifier.align(Alignment.Center).padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text("카메라 권한이 필요해요", color = Color.White)
                Button(onClick = { permission.launch(Manifest.permission.CAMERA) }) { Text("권한 허용") }
            }
        }

        OutlinedButton(
            onClick = onChangeRole,
            modifier = Modifier.align(Alignment.BottomCenter).safeDrawingPadding().padding(24.dp),
        ) { Text("역할 바꾸기", color = Color.White) }
    }
}

@Composable
private fun LiveCamera(modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val renderer = rememberVideoRenderer()
    // 뷰어ID → 연결 상태 (보는 사람 목록에 "보는 중" 표시).
    val viewerStates = remember { mutableStateMapOf<String, PeerConnectionState>() }
    val members by PairingStore.members.collectAsState()
    val cameraName by PairingStore.cameraName.collectAsState()
    // Firebase가 있으면 외부망(Firestore), 없으면 같은 와이파이(LAN) 시그널링.
    val cloud = remember { CloudSignaling.isAvailable(context) }
    val ip = remember { Rtc.localIpv4() }
    // "새 QR"로 비밀키가 바뀌면 올라간다 → Firestore 방도 새로 구독.
    var keyVersion by remember { mutableIntStateOf(0) }
    val streamer = remember { CameraStreamer(context) }

    // 뷰어 연결 요청 처리: 보는 사람 3명 제한·내보낸 사람 확인 후 answer.
    val handleOffer: suspend (ViewerOffer) -> CameraReply = { offer ->
        when (PairingStore.admit(context, offer.viewerId, offer.viewerName, offer.device)) {
            Admission.FULL -> CameraReply.Rejected(RejectCode.FULL)
            Admission.REMOVED -> CameraReply.Rejected(RejectCode.REMOVED)
            Admission.OK -> CameraReply.Answer(
                streamer.answer(offer.viewerId, offer.sdp),
                PairingStore.cameraName.value,
            )
        }
    }

    DisposableEffect(renderer) {
        streamer.apply {
            onPeerState = { id, state -> scope.launch { viewerStates[id] = state } }
            startCapture(renderer)
        }
        val server = if (cloud) null else LanSignalingServer(
            authorize = { PairingStore.isValidKey(context, it) },
            onOffer = handleOffer,
        ).apply { start(scope) }
        // 화면이 보일 때만 카메라 켜기 (잠금/백그라운드에선 OS가 카메라를 막는다).
        val lifecycle = (context as LifecycleOwner).lifecycle
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> streamer.resumeCapture()
                Lifecycle.Event.ON_STOP -> streamer.pauseCapture()
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            server?.stop()
            streamer.stop()
        }
    }

    if (cloud) {
        DisposableEffect(keyVersion) {
            val info = PairingStore.cameraInfo(context, host = "")
            val registration = CloudSignaling.listenAsCamera(info, scope, handleOffer)
            onDispose { registration.remove() }
        }
    }

    val watching = viewerStates.count { it.value == PeerConnectionState.CONNECTED }

    // "○○님이 말하는 중": 받는 소리 크기를 0.4초마다 보고, 말이 끊겨도 1.2초는 표시를 유지 (깜빡임 방지).
    var talkers by remember { mutableStateOf(emptyList<String>()) }
    LaunchedEffect(watching > 0) {
        if (watching == 0) { talkers = emptyList(); return@LaunchedEffect }
        val lastHeard = HashMap<String, Long>()
        while (true) {
            val now = System.currentTimeMillis()
            runCatching { streamer.talkingViewers() }.getOrDefault(emptySet()).forEach { lastHeard[it] = now }
            lastHeard.entries.removeAll { now - it.value > 1_200 }
            talkers = lastHeard.keys.sorted()
            delay(400)
        }
    }
    var showQr by remember { mutableStateOf(true) }
    var showViewers by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf(false) }
    // 처음 누가 붙으면 QR을 자동으로 숨긴다 (가족 초대는 "연동 QR"로 다시 띄운다).
    LaunchedEffect(watching > 0) { if (watching > 0) showQr = false }

    Box(modifier) {
        VideoView(renderer, Modifier.fillMaxSize())
        Column(
            Modifier.align(Alignment.TopStart).safeDrawingPadding().padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Pill("● $cameraName", Color(0xD9191F28))
            if (!cloud && ip == null) Pill("와이파이에 연결해 주세요", Color(0x99000000))
            // 지금 보고 있는 사람 이름 (연결된 사람만).
            val watchingNames = viewerStates.filterValues { it == PeerConnectionState.CONNECTED }.keys
                .map { id -> members.firstOrNull { it.id == id }?.name ?: PairingStore.DEFAULT_VIEWER_NAME }
                .sorted()
            Pill(
                when {
                    watchingNames.isNotEmpty() -> "보는 중: ${watchingNames.joinToString(", ")}"
                    viewerStates.values.any { it == PeerConnectionState.CONNECTING || it == PeerConnectionState.NEW } ->
                        "연결 중…"
                    else -> "지금 보는 사람 없음"
                },
                Color(0x99000000),
            )
            if (talkers.isNotEmpty()) {
                val names = talkers.map { id -> members.firstOrNull { it.id == id }?.name ?: PairingStore.DEFAULT_VIEWER_NAME }
                Pill("${names.joinToString("님, ")}님이 말하는 중", Color(0xD92EB875))
            }
        }
        Column(
            Modifier.align(Alignment.TopEnd).safeDrawingPadding().padding(16.dp),
            horizontalAlignment = Alignment.End,
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (!showQr) Button(onClick = { showQr = true; showViewers = false }) { Text("연동 QR") }
            Button(onClick = { showViewers = !showViewers; showQr = false }) {
                // 지금 실제로 보고 있는 사람 수 (등록된 사람 수는 눌러서 들어간 목록에서).
                Text("보는 사람 $watching/${PairingStore.MAX_VIEWERS}")
            }
        }

        // 외부망 모드면 QR에 IP를 안 넣는다 (카메라 ID·비밀키로 Firestore 방을 찾는다).
        val qrHost = if (cloud) "" else ip
        if (showQr && qrHost != null) {
            PairingQrCard(
                host = qrHost,
                version = keyVersion,
                cameraName = cameraName,
                memberCount = members.size,
                onRename = { renaming = true },
                onResetKey = {
                    streamer.disconnectAll()
                    viewerStates.clear()
                    PairingStore.resetCameraKey(context)
                    keyVersion++
                },
                onClose = { showQr = false },
                modifier = Modifier.align(Alignment.Center),
            )
        } else if (showViewers) {
            ViewersCard(
                members = members,
                states = viewerStates,
                onRemove = { id ->
                    streamer.disconnect(id)
                    PairingStore.removeMember(context, id)
                },
                onClose = { showViewers = false },
                modifier = Modifier.align(Alignment.Center),
            )
        }
    }

    if (renaming) {
        NameDialog(
            title = "카메라 이름",
            initial = cameraName,
            onDismiss = { renaming = false },
            onSave = { PairingStore.setCameraName(context, it); renaming = false },
        )
    }
}

/** 뷰어 폰으로 찍을 연동 QR. 안에 카메라 ID·비밀키(·같은 와이파이 모드면 IP)·카메라 이름이 들어 있다. */
@Composable
private fun PairingQrCard(
    host: String,
    version: Int,
    cameraName: String,
    memberCount: Int,
    onRename: () -> Unit,
    onResetKey: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val qr = remember(host, version, cameraName) {
        Qr.encode(PairingStore.cameraInfo(context, host).toUri()).asImageBitmap()
    }
    Column(
        modifier
            .padding(24.dp)
            .background(Color.White, RoundedCornerShape(20.dp))
            .padding(20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("보는 폰으로 QR을 찍어주세요", fontWeight = FontWeight.Bold, color = Color.Black)
        Text(
            "가족 ${PairingStore.MAX_VIEWERS}명까지 같은 QR을 찍으면 돼요 (지금 ${memberCount}명)",
            style = MaterialTheme.typography.bodySmall,
            color = Color.DarkGray,
        )
        Image(qr, contentDescription = "연동 QR", modifier = Modifier.size(240.dp))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            TossIcon(TossIconKind.CameraDevice, size = 20.dp)
            Text(cameraName, color = Color.Black, fontWeight = FontWeight.Bold)
            TextButton(onClick = onRename) { Text("이름 바꾸기", color = TossBlueText) }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = onResetKey) { Text("새 QR (모두 연동 해제)", color = TossBlueText) }
            TextButton(onClick = onClose) { Text("닫기", color = TossBlueText) }
        }
    }
}

/**
 * 이 카메라에 등록된 보는 사람 목록 (최대 3명): 별명, 기기, 지금 보는 중인지.
 * 등록 해제하면 바로 끊기고, "새 QR"을 만들기 전까지 그 기기는 다시 못 들어온다.
 */
@Composable
private fun ViewersCard(
    members: List<ViewerMember>,
    states: Map<String, PeerConnectionState>,
    onRemove: (String) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var confirm by remember { mutableStateOf<ViewerMember?>(null) }
    Column(
        modifier
            .padding(24.dp)
            .background(Color.White, RoundedCornerShape(20.dp))
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(
            "등록된 사람 ${members.size}/${PairingStore.MAX_VIEWERS}",
            fontWeight = FontWeight.Bold,
            color = Color.Black,
        )
        Text(
            "지금 보는 중 ${members.count { states[it.id] == PeerConnectionState.CONNECTED }}명",
            style = MaterialTheme.typography.bodySmall,
            color = Color.DarkGray,
        )
        if (members.isEmpty()) {
            Text("아직 아무도 등록하지 않았어요. '연동 QR'을 보여주세요.", color = Color.DarkGray)
        }
        members.forEach { m ->
            val watching = states[m.id] == PeerConnectionState.CONNECTED
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                TossIcon(TossIconKind.PersonAvatar, size = 30.dp)
                Column(Modifier.weight(1f)) {
                    Text(m.name, color = Color.Black, fontWeight = FontWeight.Bold)
                    Text(
                        m.device.ifBlank { "기기 정보 없음 (앱 업데이트 전 등록)" },
                        style = MaterialTheme.typography.bodySmall,
                        color = Color.DarkGray,
                    )
                    Text(
                        if (watching) "● 지금 보는 중" else "○ 대기 중",
                        style = MaterialTheme.typography.bodySmall,
                        color = if (watching) TossGreen else Color.Gray,
                    )
                }
                TextButton(onClick = { confirm = m }) { Text("등록 해제", color = TossRed) }
            }
        }
        TextButton(onClick = onClose, modifier = Modifier.align(Alignment.End)) {
            Text("닫기", color = TossBlueText)
        }
    }
    confirm?.let { m ->
        AlertDialog(
            onDismissRequest = { confirm = null },
            title = { Text("'${m.name}' 등록을 해제할까요?") },
            text = {
                Text(
                    (if (m.device.isNotBlank()) "기기: ${m.device}\n" else "") +
                        "지금 보고 있으면 바로 끊겨요. 이 기기가 다시 보려면 '새 QR'을 만들어 다시 찍어야 해요.",
                )
            },
            confirmButton = {
                TextButton(onClick = { onRemove(m.id); confirm = null }) { Text("해제", color = Color(0xFFD32F2F)) }
            },
            dismissButton = { TextButton(onClick = { confirm = null }) { Text("취소") } },
        )
    }
}

@Composable
private fun Pill(text: String, bg: Color) {
    Text(
        text,
        color = Color.White,
        style = MaterialTheme.typography.labelLarge,
        modifier = Modifier
            .background(bg, RoundedCornerShape(50))
            .padding(horizontal = 12.dp, vertical = 6.dp),
    )
}
