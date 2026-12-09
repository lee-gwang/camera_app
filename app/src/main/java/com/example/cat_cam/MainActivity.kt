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
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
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
import com.example.cat_cam.data.FakeSnapshot
import com.example.cat_cam.data.relativeTimeText
import com.example.cat_cam.live.CatLiveUpdateNotifier
import com.example.cat_cam.live.FloatingCatService
import com.example.cat_cam.pairing.PairInfo
import com.example.cat_cam.pairing.PairingStore
import com.example.cat_cam.ui.AnimatedCatScene
import com.example.cat_cam.ui.TossIcon
import com.example.cat_cam.ui.TossIconKind
import com.example.cat_cam.ui.theme.Cat_camTheme
import com.example.cat_cam.ui.theme.TossBorder
import com.example.cat_cam.ui.theme.TossInk500
import com.example.cat_cam.ui.theme.TossPageBg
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
                    DeviceRole.VIEWER -> ViewerTabShell(onChangeRole = changeRole)
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handlePairingLink(intent)
    }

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

@Composable
private fun ViewerTabShell(onChangeRole: () -> Unit) {
    var tab by remember { mutableIntStateOf(0) }
    Scaffold(
        modifier = Modifier.fillMaxSize(),
        containerColor = if (tab == 0) TossPageBg else TossWhite,
        bottomBar = {
            NavigationBar(containerColor = TossWhite) {
                NavigationBarItem(
                    selected = tab == 0,
                    onClick = { tab = 0 },
                    icon = { TossIcon(TossIconKind.LiveStream, size = 22.dp) },
                    label = { Text("홈") },
                )
                NavigationBarItem(
                    selected = tab == 1,
                    onClick = { tab = 1 },
                    icon = { TossIcon(TossIconKind.FloatingPip, size = 22.dp) },
                    label = { Text("설정") },
                )
            }
        },
    ) { p ->
        if (tab == 0) {
            CatCamHomeScreen(modifier = Modifier.padding(p))
        } else {
            CatCamSettingsScreen(onChangeRole = onChangeRole, modifier = Modifier.padding(p))
        }
    }
}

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
private fun CatCamHomeScreen(modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val status by CatStatusStore.state.collectAsState()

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
    }
}

@Composable
private fun CatCamSettingsScreen(onChangeRole: () -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val status by CatStatusStore.state.collectAsState()
    val running by FloatingCatService.running.collectAsState()
    val snapshot = remember(status.snapshotVersion) { CatStatusStore.loadSnapshot(context, 960) }

    val askOverlayPermission = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        if (FloatingCatService.canDraw(context)) FloatingCatService.start(context)
    }

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(TossWhite)
            .verticalScroll(rememberScrollState())
            .padding(vertical = 20.dp),
    ) {
        Text(
            "설정",
            style = MaterialTheme.typography.headlineMedium,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(horizontal = 22.dp),
        )
        Spacer(Modifier.height(16.dp))

        Row(
            Modifier
                .fillMaxWidth()
                .clickable {
                    if (running) FloatingCatService.stop(context)
                    else if (FloatingCatService.canDraw(context)) FloatingCatService.start(context)
                    else askOverlayPermission.launch(FloatingCatService.permissionIntent(context))
                }
                .padding(horizontal = 22.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            TossIcon(TossIconKind.FloatingPip, size = 28.dp)
            Column(Modifier.weight(1f)) {
                Text("떠다니는 치즈", fontWeight = FontWeight.SemiBold)
                Text("다른 앱 위에 배경 없이 치즈만 한자리에 띄워요", style = MaterialTheme.typography.bodySmall, color = TossInk500)
            }
            Switch(
                checked = running,
                onCheckedChange = { on ->
                    if (!on) FloatingCatService.stop(context)
                    else if (FloatingCatService.canDraw(context)) FloatingCatService.start(context)
                    else askOverlayPermission.launch(FloatingCatService.permissionIntent(context))
                },
            )
        }

        Row(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 22.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            TossIcon(TossIconKind.CatMascot, size = 28.dp)
            Column(Modifier.weight(1f)) {
                Text("잠금화면 실시간 알림", fontWeight = FontWeight.SemiBold)
                Text("잠금화면과 상단 상태 칩으로 표시돼요", style = MaterialTheme.typography.bodySmall, color = TossInk500)
            }
            Switch(
                checked = status.liveUpdateEnabled,
                onCheckedChange = { on -> scope.launch { CatStatusStore.setLiveUpdateEnabled(context, on) } },
            )
        }

        if (Build.VERSION.SDK_INT >= 36 && status.liveUpdateEnabled &&
            !CatLiveUpdateNotifier.canPostPromoted(context)
        ) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .clickable {
                        context.startActivity(
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName),
                        )
                    }
                    .padding(horizontal = 22.dp, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("실시간 알림 표시 권한 허용하기", Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
            }
        }

        Row(
            Modifier
                .fillMaxWidth()
                .clickable {
                    scope.launch {
                        GlanceAppWidgetManager(context)
                            .requestPinGlanceAppWidget(CatCamWidgetReceiver::class.java)
                    }
                }
                .padding(horizontal = 22.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            TossIcon(TossIconKind.ViewerPhone, size = 28.dp)
            Column(Modifier.weight(1f)) {
                Text("홈 화면에 위젯 추가", fontWeight = FontWeight.SemiBold)
                Text("바탕화면에 냥캠 상태 위젯을 고정해요", style = MaterialTheme.typography.bodySmall, color = TossInk500)
            }
        }

        HorizontalDivider(Modifier.padding(vertical = 10.dp), color = TossBorder)

        Column(Modifier.padding(horizontal = 22.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("감지 장면 미리보기", fontWeight = FontWeight.SemiBold)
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
                        snapshot.asImageBitmap(),
                        contentDescription = "최근 스냅샷",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize(),
                    )
                    else -> Text("자리 비움 (${relativeTimeText(status.lastSeenMillis)})", color = TossInk500)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(
                    onClick = { scope.launch { CatStatusStore.reportDetection(context, detected = false) } },
                    modifier = Modifier.weight(1f),
                ) { Text("자리 비움") }
                Button(
                    onClick = {
                        scope.launch {
                            CatStatusStore.reportDetection(context, detected = true, snapshot = FakeSnapshot.create())
                        }
                    },
                    modifier = Modifier.weight(1f),
                ) { Text("치즈 감지됨") }
            }
        }

        HorizontalDivider(Modifier.padding(vertical = 10.dp), color = TossBorder)

        Row(
            Modifier
                .fillMaxWidth()
                .clickable(onClick = onChangeRole)
                .padding(horizontal = 22.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            TossIcon(TossIconKind.CameraDevice, size = 28.dp)
            Column(Modifier.weight(1f)) {
                Text("기기 역할 바꾸기", fontWeight = FontWeight.SemiBold)
                Text("이 기기를 촬영용 카메라로 전환해요", style = MaterialTheme.typography.bodySmall, color = TossInk500)
            }
        }
    }
}
