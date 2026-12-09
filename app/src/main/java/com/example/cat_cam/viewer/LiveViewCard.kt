package com.example.cat_cam.viewer

import android.Manifest
import android.content.pm.PackageManager
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.style.TextAlign
import androidx.core.content.ContextCompat
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleOwner
import com.example.cat_cam.pairing.PairInfo
import com.example.cat_cam.pairing.PairingStore
import com.example.cat_cam.pairing.Qr
import com.example.cat_cam.pairing.SavedCamera
import com.example.cat_cam.ui.NameDialog
import com.example.cat_cam.ui.TossIcon
import com.example.cat_cam.ui.TossIconKind
import com.example.cat_cam.ui.theme.TossBlueSoft
import com.example.cat_cam.ui.theme.TossBlueText
import com.example.cat_cam.ui.theme.TossInk500
import com.example.cat_cam.ui.theme.TossRed
import com.example.cat_cam.ui.theme.TossTileGray
import com.example.cat_cam.usage.UsageLog
import com.example.cat_cam.webrtc.CameraOfflineException
import com.example.cat_cam.webrtc.CloudSignaling
import com.example.cat_cam.webrtc.VideoView
import com.example.cat_cam.webrtc.ViewerClient
import com.example.cat_cam.webrtc.ViewerRejectedException
import com.example.cat_cam.webrtc.rememberVideoRenderer
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.webrtc.PeerConnection.PeerConnectionState
import java.util.concurrent.atomic.AtomicReference

/** QR을 찍어 카메라를 추가한다. 실패하면 사람이 읽을 문구를 [onError]로. */
fun scanAndAddCamera(context: android.content.Context, onError: (String?) -> Unit) {
    onError(null)
    Qr.scan(context) { raw ->
        if (raw == null) return@scan
        val info = PairInfo.parse(raw)
        onError(
            when {
                info == null -> "냥캠 카메라 QR이 아니에요"
                PairingStore.addCamera(context, info) == PairingStore.AddResult.FULL ->
                    "카메라는 ${PairingStore.MAX_CAMERAS}대까지 연동할 수 있어요. 하나를 연동 해제한 뒤 추가해 주세요."
                else -> null
            },
        )
    }
}

/**
 * 뷰어 폰의 실시간 보기 카드.
 * 카메라를 최대 3대까지 연동해 두고 골라서 본다. 고른 카메라는 들어오자마자 자동으로 연결된다.
 */
@Composable
fun LiveViewCard(modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val cameras by PairingStore.cameras.collectAsState()
    val selectedId by PairingStore.selectedId.collectAsState()
    val myName by PairingStore.myName.collectAsState()
    var scanError by remember { mutableStateOf<String?>(null) }
    var editingMyName by remember { mutableStateOf(false) }

    Card(modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TossIcon(TossIconKind.LiveStream, size = 22.dp)
                Text("실시간 보기", fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                TextButton(onClick = { editingMyName = true }) {
                    TossIcon(TossIconKind.PersonAvatar, size = 18.dp)
                    Text("  $myName")
                }
            }
            if (cameras.isEmpty()) {
                Text("아직 연동된 카메라가 없어요. 카메라 폰 화면의 QR을 찍어주세요.")
                Button(onClick = { scanAndAddCamera(context) { scanError = it } }) { Text("카메라 연동하기 (QR 스캔)") }
            } else {
                Row(
                    Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    cameras.forEach { cam ->
                        FilterChip(
                            selected = cam.id == selectedId,
                            onClick = { PairingStore.select(context, cam.id) },
                            label = { Text(cam.displayName) },
                        )
                    }
                    if (cameras.size < PairingStore.MAX_CAMERAS) {
                        AssistChip(
                            onClick = { scanAndAddCamera(context) { scanError = it } },
                            label = { Text("+ 카메라 추가") },
                        )
                    }
                }
                val camera = cameras.firstOrNull { it.id == selectedId } ?: cameras.first()
                key(camera.id) { PairedCameraView(camera) }
            }
            scanError?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        }
    }

    if (editingMyName) {
        NameDialog(
            title = "내 별명 (카메라 폰에 보여요)",
            initial = myName,
            hint = "예: 엄마, 아빠",
            onDismiss = { editingMyName = false },
            onSave = { PairingStore.setMyName(context, it); editingMyName = false },
        )
    }
}

@Composable
private fun PairedCameraView(saved: SavedCamera) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val renderer = rememberVideoRenderer(mediaOverlay = true)
    val client = remember { ViewerClient(context) }
    // 별명·이름이 바뀌어도 다시 연결하지 않도록 최신 값만 읽는다.
    val current by rememberUpdatedState(saved)
    // 지금 연결 시도의 사용량 기록 (끝날 때 Firestore에 1번 쓴다).
    val usage = remember { AtomicReference<UsageLog.Session?>(null) }
    val endUsage = { usage.getAndSet(null)?.finish() }
    // 진행 중인 연결 시도 (끊을 때 아직 연결 중이면 같이 취소).
    val connectJob = remember { AtomicReference<Job?>(null) }
    var status by remember { mutableStateOf("연결 안 됨") }
    var connected by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf(false) }
    var sharing by remember { mutableStateOf(false) }
    var confirmUnpair by remember { mutableStateOf(false) }
    val cloud = remember { CloudSignaling.isAvailable(context) }
    val disconnect = {
        connected = false
        connectJob.getAndSet(null)?.cancel()
        endUsage()
        client.close()
    }
    DisposableEffect(client) {
        onDispose { disconnect() }
    }

    val connect: () -> Unit = {
        status = "연결 중…"
        connected = false
        connectJob.getAndSet(null)?.cancel()
        endUsage()
        client.close()
        val camera = current.info
        val session = UsageLog.Session(context, camera.id).also { usage.set(it) }
        connectJob.set(scope.launch {
            runCatching {
                val name = client.connect(
                    camera,
                    viewerId = PairingStore.viewerId(context),
                    viewerName = PairingStore.myName.value,
                    sink = renderer,
                ) { state ->
                    when (state) {
                        PeerConnectionState.CONNECTED -> {
                            session.onConnected()
                            // 연결 경로·수신량을 10초마다 갱신 (끝날 때 마지막 값이 기록된다).
                            scope.launch {
                                delay(2_000)
                                while (session.isOpen) {
                                    runCatching { client.linkStats() }.getOrNull()?.let(session::updateLink)
                                    delay(10_000)
                                }
                            }
                        }
                        PeerConnectionState.FAILED, PeerConnectionState.CLOSED -> session.finish()
                        else -> Unit
                    }
                    connected = state == PeerConnectionState.CONNECTED
                    status = when (state) {
                        PeerConnectionState.CONNECTED -> "연결됨"
                        PeerConnectionState.FAILED ->
                            if (cloud) "연결 실패 (이 망에선 직접 연결이 막혀 있을 수 있어요)"
                            else "연결 실패 (같은 와이파이인지 확인)"
                        PeerConnectionState.DISCONNECTED,
                        PeerConnectionState.CLOSED -> "연결 끊김"
                        else -> "연결 중…"
                    }
                }
                name?.let { PairingStore.updateCameraName(context, camera.id, it) }
            }.onFailure {
                session.finish()
                if (it is CancellationException) return@onFailure // 직접 끊음 (홈으로 나감 등)
                status = when {
                    it is SecurityException -> "인증 오류: ${it.message}"
                    it is ViewerRejectedException -> "접속 제한: ${it.message}"
                    it is CameraOfflineException -> it.message.orEmpty() +
                        " (카메라에서 '새 QR'을 눌렀다면 QR을 다시 찍어주세요)"
                    cloud -> "인터넷 연결을 확인해 주세요. (${it.message})"
                    else -> "카메라를 못 찾았어요. 같은 와이파이인지, 카메라 앱이 켜져 있는지 확인해 주세요. " +
                        "(IP가 바뀌었으면 연동 해제 후 QR을 다시 찍어주세요)"
                }
            }
        })
    }
    // 화면이 안 보이면 (홈으로 나감·화면 꺼짐) 바로 끊고, 다시 보이면 자동 재연결.
    // 처음 들어올 때의 자동 연결도 ON_START가 맡는다 (observer를 달면 현재 상태까지 이벤트가 온다).
    DisposableEffect(saved.id) {
        val lifecycle = (context as LifecycleOwner).lifecycle
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> connect()
                Lifecycle.Event.ON_STOP -> {
                    disconnect()
                    renderer.clearImage()
                    status = "연결 안 됨"
                }
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }

    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        TossIcon(TossIconKind.CameraDevice, size = 22.dp)
        Column(Modifier.weight(1f)) {
            Text(saved.displayName, fontWeight = FontWeight.Bold)
            if (saved.alias != null && saved.alias != saved.info.name) {
                Text("카메라 이름: ${saved.info.name}", style = MaterialTheme.typography.bodySmall)
            }
        }
        TextButton(onClick = { renaming = true }) { Text("별명") }
    }
    Box(
        Modifier
            .fillMaxWidth()
            .aspectRatio(16f / 9f)
            .clip(RoundedCornerShape(12.dp))
            .background(Color.Black),
    ) {
        VideoView(renderer, Modifier.fillMaxSize())
    }
    Text(status, style = MaterialTheme.typography.bodySmall)
    TalkButton(enabled = connected, onTalking = client::setTalking)
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = connect) { Text("다시 연결") }
        OutlinedButton(onClick = {
            disconnect()
            renderer.clearImage()
            status = "연결 안 됨"
        }) { Text("끊기") }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        TextButton(onClick = { sharing = true }) { Text("가족 초대 QR") }
        TextButton(onClick = { confirmUnpair = true }) { Text("연동 해제") }
    }

    if (renaming) {
        NameDialog(
            title = "카메라 별명 (나만 보여요)",
            initial = saved.displayName,
            hint = saved.info.name,
            onDismiss = { renaming = false },
            onSave = { PairingStore.renameCamera(context, saved.id, it); renaming = false },
        )
    }
    if (sharing) {
        val qr = remember(saved.info) { Qr.encode(saved.info.toUri()).asImageBitmap() }
        AlertDialog(
            onDismissRequest = { sharing = false },
            title = { Text("가족 초대 QR") },
            text = {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("가족 폰의 냥캠 앱(또는 기본 카메라)으로 찍으면 '${saved.info.name}'을 같이 볼 수 있어요. " +
                        "한 카메라는 ${PairingStore.MAX_VIEWERS}명까지 볼 수 있어요.")
                    Box(Modifier.background(Color.White).padding(8.dp)) {
                        Image(qr, contentDescription = "가족 초대 QR", modifier = Modifier.size(220.dp))
                    }
                }
            },
            confirmButton = { TextButton(onClick = { sharing = false }) { Text("닫기") } },
        )
    }
    if (confirmUnpair) {
        AlertDialog(
            onDismissRequest = { confirmUnpair = false },
            title = { Text("'${saved.displayName}' 연동을 해제할까요?") },
            text = { Text("다시 보려면 QR을 다시 찍어야 해요.") },
            confirmButton = {
                TextButton(onClick = {
                    confirmUnpair = false
                    disconnect()
                    PairingStore.removeCamera(context, saved.id)
                }) { Text("해제") }
            },
            dismissButton = { TextButton(onClick = { confirmUnpair = false }) { Text("취소") } },
        )
    }
}

/**
 * "누르고 말하기": 누르는 동안만 내 목소리가 카메라 폰 스피커로 나간다 (떼면 바로 꺼짐).
 * 처음 누를 때 마이크 권한을 묻는다. 잡음·에코 제거는 WebRTC가 해 준다 (Rtc.audioDevice).
 */
@Composable
private fun TalkButton(enabled: Boolean, onTalking: (Boolean) -> Unit) {
    val context = LocalContext.current
    var talking by remember { mutableStateOf(false) }
    val currentOnTalking by rememberUpdatedState(onTalking)
    val askMic = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        Toast.makeText(
            context,
            if (ok) "이제 버튼을 누르고 있는 동안 말하면 돼요" else "말하기를 쓰려면 마이크 권한이 필요해요",
            Toast.LENGTH_SHORT,
        ).show()
    }
    // 연결이 끊기면 말하기도 끈다.
    DisposableEffect(enabled) {
        onDispose { if (talking) { talking = false; currentOnTalking(false) } }
    }
    val bg = when {
        !enabled -> TossTileGray
        talking -> TossRed
        else -> TossBlueSoft
    }
    val fg = when {
        !enabled -> TossInk500
        talking -> Color.White
        else -> TossBlueText
    }
    Box(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(bg)
            .pointerInput(enabled) {
                if (!enabled) return@pointerInput
                detectTapGestures(onPress = {
                    val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
                        PackageManager.PERMISSION_GRANTED
                    if (!granted) {
                        askMic.launch(Manifest.permission.RECORD_AUDIO)
                        return@detectTapGestures
                    }
                    talking = true
                    currentOnTalking(true)
                    try {
                        tryAwaitRelease()
                    } finally {
                        talking = false
                        currentOnTalking(false)
                    }
                })
            }
            .padding(vertical = 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            when {
                !enabled -> "연결되면 말할 수 있어요"
                talking -> "말하는 중… (떼면 꺼져요)"
                else -> "누르고 있는 동안 말하기"
            },
            color = fg,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center,
        )
    }
}
