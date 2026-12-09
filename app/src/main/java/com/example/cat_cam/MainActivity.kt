package com.example.cat_cam

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.glance.appwidget.GlanceAppWidgetManager
import com.example.cat_cam.camera.CameraModeScreen
import com.example.cat_cam.data.CatStatusStore
import com.example.cat_cam.data.DeviceRole
import com.example.cat_cam.data.DeviceRoleStore
import com.example.cat_cam.pairing.PairInfo
import com.example.cat_cam.pairing.PairingStore
import com.example.cat_cam.data.FakeSnapshot
import com.example.cat_cam.data.relativeTimeText
import com.example.cat_cam.live.CatLiveUpdateNotifier
import com.example.cat_cam.live.FloatingCatService
import com.example.cat_cam.ui.AnimatedCatScene
import com.example.cat_cam.ui.TossIcon
import com.example.cat_cam.ui.TossIconKind
import com.example.cat_cam.ui.theme.Cat_camTheme
import com.example.cat_cam.ui.theme.TossTileGray
import com.example.cat_cam.ui.theme.TossWhite
import com.example.cat_cam.usage.UsageLog
import com.example.cat_cam.viewer.LiveViewCard
import com.example.cat_cam.widget.CatCamWidgetReceiver
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        CatStatusStore.load(this)
        CatLiveUpdateNotifier.ensureChannel(this)
        DeviceRoleStore.load(this)
        PairingStore.load(this)
        UsageLog.ensureSignedIn(this)
        handlePairingLink(intent)
        setContent {
            Cat_camTheme {
                val role by DeviceRoleStore.role.collectAsState()
                val context = LocalContext.current
                val changeRole = { DeviceRoleStore.set(context, DeviceRole.UNSET) }
                when (role) {
                    DeviceRole.UNSET -> Scaffold(Modifier.fillMaxSize()) { p ->
                        RoleSelectScreen(
                            onSelect = { DeviceRoleStore.set(context, it) },
                            modifier = Modifier.padding(p),
                        )
                    }
                    DeviceRole.CAMERA -> CameraModeScreen(onChangeRole = changeRole)
                    DeviceRole.VIEWER -> Scaffold(Modifier.fillMaxSize()) { p ->
                        CatCamScreen(onChangeRole = changeRole, modifier = Modifier.padding(p))
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handlePairingLink(intent)
    }

    /**
     * 카메라 폰 QR(catcam://pair?...)을 폰 기본 카메라 앱으로 찍어서 들어온 경우:
     * 이 기기를 뷰어로 정하고 그 카메라와 연동한다.
     */
    private fun handlePairingLink(intent: Intent?) {
        val info = PairInfo.parse(intent?.data?.toString()) ?: return
        if (PairingStore.addCamera(this, info) == PairingStore.AddResult.FULL) {
            android.widget.Toast.makeText(
                this, "카메라는 ${PairingStore.MAX_CAMERAS}대까지 연동할 수 있어요", android.widget.Toast.LENGTH_LONG,
            ).show()
        }
        DeviceRoleStore.set(this, DeviceRole.VIEWER)
        intent?.data = null
    }
}

/** 다른 앱을 쓰는 동안에도 화면 위를 돌아다니는 고양이 창 켜기/끄기. */
@Composable
private fun FloatingCatCard() {
    val context = LocalContext.current
    val running by FloatingCatService.running.collectAsState()
    val askPermission = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        if (FloatingCatService.canDraw(context)) FloatingCatService.start(context)
    }
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TossIcon(TossIconKind.FloatingPip, size = 24.dp)
                Text("떠다니는 치즈", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            }
            Text(
                "다른 앱을 쓰는 동안에도 치즈 캠 창이 화면 위를 돌아다녀요. " +
                    "끌어서 옮기고, 탭하면 앱이 열리고, 길게 누르면 꺼져요.",
                style = MaterialTheme.typography.bodySmall,
            )
            if (running) {
                OutlinedButton(onClick = { FloatingCatService.stop(context) }) { Text("끄기") }
            } else {
                Button(onClick = {
                    if (FloatingCatService.canDraw(context)) FloatingCatService.start(context)
                    else askPermission.launch(FloatingCatService.permissionIntent(context))
                }) { Text("띄우기") }
            }
        }
    }
}

/** 처음 실행 시: 이 기기를 카메라(공기계)로 쓸지, 뷰어(내 폰)로 쓸지 고른다. */
@Composable
fun RoleSelectScreen(onSelect: (DeviceRole) -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxSize().background(TossWhite).padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            TossIcon(TossIconKind.CatMascot, size = 38.dp)
            Text("냥캠", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
        }
        Text("이 기기를 어떻게 쓸까요?")
        RoleCard(TossIconKind.CameraDevice, "카메라로 쓰기", "집에 두는 공기계. 반려동물을 촬영해요.") { onSelect(DeviceRole.CAMERA) }
        RoleCard(TossIconKind.ViewerPhone, "보는 폰으로 쓰기", "밖에서 카메라 영상을 봐요.") { onSelect(DeviceRole.VIEWER) }
    }
}

@Composable
private fun RoleCard(icon: TossIconKind, title: String, desc: String, onClick: () -> Unit) {
    Card(onClick = onClick, modifier = Modifier.fillMaxWidth()) {
        Row(
            Modifier.padding(20.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            TossIcon(icon, size = 36.dp)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                Text(desc, style = MaterialTheme.typography.bodyMedium)
            }
        }
    }
}

@Composable
fun CatCamScreen(onChangeRole: () -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val status by CatStatusStore.state.collectAsState()
    val snapshot = remember(status.snapshotVersion) { CatStatusStore.loadSnapshot(context, 960) }

    val notifPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        scope.launch { CatStatusStore.setLiveUpdateEnabled(context, status.liveUpdateEnabled) }
    }
    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= 33) notifPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    Column(
        modifier = modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            TossIcon(TossIconKind.CatMascot, size = 32.dp)
            Text("냥캠", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
        }

        LiveViewCard()

        Card(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .aspectRatio(2f / 1f)
                        .clip(RoundedCornerShape(14.dp))
                        .background(TossTileGray),
                    contentAlignment = Alignment.Center,
                ) {
                    when {
                        status.detected -> AnimatedCatScene(
                            modifier = Modifier.fillMaxSize(),
                            confidence = status.confidence,
                            cameraLabel = status.cameraName,
                        )
                        snapshot != null -> Image(
                            snapshot.asImageBitmap(), contentDescription = "최근 스냅샷",
                            contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize(),
                        )
                        else -> Text("아직 스냅샷이 없어요")
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    TossIcon(if (status.detected) TossIconKind.CatMascot else TossIconKind.SleepMoon, size = 24.dp)
                    Text(
                        if (status.detected) "치즈 감지 중 (${status.cameraName})" else "자리 비움",
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.Bold,
                    )
                }
                Text("마지막 목격: ${relativeTimeText(status.lastSeenMillis)}")
            }
        }

        FloatingCatCard()

        Text("테스트 (카메라 연결 전)", style = MaterialTheme.typography.titleSmall)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(onClick = {
                scope.launch {
                    CatStatusStore.reportDetection(context, detected = true, snapshot = FakeSnapshot.create())
                }
            }) { Text("치즈 감지됨") }
            OutlinedButton(onClick = {
                scope.launch { CatStatusStore.reportDetection(context, detected = false) }
            }) { Text("자리 비움") }
        }

        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("잠금화면 실시간 알림", fontWeight = FontWeight.Bold)
                Text(
                    "Android 16 이상은 상태 표시줄 칩(Live Update)으로 표시돼요",
                    style = MaterialTheme.typography.bodySmall,
                )
            }
            Switch(
                checked = status.liveUpdateEnabled,
                onCheckedChange = { on -> scope.launch { CatStatusStore.setLiveUpdateEnabled(context, on) } },
            )
        }

        if (Build.VERSION.SDK_INT >= 36 && status.liveUpdateEnabled &&
            !CatLiveUpdateNotifier.canPostPromoted(context)
        ) {
            OutlinedButton(onClick = {
                context.startActivity(
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName),
                )
            }) { Text("Live Update 허용하러 가기") }
        }

        OutlinedButton(onClick = {
            scope.launch {
                GlanceAppWidgetManager(context)
                    .requestPinGlanceAppWidget(CatCamWidgetReceiver::class.java)
            }
        }) { Text("홈 화면에 위젯 추가") }

        OutlinedButton(onClick = onChangeRole) { Text("역할 바꾸기") }
    }
}
